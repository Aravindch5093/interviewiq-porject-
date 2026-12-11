const path = require("path");
const ExcelJS = require("exceljs");
const config = require("./config");

function styleHeaderRow(row, fillArgb = "FF16213E") {
  row.eachCell((cell) => {
    cell.font = { bold: true, color: { argb: "FFFFFFFF" }, size: 11 };
    cell.fill = { type: "pattern", pattern: "solid", fgColor: { argb: fillArgb } };
    cell.alignment = { vertical: "middle", horizontal: "center", wrapText: true };
    cell.border = {
      top: { style: "thin", color: { argb: "FFD1D5DB" } },
      bottom: { style: "thin", color: { argb: "FFD1D5DB" } },
      left: { style: "thin", color: { argb: "FFD1D5DB" } },
      right: { style: "thin", color: { argb: "FFD1D5DB" } },
    };
  });
  row.height = 26;
}

function statusColors(status) {
  switch (status) {
    case "PASS":
      return { bg: "FFD1FAE5", fg: "FF065F46" };
    case "FAIL":
      return { bg: "FFFEE2E2", fg: "FF991B1B" };
    case "BLOCKED":
      return { bg: "FFFEF3C7", fg: "FF92400E" };
    default:
      return { bg: "FFE5E7EB", fg: "FF374151" };
  }
}

async function generateExcelReport(results, metadata = {}) {
  const workbook = new ExcelJS.Workbook();
  workbook.creator = "InterviewIQ Selenium E2E Suite";
  workbook.created = new Date();

  const total = results.length;
  const passed = results.filter((r) => r.status === "PASS").length;
  const failed = results.filter((r) => r.status === "FAIL").length;
  const blocked = results.filter((r) => r.status === "BLOCKED").length;
  const skipped = results.filter((r) => r.status === "SKIPPED").length;
  const passRate = total > 0 ? ((passed / total) * 100).toFixed(2) : "0.00";
  const totalDurationMs = results.reduce((acc, r) => acc + (r.durationMs || 0), 0);
  const avgDurationMs = total > 0 ? Math.round(totalDurationMs / total) : 0;

  // =========================================================================
  // SHEET 1: EXECUTIVE SUMMARY
  // =========================================================================
  const summarySheet = workbook.addWorksheet("Executive Summary");
  summarySheet.columns = [
    { header: "Metric", key: "metric", width: 34 },
    { header: "Value", key: "value", width: 42 },
    { header: "Notes", key: "notes", width: 52 },
  ];
  styleHeaderRow(summarySheet.getRow(1), "FF0F3460");

  const deploymentVerdict =
    failed === 0 && blocked === 0
      ? "READY FOR STAGING"
      : failed > 0
      ? "NOT DEPLOYABLE (Failures Detected)"
      : "CONDITIONAL (Blocked Steps Present)";

  const summaryRows = [
    { metric: "Application", value: "InterviewIQ (Flutter Web + FastAPI)", notes: metadata.webAppUrl || config.webAppUrl },
    { metric: "Backend API Target", value: metadata.backendUrl || config.backendUrl, notes: "Requires Ollama (mistral), Whisper, EasyOCR" },
    { metric: "Execution Timestamp", value: new Date().toISOString(), notes: metadata.headless ? "Headless Chrome" : "Chrome UI" },
    { metric: "Total E2E Scenarios", value: total, notes: "Complete Web Application Coverage" },
    { metric: "Passed", value: passed, notes: "Verified end-to-end assertions succeeded" },
    { metric: "Failed", value: failed, notes: "Functional or UI assertion failures" },
    { metric: "Blocked", value: blocked, notes: "Blocked by missing prerequisites (e.g., SMTP/Ollama/fixture)" },
    { metric: "Skipped", value: skipped, notes: "Intentionally bypassed" },
    { metric: "Pass Rate (%)", value: `${passRate}%`, notes: "Passed / Total * 100" },
    { metric: "Total Execution Time (s)", value: (totalDurationMs / 1000).toFixed(2), notes: `Avg per test: ${avgDurationMs} ms` },
    { metric: "Deployable Status Verdict", value: deploymentVerdict, notes: "See Defects & Gaps sheet for static blockers" },
  ];

  summaryRows.forEach((item) => {
    const row = summarySheet.addRow(item);
    row.getCell("metric").font = { bold: true };
    if (item.metric === "Deployable Status Verdict") {
      const c = statusColors(failed === 0 && blocked === 0 ? "PASS" : failed > 0 ? "FAIL" : "BLOCKED");
      row.getCell("value").fill = { type: "pattern", pattern: "solid", fgColor: { argb: c.bg } };
      row.getCell("value").font = { bold: true, color: { argb: c.fg } };
    }
  });

  // =========================================================================
  // SHEET 2: DETAILED TEST RESULTS
  // =========================================================================
  const detailSheet = workbook.addWorksheet("Detailed Test Results");
  detailSheet.columns = [
    { header: "Test ID", key: "id", width: 12 },
    { header: "Module", key: "module", width: 22 },
    { header: "Scenario", key: "scenario", width: 34 },
    { header: "Test Type", key: "type", width: 16 },
    { header: "Status", key: "status", width: 12 },
    { header: "Duration (ms)", key: "durationMs", width: 14 },
    { header: "Expected Result", key: "expected", width: 38 },
    { header: "Actual Result", key: "actual", width: 38 },
    { header: "Error / Notes", key: "error", width: 42 },
    { header: "Screenshot Path", key: "screenshot", width: 40 },
  ];
  styleHeaderRow(detailSheet.getRow(1));
  detailSheet.views = [{ state: "frozen", ySplit: 1 }];
  detailSheet.autoFilter = "A1:J1";

  results.forEach((r) => {
    const row = detailSheet.addRow({
      id: r.id,
      module: r.module,
      scenario: r.scenario,
      type: r.type || "E2E",
      status: r.status,
      durationMs: r.durationMs || 0,
      expected: r.expected || "",
      actual: r.actual || "",
      error: r.error || "",
      screenshot: r.screenshot || "",
    });
    const colors = statusColors(r.status);
    const statusCell = row.getCell("status");
    statusCell.fill = { type: "pattern", pattern: "solid", fgColor: { argb: colors.bg } };
    statusCell.font = { bold: true, color: { argb: colors.fg } };
    statusCell.alignment = { horizontal: "center", vertical: "middle" };
    row.eachCell((cell) => {
      cell.alignment = { ...(cell.alignment || {}), wrapText: true, vertical: "top" };
    });
  });

  // =========================================================================
  // SHEET 3: MODULE ANALYSIS
  // =========================================================================
  const moduleSheet = workbook.addWorksheet("Module Analysis");
  moduleSheet.columns = [
    { header: "Module", key: "module", width: 26 },
    { header: "Total", key: "total", width: 10 },
    { header: "Passed", key: "passed", width: 10 },
    { header: "Failed", key: "failed", width: 10 },
    { header: "Blocked", key: "blocked", width: 10 },
    { header: "Pass Rate (%)", key: "passRate", width: 14 },
    { header: "Avg Duration (ms)", key: "avgMs", width: 18 },
    { header: "Max Duration (ms)", key: "maxMs", width: 18 },
  ];
  styleHeaderRow(moduleSheet.getRow(1));

  const byModule = new Map();
  for (const r of results) {
    if (!byModule.has(r.module)) byModule.set(r.module, []);
    byModule.get(r.module).push(r);
  }
  for (const [mod, list] of byModule.entries()) {
    const mTotal = list.length;
    const mPassed = list.filter((x) => x.status === "PASS").length;
    const mFailed = list.filter((x) => x.status === "FAIL").length;
    const mBlocked = list.filter((x) => x.status === "BLOCKED").length;
    const durations = list.map((x) => x.durationMs || 0);
    const mAvg = Math.round(durations.reduce((a, b) => a + b, 0) / mTotal);
    const mMax = Math.max(...durations);
    moduleSheet.addRow({
      module: mod,
      total: mTotal,
      passed: mPassed,
      failed: mFailed,
      blocked: mBlocked,
      passRate: `${((mPassed / mTotal) * 100).toFixed(1)}%`,
      avgMs: mAvg,
      maxMs: mMax,
    });
  }

  // =========================================================================
  // SHEET 4: KNOWN DEFECTS & DEPLOYMENT GAPS
  // =========================================================================
  const defectSheet = workbook.addWorksheet("Defects & Gaps");
  defectSheet.columns = [
    { header: "Severity", key: "severity", width: 12 },
    { header: "Area", key: "area", width: 24 },
    { header: "Issue", key: "issue", width: 52 },
    { header: "Impact", key: "impact", width: 48 },
  ];
  styleHeaderRow(defectSheet.getRow(1), "FF991B1B");

  const staticGaps = [
    {
      severity: "Critical",
      area: "API Auth & Privacy",
      issue: "No JWT/bearer auth on /history, /resume-history, /change-password, /save-history",
      impact: "GET /history without user_email and GET /resume-history expose all users' records.",
    },
    {
      severity: "High",
      area: "Web / API Config",
      issue: "lib/config/api_config.dart hardcodes http://10.0.2.2:8000",
      impact: "Flutter Web in desktop browsers cannot reach 10.0.2.2 without updating baseUrl to localhost/HTTPS.",
    },
    {
      severity: "High",
      area: "Resume Analyzer Parity",
      issue: "UI FilePicker allows .txt, .odt, .rtf, .json, but backend /analyze-resume rejects them",
      impact: "Uploading .txt/.odt/.rtf/.json returns 'Unsupported format'.",
    },
    {
      severity: "Medium",
      area: "Theme Toggle Wiring",
      issue: "LoginScreen and ProfileScreen pass no-op onThemeChange callbacks",
      impact: "Toggling Dark Mode in SettingsScreen does not live-update MaterialApp theme.",
    },
    {
      severity: "Medium",
      area: "Audio Endpoint Cleanup",
      issue: "/analyze-audio never deletes temp files and lacks lower bound >= 0 on score",
      impact: "Disk temp leak and potential negative confidence scores on high filler counts.",
    },
  ];
  staticGaps.forEach((g) => defectSheet.addRow(g));

  results
    .filter((r) => r.status === "FAIL")
    .forEach((r) => {
      defectSheet.addRow({
        severity: "Runtime Fail",
        area: r.module,
        issue: `${r.id}: ${r.scenario}`,
        impact: r.error || r.actual,
      });
    });

  const fileName = `InterviewIQ_Web_E2E_Analysis_Report_${Date.now()}.xlsx`;
  const outPath = path.join(config.reportsDir, fileName);
  await workbook.xlsx.writeFile(outPath);
  return outPath;
}

module.exports = { generateExcelReport };
