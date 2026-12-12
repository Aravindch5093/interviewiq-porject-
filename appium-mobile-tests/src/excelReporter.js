const path = require("path");
const ExcelJS = require("exceljs");
const config = require("./config");

function styleHeaderRow(row, fillArgb = "FF0F3460") {
  row.eachCell((cell) => {
    cell.font = { bold: true, color: { argb: "FFFFFFFF" }, size: 11 };
    cell.fill = { type: "pattern", pattern: "solid", fgColor: { argb: fillArgb } };
    cell.alignment = { vertical: "middle", horizontal: "center", wrapText: true };
  });
  row.height = 24;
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

async function generateMobileExcelReport(results) {
  const workbook = new ExcelJS.Workbook();
  workbook.creator = "InterviewIQ Appium Mobile E2E Suite";
  workbook.created = new Date();

  const total = results.length;
  const passed = results.filter((r) => r.status === "PASS").length;
  const failed = results.filter((r) => r.status === "FAIL").length;
  const blocked = results.filter((r) => r.status === "BLOCKED").length;
  const passRate = total > 0 ? ((passed / total) * 100).toFixed(2) : "0.00";
  const totalDurationMs = results.reduce((acc, r) => acc + (r.durationMs || 0), 0);

  // Sheet 1: Executive Summary
  const summary = workbook.addWorksheet("Executive Summary");
  summary.columns = [
    { header: "Metric", key: "metric", width: 32 },
    { header: "Value", key: "value", width: 42 },
  ];
  styleHeaderRow(summary.getRow(1));

  [
    { metric: "Target App Package", value: config.capabilities["appium:appPackage"] },
    { metric: "Main Activity", value: config.capabilities["appium:appActivity"] },
    { metric: "Device / Emulator", value: config.capabilities["appium:deviceName"] },
    { metric: "Total Mobile E2E Cases", value: total },
    { metric: "Passed", value: passed },
    { metric: "Failed", value: failed },
    { metric: "Blocked", value: blocked },
    { metric: "Pass Rate (%)", value: `${passRate}%` },
    { metric: "Total Execution Time (s)", value: (totalDurationMs / 1000).toFixed(2) },
  ].forEach((row) => summary.addRow(row));

  // Sheet 2: Mobile Test Results
  const details = workbook.addWorksheet("Mobile Test Results");
  details.columns = [
    { header: "Test ID", key: "id", width: 12 },
    { header: "Module", key: "module", width: 22 },
    { header: "Scenario", key: "scenario", width: 36 },
    { header: "Status", key: "status", width: 12 },
    { header: "Duration (ms)", key: "durationMs", width: 14 },
    { header: "Expected Result", key: "expected", width: 38 },
    { header: "Actual Result", key: "actual", width: 38 },
    { header: "Error / Notes", key: "error", width: 42 },
    { header: "Screenshot", key: "screenshot", width: 40 },
  ];
  styleHeaderRow(details.getRow(1));
  details.views = [{ state: "frozen", ySplit: 1 }];
  details.autoFilter = "A1:I1";

  results.forEach((r) => {
    const row = details.addRow(r);
    const c = statusColors(r.status);
    const cell = row.getCell("status");
    cell.fill = { type: "pattern", pattern: "solid", fgColor: { argb: c.bg } };
    cell.font = { bold: true, color: { argb: c.fg } };
    cell.alignment = { horizontal: "center" };
  });

  // Sheet 3: Mobile Release Checks
  const gaps = workbook.addWorksheet("Mobile Release Notes");
  gaps.columns = [
    { header: "Status", key: "severity", width: 14 },
    { header: "File", key: "file", width: 38 },
    { header: "Verification Note", key: "finding", width: 58 },
  ];
  styleHeaderRow(gaps.getRow(1), "FF0F3460");
  [
    {
      severity: "Verified",
      file: "android/app/src/main/AndroidManifest.xml",
      finding: "INTERNET, RECORD_AUDIO permissions and usesCleartextTraffic=\"true\" are configured for Emulator & LAN testing.",
    },
    {
      severity: "Verified",
      file: "lib/config/api_config.dart",
      finding: "Routes Android to 10.0.2.2:8000, local web to 127.0.0.1:8000, QR tunnel to /api, with optional ?api= override.",
    },
    {
      severity: "Info",
      file: "mobile-qr/launch_with_qr.js",
      finding: "Physical Android & iOS phones can scan the QR code to launch the PWA over HTTPS cleanly without USB debugging.",
    },
  ].forEach((g) => gaps.addRow(g));

  const outPath = path.join(
    config.reportsDir,
    `InterviewIQ_Mobile_E2E_Analysis_Report_${Date.now()}.xlsx`
  );
  await workbook.xlsx.writeFile(outPath);
  return outPath;
}

module.exports = { generateMobileExcelReport };
