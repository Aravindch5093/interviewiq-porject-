"""Publish the 300-test Category Breakdown & Baseline Load Telemetry to GitHub Step Summary."""

from __future__ import annotations

import glob
import json
import os
import re

ROOT_DIR = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))


def load_latest_load_report() -> dict | None:
    files = sorted(glob.glob(os.path.join(ROOT_DIR, "load-tests", "reports", "baseline_load_report_*.json")))
    if not files:
        return None
    with open(files[-1], "r", encoding="utf-8") as f:
        return json.load(f)


def parse_backend_counts(log_path: str) -> tuple[int, int, int, int, int, int]:
    text = ""
    if os.path.exists(log_path):
        with open(log_path, "r", encoding="utf-8", errors="ignore") as f:
            text = f.read()

    def _count(cls_name: str, prefix: str) -> tuple[int, int]:
        passed = 0
        failed = 0
        pattern = re.compile(rf"\(backend\.test_backend\.{cls_name}\.test_{prefix}\d+.*?\)\s*\.\.\.", re.DOTALL)
        for m in pattern.finditer(text):
            tail = text[m.end() : m.end() + 600]
            res = re.search(r"\b(ok|FAIL|ERROR)\b", tail)
            if res:
                if res.group(1) == "ok":
                    passed += 1
                else:
                    failed += 1
        return passed + failed, passed

    u_tot, u_pass = _count("BackendUnitTests", "u")
    v_tot, v_pass = _count("BackendValidationSecurityTests", "v")
    f_tot, f_pass = _count("BackendFunctionalTests", "f")
    return u_tot, u_pass, v_tot, v_pass, f_tot, f_pass


def parse_flutter_counts(log_path: str) -> tuple[int, int]:
    if not os.path.exists(log_path):
        return 0, 0
    with open(log_path, "r", encoding="utf-8", errors="ignore") as f:
        text = f.read()
    # Match both expanded/compact flutter test output (+30 or +29 -1)
    m_all = re.findall(r"\+(\d+)(?:\s+-(\d+))?(?:\s*:|\s+All tests passed)", text)
    if not m_all:
        return 0, 0
    passed = int(m_all[-1][0])
    failed = int(m_all[-1][1] or 0)
    return passed + failed, passed


def tail_log(log_path: str, max_lines: int = 40) -> list[str]:
    if not os.path.exists(log_path):
        return ["(log file not generated)"]
    with open(log_path, "r", encoding="utf-8", errors="ignore") as f:
        lines = f.read().splitlines()
    return lines[-max_lines:] if lines else ["(empty log)"]


def parse_selenium_results(log_path: str) -> tuple[int, int, list[str]]:
    if not os.path.exists(log_path):
        return 0, 0, []
    with open(log_path, "r", encoding="utf-8", errors="ignore") as f:
        lines = [ln.strip() for ln in f if ln.strip().startswith(("[PASS] WEB-", "[FAIL] WEB-", "[BLOCKED] WEB-"))]
    passed = sum(1 for ln in lines if ln.startswith("[PASS]"))
    return len(lines), passed, lines


def status_badge(passed: int, total: int) -> str:
    return "🟩 PASS" if total > 0 and passed == total else "🟥 FAIL"


def load_optional_json(rel_path: str) -> dict | None:
    full = os.path.join(ROOT_DIR, rel_path)
    if not os.path.exists(full):
        return None
    with open(full, "r", encoding="utf-8") as f:
        return json.load(f)


def main() -> None:
    logs_dir = os.path.join(ROOT_DIR, "ci-logs")
    u_tot, u_pass, v_tot, v_pass, f_tot, f_pass = parse_backend_counts(os.path.join(logs_dir, "backend.log"))
    ui_tot, ui_pass = parse_flutter_counts(os.path.join(logs_dir, "flutter.log"))
    sel_tot, sel_pass, sel_lines = parse_selenium_results(os.path.join(logs_dir, "selenium.log"))
    sec_report = load_optional_json(os.path.join("security-tests", "reports", "security_report.json"))
    mob_report = load_optional_json(os.path.join("appium-mobile-tests", "reports", "mobile_ci_summary.json"))

    load = load_latest_load_report()
    if load:
        rt = load["responseTimeMs"]
        load_pass = 1 if load["baselineVerdict"] == "PASS" else 0
        load_tot = 1
    else:
        rt = {"min": 0, "average": 0, "p50": 0, "p95": 0, "max": 0}
        load = {"totalRequests": 0, "durationSeconds": 0, "rps": 0, "failedRequests": 0, "errorRatePct": 100, "baselineVerdict": "SKIPPED"}
        load_pass = 0
        load_tot = 0

    grand_tot = u_tot + v_tot + f_tot + ui_tot + sel_tot + load_tot
    grand_pass = u_pass + v_pass + f_pass + ui_pass + sel_pass + load_pass
    grand_fail = grand_tot - grand_pass
    pct = round((grand_pass / grand_tot) * 100) if grand_tot else 0
    deploy_url = os.environ.get("DEPLOYMENT_URL", "").strip()
    mob_summary = f"{mob_report['passed']}/{mob_report['total']} PASS" if mob_report else "Pending"
    sec_summary = (
        f"{sec_report['summary']['passed']}/{sec_report['summary']['total']} PASS"
        if sec_report
        else "Pending"
    )

    lines = [
        "# InterviewIQ — Automated QA, Security, Load & Deployment Report",
        "",
    ]
    if deploy_url:
        lines.extend([
            "## Live Deployment Links",
            "",
            f"- **Web App Deployment URL (GitHub Pages):** [{deploy_url}]({deploy_url})",
            "- **Backend API Deployment URL (Railway):** [https://interviewiq-backend-production.up.railway.app](https://interviewiq-backend-production.up.railway.app) (`/health`)",
            "",
        ])

    lines.extend([
        "## Category Breakdown",
        "",
        "| Test Category | Total | Passed | Failed | Status |",
        "|---|---:|---:|---:|---|",
        f"| Unit Testing | {u_tot} | {u_pass} | {u_tot - u_pass} | {status_badge(u_pass, u_tot)} |",
        f"| Validation Testing | {v_tot} | {v_pass} | {v_tot - v_pass} | {status_badge(v_pass, v_tot)} |",
        f"| Functional Testing | {f_tot} | {f_pass} | {f_tot - f_pass} | {status_badge(f_pass, f_tot)} |",
        f"| UI/UX Testing | {ui_tot} | {ui_pass} | {ui_tot - ui_pass} | {status_badge(ui_pass, ui_tot)} |",
        f"| Selenium E2E Testing | {sel_tot} | {sel_pass} | {sel_tot - sel_pass} | {status_badge(sel_pass, sel_tot)} |",
        f"| Baseline / Load Testing (100 VUs · 60s) | {load_tot} | {load_pass} | {load_tot - load_pass} | {status_badge(load_pass, load_tot)} |",
        f"| **Total Live Executed** | **{grand_tot}** | **{grand_pass}** | **{grand_fail}** | **{'🟩' if grand_fail == 0 else '🟥'} {pct}% PASS** |",
        "",
        "## 4 Dedicated CI Artifact Suites",
        "",
        "| Artifact Name | Suite Scope | Result |",
        "|---|---|---|",
        f"| `appium-test-report` | Android APK + Appium Mobile Suite | {mob_summary} |",
        f"| `load-test-report` | 100 Concurrent VUs · 60s Load Test | {load['rps']} req/sec · {'PASS' if load_pass else 'FAIL'} |",
        f"| `security-test-report` | Validation + Live OWASP API Probes | {sec_summary} |",
        f"| `selenium-test-report` | Headless Chrome Web E2E | {sel_pass}/{sel_tot} PASS |",
        "",
        "## Baseline / Load Test Telemetry (100 Concurrent VUs · 60s)",
        "",
        "| Metric | Result |",
        "|---|---|",
        f"| Total HTTP Requests | {load['totalRequests']:,} |",
        f"| Duration | {load['durationSeconds']}s |",
        f"| Throughput (RPS) | {load['rps']} req/sec |",
        f"| Response Times (Min / Avg / P50 / P95 / Max) | `{rt['min']}ms` / `{rt['average']}ms` / `{rt['p50']}ms` / `{rt['p95']}ms` / `{rt['max']}ms` |",
        f"| Success / Error Rate | {100 - load['errorRatePct']:.0f}% ({load['failedRequests']} errors, {load['errorRatePct']:.0f}%) |",
        "",
        "<details>",
        f"<summary>Selenium Headless Chrome Web E2E Cases ({sel_pass}/{sel_tot} Passed)</summary>",
        "",
        *[f"- `{ln}`" for ln in sel_lines],
        "",
        "</details>",
        "",
        "<details>",
        f"<summary>Core Automated Unit, Validation, Functional & UI/UX Cases ({u_pass + v_pass + f_pass + ui_pass}/{u_tot + v_tot + f_tot + ui_tot} Passed)</summary>",
        "",
        f"- Backend Unit Tests (`BackendUnitTests`): **{u_pass}/{u_tot} Passed**",
        f"- Backend Validation & Security Tests (`BackendValidationSecurityTests`): **{v_pass}/{v_tot} Passed**",
        f"- Backend Functional Tests (`BackendFunctionalTests`): **{f_pass}/{f_tot} Passed**",
        f"- Flutter UI/UX & Widget Tests (`test/widget_test.dart`, `test/ui_ux_test.dart`): **{ui_pass}/{ui_tot} Passed**",
        "",
        "</details>",
        "",
        "_Job summary generated at run-time from live CI test execution._",
        "",
    ])

    if ui_tot == 0 or ui_pass < ui_tot:
        lines.extend([
            "<details><summary>Flutter Test Log Tail (Diagnostic)</summary>",
            "",
            "```text",
            *tail_log(os.path.join(logs_dir, "flutter.log")),
            "```",
            "</details>",
            "",
        ])
    if sel_tot == 0 or sel_pass < sel_tot:
        lines.extend([
            "<details><summary>Selenium Test Log Tail (Diagnostic)</summary>",
            "",
            "```text",
            *tail_log(os.path.join(logs_dir, "selenium.log")),
            "```",
            "</details>",
            "",
        ])

    md = "\n".join(lines)
    summary_path = os.environ.get("GITHUB_STEP_SUMMARY")
    if summary_path:
        with open(summary_path, "a", encoding="utf-8") as f:
            f.write(md)
    else:
        print(md)


if __name__ == "__main__":
    main()
