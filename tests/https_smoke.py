"""Check a trusted HTTPS run, including endpoint authorization and CA validation."""

import json
import os
from pathlib import Path
import re
import secrets
import subprocess
import tempfile


def verify(cli, origin, env, success):
    run = subprocess.run([cli, origin, "1"], env=env, capture_output=True, text=True, timeout=15)
    if success:
        run.check_returncode()
        assert json.loads(run.stdout)["upload"]["bytes"] == 1048576
    elif run.returncode == 0 or run.stdout:
        raise RuntimeError("An unauthorized or untrusted endpoint produced a result")


def main():
    cli = os.environ["NETCARE_TEST_CLI"]
    token = secrets.token_hex(32)
    with tempfile.TemporaryDirectory() as temp:
        cert, key = (str(Path(temp, name)) for name in ("cert.pem", "key.pem"))
        subprocess.run(
            ["openssl", "req", "-x509", "-newkey", "rsa:2048", "-nodes", "-days", "1",
             "-keyout", key, "-out", cert, "-subj", "/CN=127.0.0.1",
             "-addext", "subjectAltName=IP:127.0.0.1"],
            check=True, capture_output=True, timeout=15,
        )
        with subprocess.Popen(
            [os.environ["NETCARE_TEST_ENDPOINT"], "-listen", "127.0.0.1:0",
             "-cert", cert, "-key", key],
            env={**os.environ, "NETCARE_ENDPOINT_TOKEN": token},
            stderr=subprocess.PIPE,
            text=True,
        ) as endpoint:
            try:
                announcement = endpoint.stderr.readline()
                match = re.search(r"(127\.0\.0\.1:\d+)", announcement)
                if not match:
                    raise RuntimeError(f"HTTPS endpoint startup failed: {announcement}")
                origin = f"https://{match[0]}"
                base = {**os.environ, "NETCARE_CA_FILE": cert}
                base.pop("NETCARE_ENDPOINT_TOKEN", None)
                verify(cli, origin, base, success=False)
                trusted = {**base, "NETCARE_ENDPOINT_TOKEN": token}
                verify(cli, origin, trusted, success=True)
                verify(cli, origin.replace("127.0.0.1", "localhost"), trusted, success=False)
                del trusted["NETCARE_CA_FILE"]
                verify(cli, origin, trusted, success=False)
                print("HTTPS authorization, certificate trust and hostname checks passed")
            finally:
                endpoint.terminate()
                endpoint.wait(timeout=5)


if __name__ == "__main__":
    main()
