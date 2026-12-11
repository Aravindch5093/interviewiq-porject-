"""Starts the isolated InterviewIQ FastAPI backend (port 8000) and static
Flutter Web server (port 8080), executes the headless Selenium E2E suite,
and shuts down both servers cleanly.
"""

import os
import subprocess
import sys
import time
import urllib.request

THIS_DIR = os.path.dirname(os.path.abspath(__file__))
ROOT_DIR = os.path.abspath(os.path.join(THIS_DIR, ".."))
LOAD_DIR = os.path.join(ROOT_DIR, "load-tests")
WEB_DIR = os.path.join(ROOT_DIR, "build", "web")


def wait_for_http(url: str, timeout_sec: float = 30.0) -> None:
    deadline = time.time() + timeout_sec
    last_err = None
    while time.time() < deadline:
        try:
            with urllib.request.urlopen(url, timeout=2) as resp:
                if resp.status == 200:
                    return
        except Exception as exc:
            last_err = exc
        time.sleep(0.5)
    raise RuntimeError(f"Service {url} not ready within {timeout_sec}s: {last_err}")


def main() -> int:
    if not os.path.isdir(WEB_DIR):
        raise RuntimeError(f"Flutter web build not found at {WEB_DIR}. Run 'flutter build web' first.")

    env = os.environ.copy()
    env["BENCHMARK_PORT"] = "8000"
    env["WEB_APP_URL"] = "http://127.0.0.1:8080"
    env["BACKEND_URL"] = "http://127.0.0.1:8000"

    backend = subprocess.Popen(
        [sys.executable, "-u", "mock_backend_server.py"],
        cwd=LOAD_DIR,
        env=env,
        stdout=subprocess.PIPE,
        stderr=subprocess.STDOUT,
        text=True,
    )
    frontend = subprocess.Popen(
        [sys.executable, "-m", "http.server", "8080", "--bind", "127.0.0.1", "-d", WEB_DIR],
        cwd=THIS_DIR,
        stdout=subprocess.DEVNULL,
        stderr=subprocess.DEVNULL,
    )

    try:
        wait_for_http("http://127.0.0.1:8000/health", timeout_sec=30.0)
        wait_for_http("http://127.0.0.1:8080/", timeout_sec=15.0)
        res = subprocess.run(["node", "src/e2e.test.js", "--headless"], cwd=THIS_DIR, env=env)
        return res.returncode
    finally:
        for proc in (frontend, backend):
            proc.terminate()
            try:
                proc.wait(timeout=5)
            except subprocess.TimeoutExpired:
                proc.kill()


if __name__ == "__main__":
    sys.exit(main())
