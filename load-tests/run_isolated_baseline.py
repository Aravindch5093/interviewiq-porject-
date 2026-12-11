"""Starts the isolated InterviewIQ FastAPI benchmark server, runs the 100-VU
60-second Node.js load test against it, and shuts the server down cleanly.
"""

import os
import subprocess
import sys
import time
import urllib.request

THIS_DIR = os.path.dirname(os.path.abspath(__file__))
PORT = int(os.getenv("BENCHMARK_PORT", "8765"))
TARGET_URL = f"http://127.0.0.1:{PORT}"


def wait_for_server(url: str, timeout_sec: float = 30.0) -> None:
    deadline = time.time() + timeout_sec
    last_err = None
    while time.time() < deadline:
        try:
            with urllib.request.urlopen(f"{url}/health", timeout=2) as resp:
                if resp.status == 200:
                    return
        except Exception as exc:
            last_err = exc
        time.sleep(0.5)
    raise RuntimeError(f"Benchmark server did not become ready within {timeout_sec}s: {last_err}")


def main() -> int:
    env = os.environ.copy()
    env["BENCHMARK_PORT"] = str(PORT)
    env["TARGET_URL"] = TARGET_URL
    env.setdefault("VUS", "100")
    env.setdefault("DURATION_SEC", "60")

    server = subprocess.Popen(
        [sys.executable, "-u", "mock_backend_server.py"],
        cwd=THIS_DIR,
        env=env,
        stdout=subprocess.PIPE,
        stderr=subprocess.STDOUT,
        text=True,
    )

    try:
        wait_for_server(TARGET_URL, timeout_sec=30.0)
        result = subprocess.run(
            ["node", "load_test.js"],
            cwd=THIS_DIR,
            env=env,
        )
        return result.returncode
    finally:
        server.terminate()
        try:
            server.wait(timeout=5)
        except subprocess.TimeoutExpired:
            server.kill()


if __name__ == "__main__":
    sys.exit(main())
