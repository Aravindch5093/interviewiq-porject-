# InterviewIQ — Baseline & Load Testing (100 Virtual Users / 60s)

Simulates **100 concurrent virtual users** running continuously for **1 minute (60s)** against the InterviewIQ FastAPI backend and measures **RPS**, **Average / Min / Max**, and **P50 / P90 / P95 / P99** response times.

## Option 1: Run Against Live Backend (`uvicorn main:app --port 8000`)
```powershell
cd load-tests
$env:TARGET_URL="http://127.0.0.1:8000"
$env:VUS="100"
$env:DURATION_SEC="60"
npm test
```

## Option 2: Run Isolated API/DB Benchmark (No Ollama/GPU Needed)
Terminal 1:
```powershell
cd load-tests
python mock_backend_server.py
```
Terminal 2:
```powershell
cd load-tests
$env:TARGET_URL="http://127.0.0.1:8765"
npm test
```

## Option 3: Run with Locust (Optional)
```powershell
cd load-tests
locust -f locustfile.py --host=http://127.0.0.1:8000 --users 100 --spawn-rate 20 --run-time 1m --headless
```

## Reports Generated
Each run writes timestamped files into `load-tests/reports/`:
- `baseline_load_report_<ts>.json`
- `baseline_load_report_<ts>.csv` (Excel-compatible)
- `baseline_load_report_<ts>.md`
