"""Verify the package executables work together on the target OS."""

import json
import os
import re
import subprocess


def main():
    with subprocess.Popen(
        [os.environ["NETCARE_TEST_ENDPOINT"], "-demo", "-listen", "127.0.0.1:0"],
        stdout=subprocess.DEVNULL,
        stderr=subprocess.PIPE,
        text=True,
    ) as endpoint:
        try:
            announcement = endpoint.stderr.readline()
            match = re.search(r"http://127\.0\.0\.1:\d+", announcement)
            if not match:
                raise RuntimeError(f"Endpoint startup failed: {announcement}")
            run = subprocess.run(
                [os.environ["NETCARE_TEST_CLI"], match[0], "1"],
                capture_output=True,
                text=True,
                check=True,
                timeout=15,
            )
            result = json.loads(run.stdout)
            if result["upload"]["bytes"] != 1048576 or result["upload"]["mbps"] is None:
                raise RuntimeError(f"Invalid upload measurement: {result['upload']}")
            if result["download"]["mbps"] is None:
                raise RuntimeError(f"Invalid download measurement: {result['download']}")
            print(json.dumps(result, indent=2))
        finally:
            endpoint.terminate()
            endpoint.wait(timeout=5)


if __name__ == "__main__":
    main()
