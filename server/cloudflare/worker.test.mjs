import assert from "node:assert/strict";
import { timingSafeEqual } from "node:crypto";
import { test } from "node:test";
import worker from "./worker.mjs";

// These runtime stand-ins test the request contract. They do not reproduce
// Cloudflare edge streaming, timing, compression or request scheduling.
globalThis.FixedLengthStream = class extends TransformStream {
  constructor(expected) {
    let count = 0;
    super({
      transform(chunk, controller) {
        count += chunk.byteLength;
        if (count > expected) throw new Error("Too many bytes");
        controller.enqueue(chunk);
      },
      flush() {
        if (count !== expected) throw new Error("Incomplete stream");
      },
    });
  }
};
crypto.subtle.timingSafeEqual = (a, b) => timingSafeEqual(Buffer.from(a), Buffer.from(b));

const secret = "local-test-secret-placeholder-123456";
const env = { NETCARE_ENDPOINT_TOKEN: secret };
const origin = "https://netcare-test.example";
const authorization = "Bearer " + secret;

function fetch(path, options = {}, binding = env) {
  const pending = [];
  const request = new Request(origin + path, {
    ...options,
    headers: { authorization, ...options.headers },
  });
  return worker.fetch(request, binding, { waitUntil: promise => pending.push(promise) });
}

test("requires a configured secret and valid bearer credentials", async () => {
  assert.equal((await fetch("/probe", {}, {})).status, 503);
  assert.equal((await fetch("/probe", { headers: { authorization: "" } })).status, 401);
  assert.equal((await fetch("/probe", { headers: { authorization: authorization + "x" } })).status, 401);
  assert.equal((await fetch("/probe")).status, 204);
  assert.equal((await fetch("/probe", { method: "POST" })).status, 405);
});

test("returns an identity payload of the requested length and caps size", async () => {
  const response = await fetch("/download?bytes=150000");
  assert.equal(response.status, 200);
  assert.equal(response.headers.get("content-encoding"), "identity");
  assert.match(response.headers.get("cache-control"), /no-store/);
  assert.equal((await response.arrayBuffer()).byteLength, 150000);
  assert.equal((await fetch("/download?bytes=8388609")).status, 400);
  assert.equal((await fetch("/download?bytes=2&bytes=4")).status, 400);
});

test("confirms the bytes actually received and rejects a partial upload", async () => {
  const body = new ReadableStream({
    async start(controller) {
      await new Promise(resolve => setTimeout(resolve, 35));
      controller.enqueue(new Uint8Array(6));
      controller.close();
    },
  });
  const response = await fetch("/upload", {
    method: "POST", duplex: "half", body, headers: { "content-length": "6" },
  });
  assert.equal(response.status, 200);
  assert.match(await response.text(), /^netcare-v1 6 [1-9][0-9]*\n$/);
  const partial = await fetch("/upload", {
    method: "POST", body: "abcd", headers: { "content-length": "6" },
  });
  assert.equal(partial.status, 400);
});
