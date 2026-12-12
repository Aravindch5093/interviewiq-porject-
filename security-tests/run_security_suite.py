"""Automated Security & Validation Test Suite for InterviewIQ.

Executes:
  1. All 90 Backend Validation & Security unit tests (backend/test_backend.py)
  2. Live OWASP API Security probes against a running FastAPI instance

Outputs:
  - security-tests/reports/security_test_report.xlsx
  - security-tests/reports/security_report.json
  - security-tests/reports/security_report.md
"""

from __future__ import annotations

import io
import json
import os
import re
import subprocess
import sys
import time
import unittest
import urllib.error
import urllib.request
import zipfile
from datetime import datetime, timezone
from xml.sax.saxutils import escape

THIS_DIR = os.path.dirname(os.path.abspath(__file__))
ROOT_DIR = os.path.abspath(os.path.join(THIS_DIR, ".."))
LOAD_DIR = os.path.join(ROOT_DIR, "load-tests")
REPORTS_DIR = os.path.join(THIS_DIR, "reports")
MAIN_PY = os.path.join(ROOT_DIR, "backend", "main.py")

if ROOT_DIR not in sys.path:
    sys.path.insert(0, ROOT_DIR)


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
        time.sleep(0.4)
    raise RuntimeError(f"Service {url} not ready within {timeout_sec}s: {last_err}")


def http_req(
    base_url: str,
    path: str,
    method: str = "GET",
    payload: dict | None = None,
    headers: dict[str, str] | None = None,
) -> tuple[int, dict, str]:
    url = f"{base_url}{path}"
    req_headers = dict(headers or {})
    data = None
    if payload is not None:
        data = json.dumps(payload).encode("utf-8")
        req_headers.setdefault("Content-Type", "application/json")
    req = urllib.request.Request(url, data=data, headers=req_headers, method=method)
    try:
        with urllib.request.urlopen(req, timeout=5) as resp:
            return resp.status, dict(resp.headers), resp.read().decode("utf-8", errors="ignore")
    except urllib.error.HTTPError as err:
        return err.code, dict(err.headers), err.read().decode("utf-8", errors="ignore")


def run_unittest_security_suite() -> dict:
    from backend import test_backend  # noqa: E402

    loader = unittest.TestLoader()
    suite = loader.loadTestsFromTestCase(test_backend.BackendValidationSecurityTests)
    stream = io.StringIO()
    runner = unittest.TextTestRunner(stream=stream, verbosity=2)
    result = runner.run(suite)
    total = result.testsRun
    failed = len(result.failures) + len(result.errors)
    passed = total - failed
    return {
        "total": total,
        "passed": passed,
        "failed": failed,
        "log": stream.getvalue(),
    }


def run_live_owasp_probes() -> list[dict]:
    os.makedirs(REPORTS_DIR, exist_ok=True)
    env = os.environ.copy()
    port = int(env.get("SECURITY_TEST_PORT", "8011"))
    env["BENCHMARK_PORT"] = str(port)
    base_url = f"http://127.0.0.1:{port}"

    proc = subprocess.Popen(
        [sys.executable, "-u", "mock_backend_server.py"],
        cwd=LOAD_DIR,
        env=env,
        stdout=subprocess.DEVNULL,
        stderr=subprocess.DEVNULL,
    )

    probes: list[dict] = []

    def check(sec_id: str, category: str, target: str, fn) -> None:
        start = time.time()
        try:
            detail = fn()
            probes.append(
                {
                    "id": sec_id,
                    "category": category,
                    "target": target,
                    "status": "PASS",
                    "duration_ms": round((time.time() - start) * 1000, 1),
                    "detail": detail,
                }
            )
            print(f"[PASS] {sec_id} ({category}): {target}")
        except Exception as exc:
            probes.append(
                {
                    "id": sec_id,
                    "category": category,
                    "target": target,
                    "status": "FAIL",
                    "duration_ms": round((time.time() - start) * 1000, 1),
                    "detail": str(exc),
                }
            )
            print(f"[FAIL] {sec_id} ({category}): {exc}")

    try:
        wait_for_http(f"{base_url}/health", timeout_sec=30.0)

        def sec01():
            code, _, _ = http_req(base_url, "/profile")
            assert code == 401, f"Expected 401, got {code}"
            return "HTTP 401 returned without Bearer token"

        def sec02():
            code, _, _ = http_req(base_url, "/history")
            assert code == 401, f"Expected 401, got {code}"
            return "HTTP 401 returned on unauthenticated /history"

        def sec03():
            code, _, _ = http_req(
                base_url,
                "/generate",
                method="POST",
                payload={"company": "Google", "role": "SWE", "experience": "2 years"},
            )
            assert code == 401, f"Expected 401, got {code}"
            return "HTTP 401 returned on unauthenticated /generate"

        def sec04():
            code, _, _ = http_req(
                base_url,
                "/profile",
                headers={"Authorization": "Bearer forged.invalid.signature"},
            )
            assert code == 401, f"Expected 401, got {code}"
            return "Forged JWT signature rejected with HTTP 401"

        def sec05():
            code, _, _ = http_req(
                base_url,
                "/login",
                method="POST",
                payload={"email": "' OR '1'='1", "password": "' OR '1'='1"},
            )
            assert code in (400, 401, 422), f"Unexpected status {code}"
            return f"SQLi login payload safely rejected with HTTP {code}"

        def sec06():
            code, _, body = http_req(
                base_url,
                "/signup",
                method="POST",
                payload={"name": "Test", "email": "weakpw@example.com", "password": "123"},
            )
            assert code in (400, 422), f"Expected 400/422 for weak password, got {code}: {body}"
            return f"Weak password policy enforced (HTTP {code})"

        def sec07():
            code, _, _ = http_req(
                base_url,
                "/verify-email",
                method="POST",
                payload={"email": "loadtest@example.com", "otp": "000000"},
            )
            assert code in (400, 401, 404, 422), f"Expected rejection, got {code}"
            return f"Invalid OTP rejected with HTTP {code}"

        def sec08():
            boundary = "----InterviewIQSecBoundary"
            body = (
                f"--{boundary}\r\n"
                'Content-Disposition: form-data; name="file"; filename="payload.exe"\r\n'
                "Content-Type: application/octet-stream\r\n\r\n"
                "MZ_FAKE_BINARY\r\n"
                f"--{boundary}--\r\n"
            ).encode("utf-8")
            # Log in first to test authenticated upload extension restriction
            code, _, login_body = http_req(
                base_url,
                "/login",
                method="POST",
                payload={"email": "loadtest@example.com", "password": "StrongPass1!"},
            )
            assert code == 200, f"Login failed: {code} {login_body}"
            token = json.loads(login_body)["access_token"]
            req = urllib.request.Request(
                f"{base_url}/analyze-resume",
                data=body,
                headers={
                    "Authorization": f"Bearer {token}",
                    "Content-Type": f"multipart/form-data; boundary={boundary}",
                },
                method="POST",
            )
            try:
                with urllib.request.urlopen(req, timeout=5) as resp:
                    payload = json.loads(resp.read().decode("utf-8", errors="ignore"))
                    assert "error" in payload and "unsupported" in str(payload["error"]).lower(), (
                        f"Expected Unsupported format error for .exe upload, got {payload}"
                    )
                    return f"Disallowed .exe resume upload rejected ({payload['error']})"
            except urllib.error.HTTPError as err:
                assert err.code in (400, 415, 422), f"Unexpected status {err.code}"
                return f"Disallowed .exe resume upload rejected (HTTP {err.code})"

        def sec09():
            code, headers, _ = http_req(base_url, "/health", headers={"Origin": "https://example.com"})
            assert code == 200
            lower = {k.lower(): v for k, v in headers.items()}
            assert "access-control-allow-origin" in lower, "Missing CORS header"
            return f"CORS header present ({lower['access-control-allow-origin']})"

        def sec10():
            with open(MAIN_PY, "r", encoding="utf-8") as f:
                src = f.read()
            assert not re.search(r"\b(eval|exec)\s*\(", src), "Dangerous eval/exec call found"
            assert "shell=True" not in src, "Dangerous shell=True found"
            assert "pbkdf2_sha256" in src, "PBKDF2 password hashing not configured"
            return "Static SAST check passed (no eval/exec/shell=True; pbkdf2_sha256 active)"

        check("SEC-01", "Broken Access Control", "GET /profile (no token)", sec01)
        check("SEC-02", "Broken Access Control", "GET /history (no token)", sec02)
        check("SEC-03", "Broken Access Control", "POST /generate (no token)", sec03)
        check("SEC-04", "JWT Authentication", "GET /profile (forged token)", sec04)
        check("SEC-05", "Injection Defense", "POST /login (SQLi payload)", sec05)
        check("SEC-06", "Password Policy", "POST /signup (weak password)", sec06)
        check("SEC-07", "OTP Verification", "POST /verify-email (invalid OTP)", sec07)
        check("SEC-08", "File Upload Validation", "POST /analyze-resume (.exe file)", sec08)
        check("SEC-09", "CORS Configuration", "GET /health (Origin check)", sec09)
        check("SEC-10", "Static SAST Audit", "backend/main.py code safety", sec10)
    finally:
        proc.terminate()
        try:
            proc.wait(timeout=5)
        except subprocess.TimeoutExpired:
            proc.kill()

    return probes


def _col_letter(idx: int) -> str:
    res = ""
    while idx > 0:
        idx, rem = divmod(idx - 1, 26)
        res = chr(65 + rem) + res
    return res


def _build_sheet_xml(rows: list[list], is_header_first: bool = True) -> str:
    out = ['<?xml version="1.0" encoding="UTF-8" standalone="yes"?>']
    out.append('<worksheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main"><sheetData>')
    for r_idx, row in enumerate(rows, start=1):
        out.append(f'<row r="{r_idx}">')
        for c_idx, val in enumerate(row, start=1):
            ref = f"{_col_letter(c_idx)}{r_idx}"
            if isinstance(val, (int, float)) and not isinstance(val, bool):
                style = ' s="1"' if (is_header_first and r_idx == 1) else ""
                out.append(f'<c r="{ref}"{style}><v>{val}</v></c>')
            else:
                text = str(val)
                style = ' s="1"' if (is_header_first and r_idx == 1) else (' s="2"' if text == "PASS" else (' s="3"' if text == "FAIL" else ""))
                out.append(f'<c r="{ref}" t="inlineStr"{style}><is><t>{escape(text)}</t></is></c>')
        out.append("</row>")
    out.append("</sheetData></worksheet>")
    return "".join(out)


def write_security_xlsx(out_path: str, unit_stats: dict, probes: list[dict]) -> None:
    os.makedirs(os.path.dirname(out_path), exist_ok=True)
    probe_total = len(probes)
    probe_pass = sum(1 for p in probes if p["status"] == "PASS")
    probe_fail = probe_total - probe_pass
    total = unit_stats["total"] + probe_total
    passed = unit_stats["passed"] + probe_pass
    failed = unit_stats["failed"] + probe_fail

    summary_rows = [
        ["InterviewIQ Security Test Report", "Value"],
        ["Generated At (UTC)", datetime.now(timezone.utc).strftime("%Y-%m-%d %H:%M:%S UTC")],
        ["Backend Security Unit Tests (v01-v90)", f"{unit_stats['passed']}/{unit_stats['total']} PASS"],
        ["Live OWASP API Security Probes", f"{probe_pass}/{probe_total} PASS"],
        ["Total Security Checks", total],
        ["Passed", passed],
        ["Failed", failed],
        ["Overall Security Verdict", "PASS" if failed == 0 else "FAIL"],
    ]
    probe_rows = [
        ["Check ID", "Security Category", "Target", "Status", "Duration (ms)", "Verification Detail"]
    ] + [
        [p["id"], p["category"], p["target"], p["status"], p["duration_ms"], p["detail"]]
        for p in probes
    ]

    styles_xml = (
        '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
        '<styleSheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main">'
        '<fonts count="4">'
        '<font><sz val="11"/><name val="Calibri"/></font>'
        '<font><b/><color rgb="FFFFFFFF"/><sz val="11"/><name val="Calibri"/></font>'
        '<font><b/><color rgb="FF065F46"/><sz val="11"/><name val="Calibri"/></font>'
        '<font><b/><color rgb="FF991B1B"/><sz val="11"/><name val="Calibri"/></font>'
        '</fonts>'
        '<fills count="5">'
        '<fill><patternFill patternType="none"/></fill>'
        '<fill><patternFill patternType="gray125"/></fill>'
        '<fill><patternFill patternType="solid"><fgColor rgb="FF0F3460"/></patternFill></fill>'
        '<fill><patternFill patternType="solid"><fgColor rgb="FFD1FAE5"/></patternFill></fill>'
        '<fill><patternFill patternType="solid"><fgColor rgb="FFFEE2E2"/></patternFill></fill>'
        '</fills>'
        '<borders count="1"><border><left/><right/><top/><bottom/><diagonal/></border></borders>'
        '<cellStyleXfs count="1"><xf numFmtId="0" fontId="0" fillId="0" borderId="0"/></cellStyleXfs>'
        '<cellXfs count="4">'
        '<xf numFmtId="0" fontId="0" fillId="0" borderId="0" xfId="0"/>'
        '<xf numFmtId="0" fontId="1" fillId="2" borderId="0" xfId="0" applyFont="1" applyFill="1"/>'
        '<xf numFmtId="0" fontId="2" fillId="3" borderId="0" xfId="0" applyFont="1" applyFill="1"/>'
        '<xf numFmtId="0" fontId="3" fillId="4" borderId="0" xfId="0" applyFont="1" applyFill="1"/>'
        '</cellXfs>'
        '</styleSheet>'
    )
    content_types = (
        '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
        '<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">'
        '<Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>'
        '<Default Extension="xml" ContentType="application/xml"/>'
        '<Override PartName="/xl/workbook.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.sheet.main+xml"/>'
        '<Override PartName="/xl/styles.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.style+xml"/>'
        '<Override PartName="/xl/worksheets/sheet1.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.worksheet+xml"/>'
        '<Override PartName="/xl/worksheets/sheet2.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.worksheet+xml"/>'
        '</Types>'
    )
    root_rels = (
        '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
        '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
        '<Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="xl/workbook.xml"/>'
        '</Relationships>'
    )
    wb_xml = (
        '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
        '<workbook xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main" '
        'xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships">'
        '<sheets>'
        '<sheet name="Security Summary" sheetId="1" r:id="rId1"/>'
        '<sheet name="Live OWASP Probes" sheetId="2" r:id="rId2"/>'
        '</sheets></workbook>'
    )
    wb_rels = (
        '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
        '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
        '<Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/worksheet" Target="worksheets/sheet1.xml"/>'
        '<Relationship Id="rId2" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/worksheet" Target="worksheets/sheet2.xml"/>'
        '<Relationship Id="rId3" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/styles" Target="styles.xml"/>'
        '</Relationships>'
    )

    with zipfile.ZipFile(out_path, "w", compression=zipfile.ZIP_DEFLATED) as zf:
        zf.writestr("[Content_Types].xml", content_types)
        zf.writestr("_rels/.rels", root_rels)
        zf.writestr("xl/workbook.xml", wb_xml)
        zf.writestr("xl/_rels/workbook.xml.rels", wb_rels)
        zf.writestr("xl/styles.xml", styles_xml)
        zf.writestr("xl/worksheets/sheet1.xml", _build_sheet_xml(summary_rows))
        zf.writestr("xl/worksheets/sheet2.xml", _build_sheet_xml(probe_rows))


def main() -> int:
    os.makedirs(REPORTS_DIR, exist_ok=True)
    unit_stats = run_unittest_security_suite()
    print(f"Validation/Security Unit Suite: {unit_stats['passed']}/{unit_stats['total']} passed")
    probes = run_live_owasp_probes()

    probe_pass = sum(1 for p in probes if p["status"] == "PASS")
    total = unit_stats["total"] + len(probes)
    passed = unit_stats["passed"] + probe_pass
    failed = total - passed

    report = {
        "generatedAt": datetime.now(timezone.utc).isoformat(),
        "unitValidationTests": {
            "total": unit_stats["total"],
            "passed": unit_stats["passed"],
            "failed": unit_stats["failed"],
        },
        "liveOwaspProbes": probes,
        "summary": {
            "total": total,
            "passed": passed,
            "failed": failed,
            "verdict": "PASS" if failed == 0 else "FAIL",
        },
    }
    json_path = os.path.join(REPORTS_DIR, "security_report.json")
    with open(json_path, "w", encoding="utf-8") as f:
        json.dump(report, f, indent=2)

    md_lines = [
        "# InterviewIQ Security Test Report",
        "",
        f"- **Backend Validation & Security Unit Suite:** {unit_stats['passed']}/{unit_stats['total']} PASS",
        f"- **Live OWASP API Probes:** {probe_pass}/{len(probes)} PASS",
        f"- **Overall Verdict:** **{'PASS' if failed == 0 else 'FAIL'}** ({passed}/{total})",
        "",
        "| ID | Category | Target | Status | Detail |",
        "|---|---|---|---|---|",
    ]
    for p in probes:
        md_lines.append(f"| {p['id']} | {p['category']} | {p['target']} | {p['status']} | {p['detail']} |")
    md_path = os.path.join(REPORTS_DIR, "security_report.md")
    with open(md_path, "w", encoding="utf-8") as f:
        f.write("\n".join(md_lines) + "\n")

    xlsx_path = os.path.join(REPORTS_DIR, "InterviewIQ_Security_Report.xlsx")
    write_security_xlsx(xlsx_path, unit_stats, probes)
    print(f"Security reports saved to {REPORTS_DIR}")
    return 0 if failed == 0 else 1


if __name__ == "__main__":
    sys.exit(main())
