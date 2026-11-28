const MIN_BYTES = 1024 * 1024;
const MAX_BYTES = 8 * MIN_BYTES;
const DAILY_BYTES = 2 * 1024 * 1024 * 1024;
const MAX_TRANSFERS_PER_MINUTE = 6;
const utf8 = new TextEncoder();
const safeHeaders = {
  "cache-control": "private, no-store, no-transform",
  "x-content-type-options": "nosniff",
};
let payload;
let cleanedDay = -1;

const reserveTransfer = `
INSERT INTO transfer_usage(day, minute, client_key, used_bytes, transfers)
SELECT ?1, ?2, ?3, ?4, 1
WHERE COALESCE((SELECT SUM(used_bytes) FROM transfer_usage WHERE day = ?1), 0)
      + ?4 <= ?5
ON CONFLICT (day, minute, client_key)
DO UPDATE SET used_bytes = used_bytes + excluded.used_bytes,
              transfers = transfers + 1
WHERE transfers < ?6
`;

function error(status, message) {
  return new Response(message, {
    status,
    headers: status === 429 ? { ...safeHeaders, "retry-after": "60" } : safeHeaders,
  });
}

function size(text) {
  if (!/^[1-9][0-9]{0,7}$/.test(text ?? "")) return 0;
  const bytes = Number(text);
  return bytes >= MIN_BYTES && bytes <= MAX_BYTES ? bytes : 0;
}

async function authorizeTransfer(request, env, context, bytes) {
  const ip = request.headers.get("cf-connecting-ip");
  if (!env.NETCARE_LIMITS || !ip) return error(503, "Public measurement unavailable");
  const now = Date.now();
  const minute = Math.floor(now / 60000);
  const day = Math.floor(now / 86400000);
  const key = new Uint8Array(await crypto.subtle.digest("SHA-256", utf8.encode(minute + "|" + ip)));
  const hex = Array.from(key, n => n.toString(16).padStart(2, "0")).join("");
  try {
    const result = await env.NETCARE_LIMITS.prepare(reserveTransfer)
      .bind(day, minute, hex, bytes, DAILY_BYTES, MAX_TRANSFERS_PER_MINUTE).run();
    if (cleanedDay !== day) {
      cleanedDay = day;
      context.waitUntil(
        env.NETCARE_LIMITS.prepare("DELETE FROM transfer_usage WHERE day < ?1")
          .bind(day).run().catch(() => { cleanedDay = -1; }),
      );
    }
    if (result.meta.changes !== 1) return error(429, "Public test allowance reached");
    return null;
  } catch {
    return error(503, "Public measurement temporarily unavailable");
  }
}

function download(bytes, context) {
  payload ??= crypto.getRandomValues(new Uint8Array(64 * 1024));
  const stream = new FixedLengthStream(bytes);
  const writer = stream.writable.getWriter();
  context.waitUntil((async () => {
    try {
      for (let remaining = bytes; remaining > 0; remaining -= payload.length) {
        await writer.write(payload.subarray(0, Math.min(remaining, payload.length)));
      }
      await writer.close();
    } catch (cause) {
      await writer.abort(cause).catch(() => {});
    }
  })());
  return new Response(stream.readable, {
    headers: {
      ...safeHeaders, "content-type": "application/octet-stream", "content-encoding": "identity",
    },
    encodeBody: "manual",
  });
}

async function upload(request, expected) {
  const reader = request.body.getReader();
  let received = 0;
  try {
    while (true) {
      const { value, done } = await reader.read();
      if (done) break;
      received += value.byteLength;
      if (received > expected) {
        await reader.cancel().catch(() => {});
        return error(400, "Invalid transfer size");
      }
    }
  } catch {
    return error(400, "Incomplete transfer");
  } finally {
    reader.releaseLock();
  }
  if (received !== expected) return error(400, "Incomplete transfer");
  return new Response("netcare-v2 " + received + " client-window\n", {
    headers: { ...safeHeaders, "content-type": "text/plain; charset=utf-8" },
  });
}

export default {
  async fetch(request, env, context) {
    const url = new URL(request.url);
    if (url.pathname === "/probe" && request.method === "GET") {
      return new Response(null, { status: 204, headers: safeHeaders });
    }

    const downloading = url.pathname === "/download" && request.method === "GET";
    const uploading = url.pathname === "/upload" && request.method === "POST";
    if (!downloading && !uploading) return error(404, "Not found");

    const requested = url.searchParams.getAll("bytes");
    const bytes = downloading
      ? (requested.length === 1 ? size(requested[0]) : 0)
      : size(request.headers.get("content-length"));
    if (!bytes || (uploading && !request.body)) return error(400, "Invalid transfer size");
    if (uploading && (request.headers.get("content-encoding") ?? "identity") !== "identity") {
      return error(415, "Compressed uploads are unsupported");
    }
    const blocked = await authorizeTransfer(request, env, context, bytes);
    if (blocked) return blocked;
    return downloading ? download(bytes, context) : upload(request, bytes);
  },
};
