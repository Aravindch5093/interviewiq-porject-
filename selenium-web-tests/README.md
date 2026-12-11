# InterviewIQ — Selenium Web E2E Tests & Excel Analysis Report

End-to-end Selenium WebDriver suite (Node.js) covering the complete **InterviewIQ** Flutter Web application (`Login`, `Signup & OTP`, `Forgot Password`, `Dashboard`, `Resume Analyzer`, `Job Match`, `Company Interview`, `Mock Interview & MCQ Test`, `History`, `Profile`, `Settings`, and `Logout`) and generating a multi-sheet **Excel (`.xlsx`) Analysis Report**.

## Prerequisites
1. **Backend Running** (with Ollama `mistral` pulled and SMTP configured in `backend/.env`):
   ```powershell
   cd ..\backend
   uvicorn main:app --host 0.0.0.0 --port 8000
   ```
2. **Flutter Web App Running** (update `lib/config/api_config.dart` `baseUrl` from `http://10.0.2.2:8000` to `http://127.0.0.1:8000` when testing in desktop Chrome):
   ```powershell
   cd ..
   flutter run -d chrome --web-port=8080
   ```
   Or build & serve statically:
   ```powershell
   flutter build web
   npx serve build/web -l 8080
   ```
3. **Sample Resume Fixture** (for `WEB-07`):
   Place a sample PDF resume at `selenium-web-tests/fixtures/sample_resume.pdf` (or set `SAMPLE_RESUME_PATH`).

## Install & Run
```powershell
cd selenium-web-tests
npm install
$env:TEST_USER_EMAIL="your-verified-user@example.com"
$env:TEST_USER_PASSWORD="YourStrongPassword1!"
npm test
```

Run headless:
```powershell
npm run test:headless
```

## Excel Output
After execution, an `.xlsx` report is saved in `selenium-web-tests/reports/InterviewIQ_Web_E2E_Analysis_Report_<timestamp>.xlsx` with 4 sheets:
- **Executive Summary** (Pass/Fail/Blocked counts, pass %, timing, deployable status verdict)
- **Detailed Test Results** (All step outcomes, duration, errors, screenshot paths)
- **Module Analysis** (Per-module breakdown and latency stats)
- **Defects & Gaps** (Static deployment blockers + runtime failures)
