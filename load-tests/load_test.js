#!/usr/bin/env node
/**
 * InterviewIQ Baseline / Load Test Runner (Zero external dependencies)
 *
 * Default profile:
 *   - 100 concurrent virtual users (VUS=100)
 *   - 60 seconds continuous duration (DURATION_SEC=60)
 *   - Measures RPS, Average / Min / Max / P50 / P90 / P95 / P99 response times
 *   - Outputs JSON, CSV (Excel-ready), and Markdown reports into ./reports/
 */

const fs = require("fs");
const path = require("path");
const http = require("http");
const https = require("https");

const TARGET_URL = process.env.TARGET_URL || "http://127.0.0.1:8000";
const VUS = Number(process.env.VUS || 100);
const DURATION_SEC = Number(process.env.DURATION_SEC || 60);
const REQUEST_TIMEOUT_MS = Number(process.env.REQUEST_TIMEOUT_MS || 15000);
const THINK_TIME_MS = Number(process.env.THINK_TIME_MS || 0);
const MAX_AVG_MS = Number(process.env.MAX_AVG_MS || 500);
const MAX_P95_MS = Number(process.env.MAX_P95_MS || 1500);
const INCLUDE_AI = process.argv.includes("--include-ai") || process.env.INCLUDE_AI === "true";
const TEST_EMAIL = process.env.TEST_EMAIL || "loadtest@example.com";
const TEST_PASSWORD = process.env.TEST_PASSWORD || "StrongPass1!";

const REPORTS_DIR = path.resolve(__dirname, "reports");
fs.mkdirSync(REPORTS_DIR, { recursive: true });

const parsedTarget = new URL(TARGET_URL);
const isHttps = parsedTarget.protocol === "https:";
const transport = isHttps ? https : http;
const agent = new transport.Agent({
  keepAlive: true,
  maxSockets: Math.max(VUS * 2, 256),
  maxFreeSockets: Math.max(VUS, 128),
});

const SAMPLE_RESUME =
  "Jane Doe | jane@example.com | +1 555-234-5678 | linkedin.com/in/janedoe | github.com/janedoe\n" +
  "Skills: Python, FastAPI, Flutter, Dart, SQL, Docker, AWS, Git, Linux, REST API\n" +
  "Experience: Built and optimized backend microservices reducing latency by 40% across 3 systems.\n" +
  "Education: B.Tech Computer Science";

const SAMPLE_JD =
  "Looking for a Backend Engineer with Python, FastAPI, SQL, Docker, AWS, Git, and REST API skills " +
  "to build scalable interview preparation services.";

function buildScenarios() {
  const base = [
    {
      name: "POST /calculate-job-match",
      weight: 35,
      method: "POST",
      path: "/calculate-job-match",
      body: JSON.stringify({
        resume_text: SAMPLE_RESUME,
        job_description: SAMPLE_JD,
      }),
      expectedStatuses: [200],
    },
    {
      name: "GET /history",
      weight: 30,
      method: "GET",
      path: `/history?user_email=${encodeURIComponent(TEST_EMAIL)}`,
      body: null,
      expectedStatuses: [200],
    },
    {
      name: "GET /resume-history",
      weight: 15,
      method: "GET",
      path: "/resume-history",
      body: null,
      expectedStatuses: [200],
    },
    {
      name: "POST /save-history",
      weight: 10,
      method: "POST",
      path: "/save-history",
      body: () =>
        JSON.stringify({
          user_email: TEST_EMAIL,
          company: "LoadTest Corp",
          role: "Backend Engineer",
          confidence: 85,
          fillers: 1,
          hireability: 90,
          date: new Date().toISOString().slice(0, 19).replace("T", " "),
        }),
      expectedStatuses: [200],
    },
    {
      name: "POST /login",
      weight: 10,
      method: "POST",
      path: "/login",
      body: JSON.stringify({
        email: TEST_EMAIL,
        password: TEST_PASSWORD,
      }),
      expectedStatuses: [200, 401],
    },
  ];

  if (INCLUDE_AI) {
    base.push({
      name: "POST /generate-test",
      weight: 10,
      method: "POST",
      path: "/generate-test",
      body: JSON.stringify({
        category: "Technical",
        difficulty: "Easy",
        count: 3,
      }),
      expectedStatuses: [200],
    });
  }

  return base;
}

const SCENARIOS = buildScenarios();
const TOTAL_WEIGHT = SCENARIOS.reduce((sum, s) => sum + s.weight, 0);

function pickScenario() {
  let r = Math.random() * TOTAL_WEIGHT;
  for (const s of SCENARIOS) {
    r -= s.weight;
    if (r <= 0) return s;
  }
  return SCENARIOS[0];
}

function sendRequest(scenario, authToken = "") {
  return new Promise((resolve) => {
    const payload = typeof scenario.body === "function" ? scenario.body() : scenario.body;
    const headers = {
      Connection: "keep-alive",
    };
    if (authToken) {
      headers["Authorization"] = `Bearer ${authToken}`;
    }
    if (payload !== null) {
      headers["Content-Type"] = "application/json";
      headers["Content-Length"] = Buffer.byteLength(payload);
    }

    const reqPath =
      (parsedTarget.pathname === "/" ? "" : parsedTarget.pathname.replace(/\/$/, "")) +
      scenario.path;

    const startNs = process.hrtime.bigint();
    let settled = false;

    const finish = (statusCode, errorMsg, bytes) => {
      if (settled) return;
      settled = true;
      const elapsedMs = Number(process.hrtime.bigint() - startNs) / 1e6;
      const ok = errorMsg === null && scenario.expectedStatuses.includes(statusCode);
      resolve({
        endpoint: scenario.name,
        statusCode,
        latencyMs: elapsedMs,
        ok,
        error: errorMsg,
        bytes,
      });
    };

    const req = transport.request(
      {
        hostname: parsedTarget.hostname,
        port: parsedTarget.port || (isHttps ? 443 : 80),
        path: reqPath,
        method: scenario.method,
        headers,
        agent,
        timeout: REQUEST_TIMEOUT_MS,
      },
      (res) => {
        let bytes = 0;
        res.on("data", (chunk) => {
          bytes += chunk.length;
        });
        res.on("end", () => {
          finish(res.statusCode || 0, null, bytes);
        });
      }
    );

    req.on("timeout", () => {
      req.destroy(new Error(`Timeout after ${REQUEST_TIMEOUT_MS}ms`));
    });

    req.on("error", (err) => {
      finish(0, err.message || "Network error", 0);
    });

    if (payload !== null) {
      req.write(payload);
    }
    req.end();
  });
}

function percentile(sortedAsc, p) {
  if (sortedAsc.length === 0) return 0;
  const idx = Math.min(sortedAsc.length - 1, Math.floor((p / 100) * sortedAsc.length));
  return sortedAsc[idx];
}

function computeStats(latencies) {
  if (latencies.length === 0) {
    return { count: 0, min: 0, avg: 0, max: 0, p50: 0, p90: 0, p95: 0, p99: 0 };
  }
  const sorted = [...latencies].sort((a, b) => a - b);
  const sum = sorted.reduce((acc, v) => acc + v, 0);
  return {
    count: sorted.length,
    min: sorted[0],
    avg: sum / sorted.length,
    max: sorted[sorted.length - 1],
    p50: percentile(sorted, 50),
    p90: percentile(sorted, 90),
    p95: percentile(sorted, 95),
    p99: percentile(sorted, 99),
  };
}

function fmtMs(val) {
  return `${val.toFixed(1)}ms`;
}

function loginForToken() {
  return new Promise((resolve) => {
    const payload = JSON.stringify({ email: TEST_EMAIL, password: TEST_PASSWORD });
    const reqPath =
      (parsedTarget.pathname === "/" ? "" : parsedTarget.pathname.replace(/\/$/, "")) + "/login";
    const req = transport.request(
      {
        hostname: parsedTarget.hostname,
        port: parsedTarget.port || (isHttps ? 443 : 80),
        path: reqPath,
        method: "POST",
        headers: {
          "Content-Type": "application/json",
          "Content-Length": Buffer.byteLength(payload),
        },
        timeout: REQUEST_TIMEOUT_MS,
      },
      (res) => {
        let body = "";
        res.on("data", (chunk) => {
          body += chunk.toString();
        });
        res.on("end", () => {
          try {
            const parsed = JSON.parse(body);
            resolve(parsed.access_token || "");
          } catch (_) {
            resolve("");
          }
        });
      }
    );
    req.on("error", () => resolve(""));
    req.write(payload);
    req.end();
  });
}

async function main() {
  console.log("============================================================");
  console.log(" InterviewIQ Baseline / Load Test");
  console.log("============================================================");
  console.log(`Target URL       : ${TARGET_URL}`);
  console.log(`Virtual Users    : ${VUS}`);
  console.log(`Duration         : ${DURATION_SEC}s`);
  console.log(`Include AI Routes: ${INCLUDE_AI}`);
  const authToken = await loginForToken();
  console.log(`Auth Token       : ${authToken ? "Obtained (Bearer)" : "None (unauthenticated)"}`);
  console.log("Starting load generation...\n");

  const records = [];
  const startMs = Date.now();
  const endMs = startMs + DURATION_SEC * 1000;

  const progressTimer = setInterval(() => {
    const elapsedSec = Math.max(1, (Date.now() - startMs) / 1000);
    const currentRps = (records.length / elapsedSec).toFixed(1);
    const failures = records.filter((r) => !r.ok).length;
    console.log(
      `[t=${elapsedSec.toFixed(0)}s/${DURATION_SEC}s] Requests: ${records.length} | RPS: ${currentRps} req/sec | Failures: ${failures}`
    );
  }, 10000);

  async function runVirtualUser() {
    while (Date.now() < endMs) {
      const scenario = pickScenario();
      const res = await sendRequest(scenario, authToken);
      records.push(res);
      if (THINK_TIME_MS > 0 && Date.now() < endMs) {
        await new Promise((r) => setTimeout(r, THINK_TIME_MS));
      }
    }
  }

  const workers = Array.from({ length: VUS }, () => runVirtualUser());
  await Promise.all(workers);
  clearInterval(progressTimer);
  agent.destroy();

  const actualDurationSec = Math.max(0.001, (Date.now() - startMs) / 1000);
  const totalRequests = records.length;
  const successCount = records.filter((r) => r.ok).length;
  const failureCount = totalRequests - successCount;
  const errorRatePct = totalRequests > 0 ? (failureCount / totalRequests) * 100 : 0;
  const rps = totalRequests / actualDurationSec;
  const totalBytes = records.reduce((acc, r) => acc + r.bytes, 0);

  const allStats = computeStats(records.map((r) => r.latencyMs));

  const statusCounts = {};
  const byEndpoint = new Map();
  for (const r of records) {
    const codeKey = r.statusCode === 0 ? "NETWORK_ERROR" : String(r.statusCode);
    statusCounts[codeKey] = (statusCounts[codeKey] || 0) + 1;
    if (!byEndpoint.has(r.endpoint)) byEndpoint.set(r.endpoint, []);
    byEndpoint.get(r.endpoint).push(r);
  }

  const endpointSummary = [];
  for (const [ep, list] of byEndpoint.entries()) {
    const st = computeStats(list.map((x) => x.latencyMs));
    const epFails = list.filter((x) => !x.ok).length;
    endpointSummary.push({
      endpoint: ep,
      requests: list.length,
      rps: Number((list.length / actualDurationSec).toFixed(2)),
      failures: epFails,
      errorRatePct: Number(((epFails / list.length) * 100).toFixed(2)),
      avgMs: Number(st.avg.toFixed(2)),
      minMs: Number(st.min.toFixed(2)),
      maxMs: Number(st.max.toFixed(2)),
      p50Ms: Number(st.p50.toFixed(2)),
      p95Ms: Number(st.p95.toFixed(2)),
      p99Ms: Number(st.p99.toFixed(2)),
    });
  }

  const baselinePassed = allStats.avg <= MAX_AVG_MS && allStats.p95 <= MAX_P95_MS && errorRatePct < 1.0 && totalRequests > 0;

  console.log("\n============================================================");
  console.log(" BASELINE / LOAD TEST SUMMARY");
  console.log("============================================================");
  console.log(`Virtual Users        : ${VUS}`);
  console.log(`Elapsed Duration     : ${actualDurationSec.toFixed(2)}s`);
  console.log(`Total Requests       : ${totalRequests}`);
  console.log(`Successful Requests  : ${successCount}`);
  console.log(`Failed Requests      : ${failureCount} (${errorRatePct.toFixed(2)}%)`);
  console.log(`Requests/sec (RPS)   : ${rps.toFixed(2)} req/sec`);
  console.log(`Throughput           : ${(totalBytes / 1024 / actualDurationSec).toFixed(2)} KB/sec`);
  console.log("------------------------------------------------------------");
  console.log(" Response Time:");
  console.log(`   Average : ${fmtMs(allStats.avg)}`);
  console.log(`   Min     : ${fmtMs(allStats.min)}`);
  console.log(`   Max     : ${fmtMs(allStats.max)}`);
  console.log(`   P50     : ${fmtMs(allStats.p50)}`);
  console.log(`   P90     : ${fmtMs(allStats.p90)}`);
  console.log(`   P95     : ${fmtMs(allStats.p95)}`);
  console.log(`   P99     : ${fmtMs(allStats.p99)}`);
  console.log("------------------------------------------------------------");
  console.log(" Status Codes:", statusCounts);
  console.log(" Per-Endpoint Breakdown:");
  console.table(endpointSummary);
  console.log(`Baseline Verdict: ${baselinePassed ? "PASS" : "FAIL"}`);

  const ts = Date.now();
  const reportObj = {
    timestamp: new Date().toISOString(),
    targetUrl: TARGET_URL,
    virtualUsers: VUS,
    durationSeconds: Number(actualDurationSec.toFixed(2)),
    totalRequests,
    successfulRequests: successCount,
    failedRequests: failureCount,
    errorRatePct: Number(errorRatePct.toFixed(2)),
    rps: Number(rps.toFixed(2)),
    responseTimeMs: {
      average: Number(allStats.avg.toFixed(2)),
      min: Number(allStats.min.toFixed(2)),
      max: Number(allStats.max.toFixed(2)),
      p50: Number(allStats.p50.toFixed(2)),
      p90: Number(allStats.p90.toFixed(2)),
      p95: Number(allStats.p95.toFixed(2)),
      p99: Number(allStats.p99.toFixed(2)),
    },
    statusCounts,
    endpointSummary,
    baselineVerdict: baselinePassed ? "PASS" : "FAIL",
  };

  const jsonPath = path.join(REPORTS_DIR, `baseline_load_report_${ts}.json`);
  const csvPath = path.join(REPORTS_DIR, `baseline_load_report_${ts}.csv`);
  const mdPath = path.join(REPORTS_DIR, `baseline_load_report_${ts}.md`);

  fs.writeFileSync(jsonPath, JSON.stringify(reportObj, null, 2));

  const csvHeader = "Endpoint,Requests,RPS,Failures,ErrorRatePct,AvgMs,MinMs,MaxMs,P50Ms,P95Ms,P99Ms\n";
  const csvRows = endpointSummary
    .map(
      (e) =>
        `"${e.endpoint}",${e.requests},${e.rps},${e.failures},${e.errorRatePct},${e.avgMs},${e.minMs},${e.maxMs},${e.p50Ms},${e.p95Ms},${e.p99Ms}`
    )
    .join("\n");
  fs.writeFileSync(csvPath, csvHeader + csvRows + "\n");

  const mdContent = [
    "# InterviewIQ Baseline / Load Test Report",
    "",
    `- **Target:** \`${TARGET_URL}\``,
    `- **Virtual Users:** ${VUS}`,
    `- **Duration:** ${actualDurationSec.toFixed(2)}s`,
    `- **Total Requests:** ${totalRequests}`,
    `- **Requests per Second (RPS):** **${rps.toFixed(2)} req/sec**`,
    `- **Response Time:** Average **${fmtMs(allStats.avg)}** | Min **${fmtMs(allStats.min)}** | Max **${fmtMs(allStats.max)}** | P95 **${fmtMs(allStats.p95)}** | P99 **${fmtMs(allStats.p99)}**`,
    `- **Error Rate:** ${errorRatePct.toFixed(2)}% (${failureCount} failed)`,
    `- **Verdict:** **${baselinePassed ? "PASS" : "FAIL"}**`,
    "",
    "## Per-Endpoint Metrics",
    "",
    "| Endpoint | Requests | RPS | Avg (ms) | Min (ms) | Max (ms) | P95 (ms) | Error % |",
    "|---|---:|---:|---:|---:|---:|---:|---:|",
    ...endpointSummary.map(
      (e) =>
        `| \`${e.endpoint}\` | ${e.requests} | ${e.rps} | ${e.avgMs} | ${e.minMs} | ${e.maxMs} | ${e.p95Ms} | ${e.errorRatePct}% |`
    ),
    "",
  ].join("\n");
  fs.writeFileSync(mdPath, mdContent);

  console.log(`\nReports written:\n- ${jsonPath}\n- ${csvPath}\n- ${mdPath}`);
  process.exitCode = baselinePassed ? 0 : 1;
}

main();
