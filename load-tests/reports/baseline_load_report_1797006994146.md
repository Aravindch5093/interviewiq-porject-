# InterviewIQ Baseline / Load Test Report

- **Target:** `http://127.0.0.1:8765`
- **Virtual Users:** 100
- **Duration:** 60.33s
- **Total Requests:** 14343
- **Requests per Second (RPS):** **237.76 req/sec**
- **Response Time:** Average **419.3ms** | Min **148.1ms** | Max **2776.5ms** | P95 **586.9ms** | P99 **670.1ms**
- **Error Rate:** 0.00% (0 failed)
- **Verdict:** **PASS**

## Per-Endpoint Metrics

| Endpoint | Requests | RPS | Avg (ms) | Min (ms) | Max (ms) | P95 (ms) | Error % |
|---|---:|---:|---:|---:|---:|---:|---:|
| `POST /login` | 1500 | 24.87 | 272.76 | 148.12 | 1456.11 | 334.71 | 0% |
| `POST /calculate-job-match` | 5012 | 83.08 | 370.31 | 182.68 | 1432.14 | 423.28 | 0% |
| `POST /save-history` | 1451 | 24.05 | 424.21 | 221.08 | 2776.54 | 478.65 | 0% |
| `GET /history` | 4286 | 71.05 | 539.61 | 220.1 | 1839.38 | 622.97 | 0% |
| `GET /resume-history` | 2094 | 34.71 | 391.98 | 193.69 | 1729.33 | 453.12 | 0% |
