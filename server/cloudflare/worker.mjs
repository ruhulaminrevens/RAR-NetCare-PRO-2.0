const MAX_BYTES = 8 * 1024 * 1024;
const TOKEN_PATTERN = /^[A-Za-z0-9._~+/=-]{32,256}$/;
const utf8 = new TextEncoder();
const headers = {
  "cache-control": "private, no-store, no-transform",
  "x-content-type-options": "nosniff",
};
let downloadBlock;

function reject(status, message, extra = {}) {
  return new Response(message, { status, headers: { ...headers, ...extra } });
}

async function authorized(request, secret) {
  const authorization = request.headers.get("authorization") ?? "";
  const token = authorization.startsWith("Bearer ") ? authorization.slice(7) : "";
  if (!TOKEN_PATTERN.test(token)) return false;
  const [provided, expected] = await Promise.all(
    [token, secret].map(value => crypto.subtle.digest("SHA-256", utf8.encode(value))),
  );
  return crypto.subtle.timingSafeEqual(provided, expected);
}

function parseSize(value) {
  if (!/^[1-9][0-9]{0,7}$/.test(value ?? "")) return 0;
  const bytes = Number(value);
  return bytes <= MAX_BYTES ? bytes : 0;
}

function sendDownload(bytes, context) {
  downloadBlock ??= crypto.getRandomValues(new Uint8Array(64 * 1024));
  const stream = new FixedLengthStream(bytes);
  const writer = stream.writable.getWriter();
  context.waitUntil((async () => {
    try {
      for (let remaining = bytes; remaining > 0; remaining -= downloadBlock.length) {
        await writer.write(downloadBlock.subarray(0, Math.min(remaining, downloadBlock.length)));
      }
      await writer.close();
    } catch (error) {
      // The client may cancel while the payload is being streamed.
      await writer.abort(error).catch(() => {});
    }
  })());
  return new Response(stream.readable, {
    headers: { ...headers, "content-type": "application/octet-stream", "content-encoding": "identity" },
    encodeBody: "manual",
  });
}

async function receiveUpload(request) {
  const expected = parseSize(request.headers.get("content-length"));
  if (!expected || !request.body) return reject(400, "A valid Content-Length is required");
  const encoding = request.headers.get("content-encoding") ?? "identity";
  if (encoding !== "identity") return reject(415, "Compressed payloads are unsupported");
  const reader = request.body.getReader();
  let received = 0;
  const start = Date.now();
  try {
    while (true) {
      const { done, value } = await reader.read();
      if (done) break;
      received += value.byteLength;
      if (received > expected) {
        await reader.cancel().catch(() => {});
        return reject(400, "Payload exceeded the declared length");
      }
    }
  } catch {
    return reject(400, "Could not read the complete request body");
  } finally {
    reader.releaseLock();
  }
  if (received !== expected) return reject(400, "Incomplete payload");
  const elapsed = (Date.now() - start) * 1000;
  if (elapsed < 1000 || elapsed > 30000000) {
    return reject(422, "Cloudflare edge receive window was not measurable");
  }
  return new Response("netcare-v1 " + received + " " + elapsed + "\n", {
    headers: { ...headers, "content-type": "text/plain; charset=utf-8" },
  });
}

export default {
  async fetch(request, env, context) {
    const secret = env.NETCARE_ENDPOINT_TOKEN;
    if (typeof secret !== "string" || !TOKEN_PATTERN.test(secret)) {
      return reject(503, "Endpoint is not configured");
    }
    if (!(await authorized(request, secret))) {
      return reject(401, "Unauthorized", { "www-authenticate": "Bearer" });
    }
    const url = new URL(request.url);
    if (url.pathname === "/probe") {
      if (request.method !== "GET") return reject(405, "Method not allowed", { allow: "GET" });
      return new Response(null, { status: 204, headers });
    }
    if (url.pathname === "/download") {
      if (request.method !== "GET") return reject(405, "Method not allowed", { allow: "GET" });
      const requested = url.searchParams.getAll("bytes");
      const bytes = requested.length === 1 ? parseSize(requested[0]) : 0;
      if (!bytes) return reject(400, "Invalid payload size");
      return sendDownload(bytes, context);
    }
    if (url.pathname === "/upload") {
      if (request.method !== "POST") return reject(405, "Method not allowed", { allow: "POST" });
      return receiveUpload(request);
    }
    return reject(404, "Not found");
  },
};
