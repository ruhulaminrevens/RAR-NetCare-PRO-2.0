"""Loopback reference endpoint for the NetCare PRO protocol."""

import argparse
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
import random
import re
import time
from urllib.parse import parse_qs, urlsplit

MAX_BYTES = 64 * 1024 * 1024
BLOCK = random.Random(7127).randbytes(64 * 1024)


class Handler(BaseHTTPRequestHandler):
    protocol_version = "HTTP/1.1"

    def reply(self, status, body, content_type):
        self.send_response(status)
        self.send_header("Cache-Control", "no-store")
        if status != 204:
            self.send_header("Content-Length", str(len(body)))
            self.send_header("Content-Type", content_type)
        self.end_headers()
        if body:
            self.wfile.write(body)

    def reject(self, status):
        self.close_connection = True
        self.reply(status, b"", "text/plain")

    def do_GET(self):
        target = urlsplit(self.path)
        if self.path == "/probe":
            self.reply(204, b"", "text/plain")
            return
        if target.path != "/download":
            self.reject(404)
            return
        count = parse_qs(target.query).get("bytes", [])
        if len(count) != 1 or not re.fullmatch(r"[0-9]{1,8}", count[0]):
            self.reject(400)
            return
        remaining = int(count[0])
        if not 1 <= remaining <= MAX_BYTES:
            self.reject(400)
            return
        self.send_response(200)
        self.send_header("Content-Length", str(remaining))
        self.send_header("Content-Type", "application/octet-stream")
        self.send_header("Cache-Control", "no-store")
        self.end_headers()
        while remaining:
            size = min(remaining, len(BLOCK))
            self.wfile.write(BLOCK[:size])
            remaining -= size
            self.pace(size)

    def do_POST(self):
        if self.path != "/upload":
            self.reject(404)
            return
        lengths = self.headers.get_all("Content-Length", [])
        encoding = self.headers.get("Content-Encoding", "identity")
        if (len(lengths) != 1 or not re.fullmatch(r"[0-9]{1,8}", lengths[0])
                or self.headers.get("Transfer-Encoding") or encoding != "identity"):
            self.reject(400)
            return
        expected = int(lengths[0])
        if not 1 <= expected <= MAX_BYTES:
            self.reject(400)
            return
        received = 0
        start = time.monotonic_ns()
        while received < expected:
            block = self.rfile.read(min(expected - received, len(BLOCK)))
            if not block:
                self.reject(400)
                return
            received += len(block)
            self.pace(len(block))
        duration_us = max(1, (time.monotonic_ns() - start) // 1000)
        self.acknowledge(received, duration_us)

    def acknowledge(self, received, duration_us):
        body = f"netcare-v1 {received} {duration_us}\n".encode("ascii")
        self.reply(200, body, "text/plain")

    def pace(self, count):
        if self.server.bytes_per_second:
            time.sleep(count / self.server.bytes_per_second)

    def setup(self):
        self.request.settimeout(5)
        super().setup()


def create_server(port, bytes_per_second, handler=Handler):
    server = ThreadingHTTPServer(("127.0.0.1", port), handler)
    server.bytes_per_second = bytes_per_second
    return server


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--port", default=8787, type=int)
    parser.add_argument("--mib-per-second", default=2, type=float)
    args = parser.parse_args()
    if not 0 <= args.mib_per_second <= 1000:
        parser.error("--mib-per-second must be between 0 and 1000")
    with create_server(args.port, args.mib_per_second * 1024 * 1024) as server:
        print(f"Local test endpoint: http://127.0.0.1:{server.server_port}", flush=True)
        try:
            server.serve_forever()
        except KeyboardInterrupt:
            pass


if __name__ == "__main__":
    main()
