# InterviewIQ Baseline / Load Test Report

- **Target:** `http://127.0.0.1:8765`
- **Virtual Users:** 100
- **Duration:** 61.65s
- **Total Requests:** 6093
- **Requests per Second (RPS):** **98.83 req/sec**
- **Response Time:** Average **998.5ms** | Min **100.6ms** | Max **7697.6ms** | P95 **2165.2ms** | P99 **3647.6ms**
- **Error Rate:** 0.00% (0 failed)
- **Verdict:** **FAIL**

## Per-Endpoint Metrics

| Endpoint | Requests | RPS | Avg (ms) | Min (ms) | Max (ms) | P95 (ms) | Error % |
|---|---:|---:|---:|---:|---:|---:|---:|
| `POST /calculate-job-match` | 2196 | 35.62 | 605.48 | 100.59 | 3276.11 | 1128.91 | 0% |
| `GET /resume-history` | 861 | 13.97 | 1051.12 | 137.09 | 5045.03 | 1985.85 | 0% |
| `POST /login` | 620 | 10.06 | 1063.08 | 205.44 | 4266.87 | 2055.86 | 0% |
| `POST /save-history` | 625 | 10.14 | 1406.52 | 202.02 | 7697.59 | 3519.41 | 0% |
| `GET /history` | 1791 | 29.05 | 1290.4 | 170.3 | 5426.52 | 2407.71 | 0% |
