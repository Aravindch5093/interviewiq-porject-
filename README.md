# InterviewIQ — AI Interview & Career Preparation Platform

**InterviewIQ** is a full-stack Flutter + FastAPI application powered by local LLMs (`Ollama / Mistral`), speech-to-text (`faster-whisper`), audio prosody analysis (`librosa`), and OCR (`easyocr`).

---

## Core Features
- **Authentication & Security:** Signup with 6-digit email OTP verification, login with HS256 Bearer JWT authentication, forgot/reset password via OTP, and authenticated password change.
- **Company & Mock Interviews:** AI-generated HR, Technical, Mixed, and Behavioral interview questions (`POST /generate`), Text-to-Speech question playback, microphone recording, Whisper transcription, filler-word & energy confidence scoring, and AI feedback (`POST /analyze-audio`).
- **Aptitude & Skills MCQ Tests:** Timed multi-category MCQ generation (`POST /generate-test`) with duplicate prevention, live countdown timer, score breakdown, and explanations.
- **Resume ATS Analyzer:** Supports `.pdf`, `.docx`, `.odt`, `.rtf`, `.txt`, `.json`, `.jpg`, `.jpeg`, and `.png` (`POST /analyze-resume`) with deterministic 100-point ATS scoring + AI recommendations.
- **Job Match:** Compares resume skills and keywords against any job description (`POST /calculate-job-match`).
- **Profile, Streak & History:** Persistent user profile (`GET/PUT /profile`), daily practice streak tracking, and user-isolated history (`GET /history`).

---

## Project Structure
```text
interviewiq/
├── backend/
│   ├── main.py                  # FastAPI server, SQLite/SQLAlchemy models, AI & auth endpoints
│   ├── requirements.txt         # Python dependencies (includes python-dotenv)
│   └── test_backend.py          # Automated backend unit & endpoint tests
├── lib/
│   ├── config/api_config.dart   # Platform-aware & --dart-define API base URL
│   ├── models/user_model.dart   # User profile & session model
│   ├── services/                # AuthService (JWT & prefs) + ApiService
│   ├── widgets/                 # Reusable GlassCard & CustomButton
│   └── screens/                 # 17 Flutter UI screens
├── test/widget_test.dart        # Flutter unit & widget tests
├── selenium-web-tests/          # Node.js Selenium Web E2E + Excel (.xlsx) report generator
├── appium-mobile-tests/         # Node.js Appium UiAutomator2 Mobile E2E + Excel report
├── load-tests/                  # 100-VU 60s baseline/load test suite + isolated benchmark
└── TEST_CASES_AND_QA_REPORT.md  # 125 unique QA test cases & readiness report
```

---

## Quick Start

### 1. Backend Setup
1. Install and start [Ollama](https://ollama.com/) and pull the `mistral` model:
   ```powershell
   ollama pull mistral
   ```
2. Configure `backend/.env`:
   ```env
   SMTP_HOST=smtp.gmail.com
   SMTP_PORT=587
   SMTP_EMAIL=your-email@gmail.com
   SMTP_PASSWORD=your-app-password
   JWT_SECRET=change-this-to-a-long-random-secret
   ```
3. Install dependencies and run FastAPI:
   ```powershell
   cd backend
   pip install -r requirements.txt
   uvicorn main:app --host 0.0.0.0 --port 8000
   ```
   Health check: `GET http://127.0.0.1:8000/health`

### 2. Flutter App Setup
```powershell
flutter pub get
# Web (uses http://127.0.0.1:8000 automatically)
flutter run -d chrome --web-port=8080

# Android Emulator (uses http://10.0.2.2:8000 automatically)
flutter run

# Custom Backend URL
flutter run --dart-define=API_BASE_URL=https://api.yourdomain.com
```

---

## Running Tests & Excel Reports
- **300-Test Consolidated Excel Sheet:** [InterviewIQ_300_Tests_QA_and_Load_Report.xlsx](InterviewIQ_300_Tests_QA_and_Load_Report.xlsx)
- **Backend Unit & Endpoint Tests (257 tests):** `python -m unittest backend/test_backend.py -v`
- **Flutter UI/UX & Widget Tests (30 tests):** `flutter test test/widget_test.dart test/ui_ux_test.dart`
- **Selenium Web E2E + Excel Report:** see [selenium-web-tests/README.md](selenium-web-tests/README.md)
- **Appium Mobile E2E (Node.js):** see [appium-mobile-tests/README.md](appium-mobile-tests/README.md)
- **Security Suite (Unit + OWASP API Probes):** `python security-tests/run_security_suite.py`
- **Baseline / Load Tests (100 VUs, 60s):** see [load-tests/README.md](load-tests/README.md)

---

## Live Deployment & Tech Stack

### Deployment Links
- **Live Backend API (Railway):** https://interviewiq-backend-production.up.railway.app (`GET /health`)
- **Live Web App (GitHub Pages -> connected to Railway API):** https://aravindch5093.github.io/interviewiq-porject-/
- **Direct Connected Link:** https://aravindch5093.github.io/interviewiq-porject-/?api=https://interviewiq-backend-production.up.railway.app
- **Scan on iPhone & Android:** [mobile-qr/interviewiq_mobile_qr.png](mobile-qr/interviewiq_mobile_qr.png)

![InterviewIQ Mobile QR Code](mobile-qr/interviewiq_mobile_qr.png)

### Overall Tech Stack
- **Frontend (Android, Web PWA, Desktop):** Flutter `3.41.7`, Dart `3.11.5`, `http`, `flutter_tts`, `flutter_sound`, `file_picker`, `shared_preferences`, `flutter_secure_storage`
- **Backend API & Auth:** Python `3.12`, FastAPI `0.104.1`, Uvicorn `0.24.0`, Pydantic `2.5.0`, SQLAlchemy `2.0.23`, SQLite (WAL), Passlib (`pbkdf2_sha256`), HS256 JWT, Gmail SMTP
- **AI, Audio & Document Parsing:** Ollama (`mistral`, `llama3`, `neural-chat`), `faster-whisper`, `librosa`, `easyocr`, `PyPDF2`, `python-docx`, `odfpy`, `Pillow`
- **QA, Security, Load & DevOps:** `unittest`, `flutter_test`, Selenium WebDriver, Appium (`UiAutomator2`), ExcelJS, GitHub Actions CI/CD, GitHub Pages, Docker + Railway
