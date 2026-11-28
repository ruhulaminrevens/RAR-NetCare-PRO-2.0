"""Exercise the compiled CLI over real HTTP connections on loopback."""

import json
from pathlib import Path
import subprocess
import sys
from threading import Thread
import unittest

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "lab"))
from endpoint import Handler, create_server


BINARY = sys.argv.pop(1)


class QuietEndpoint(Handler):
    def log_message(self, *args):
        pass


class ClientTimedUpload(QuietEndpoint):
    def acknowledge(self, received, duration_us):
        self.reply(200, f"netcare-v2 {received} client-window\n".encode("ascii"), "text/plain")


class WrongUploadCount(QuietEndpoint):
    def acknowledge(self, received, duration_us):
        super().acknowledge(received - 1, duration_us)


class WrongDownloadCount(QuietEndpoint):
    def do_GET(self):
        if self.path.startswith("/download?"):
            self.reply(200, b"short body", "application/octet-stream")
        else:
            super().do_GET()


class FailedLatencySamples(QuietEndpoint):
    def do_GET(self):
        if self.path == "/probe":
            seen = getattr(self, "seen_probe", False)
            self.seen_probe = True
            self.reply(503 if seen else 204, b"", "text/plain")
        else:
            super().do_GET()


class MeasurementTest(unittest.TestCase):
    def run_cli(self, handler, rate=2 * 1024 * 1024):
        with create_server(0, rate, handler) as server:
            worker = Thread(target=server.serve_forever)
            worker.start()
            try:
                origin = f"http://127.0.0.1:{server.server_port}"
                return subprocess.run(
                    [BINARY, origin, "1"], capture_output=True, text=True, timeout=10
                )
            finally:
                server.shutdown()
                worker.join()

    def test_complete_report(self):
        result = self.run_cli(QuietEndpoint)
        self.assertEqual(result.returncode, 0, result.stderr)
        report = json.loads(result.stdout)
        self.assertEqual(report["schema_version"], 1)
        for direction in ("download", "upload"):
            transfer = report[direction]
            self.assertEqual(transfer["bytes"], 1024 * 1024)
            expected = transfer["measurement_bytes"] * 8 / (transfer["duration_ms"] * 1000)
            self.assertAlmostEqual(transfer["mbps"], expected, places=2)
        self.assertEqual(report["upload"]["basis"], "server_receive_window")
        phases = report["https_or_loopback_http_latency"]
        self.assertEqual(phases["idle"]["successful_probes"], 7)
        for phase in phases.values():
            self.assertIsNotNone(phase["median_ms"])
            self.assertGreaterEqual(phase["jitter_ms"], 0)
            self.assertEqual(phase["failed_probes"], 0)

    def test_client_timed_upload_uses_local_request_duration(self):
        result = self.run_cli(ClientTimedUpload)
        self.assertEqual(result.returncode, 0, result.stderr)
        upload = json.loads(result.stdout)["upload"]
        self.assertEqual(upload["basis"], "client_request_window_receipt_verified")
        self.assertEqual(upload["bytes"], 1024 * 1024)
        self.assertGreater(upload["duration_ms"], 100)
        self.assertGreater(upload["mbps"], 0)

    def test_bad_transfer_counts(self):
        for handler, message in (
            (WrongUploadCount, "Upload acknowledgement does not match"),
            (WrongDownloadCount, "Download byte count does not match"),
        ):
            with self.subTest(handler=handler):
                result = self.run_cli(handler)
                self.assertNotEqual(result.returncode, 0)
                self.assertIn(message, result.stderr)
                self.assertEqual(result.stdout, "")

    def test_failed_probes_leave_latency_unavailable(self):
        result = self.run_cli(FailedLatencySamples)
        self.assertEqual(result.returncode, 0, result.stderr)
        idle = json.loads(result.stdout)["https_or_loopback_http_latency"]["idle"]
        self.assertEqual(idle, {"successful_probes": 0, "failed_probes": 7, "median_ms": None, "jitter_ms": None})

    def test_insecure_origin_is_rejected_before_connect(self):
        result = subprocess.run(
            [BINARY, "http://example.com", "1"], capture_output=True, text=True, timeout=5
        )
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("Plain HTTP requires a loopback address", result.stderr)


if __name__ == "__main__":
    unittest.main()
