# InterviewIQ — Comprehensive QA Test Suite (125 Unique Test Cases) & Deployable Status Report

**Project:** InterviewIQ (Flutter Mobile/Client + FastAPI Python Backend)  
**Assessment Date:** 2026-12-11  
**Total Unique Test Cases:** 125 (`TC-001` through `TC-125`)

---

## 1. Executive Summary & Deployable Status

### Overall Deployable Status: **NOT PRODUCTION-READY (Pre-Beta / Local Prototype)**

InterviewIQ has a feature-rich core implementation spanning 17 Flutter screens and 13 FastAPI endpoints, but **critical blockers** prevent safe production deployment right now.

| Dimension | Status | Verdict | Key Findings |
|---|---|---|---|
| **Backend Core & AI APIs** | Implemented | Conditional | FastAPI app (`backend/main.py`) compiles cleanly and implements Auth/OTP, Question/Test generation (`ollama`), Audio analysis (`faster-whisper` + `librosa`), ATS Resume analysis (`PyPDF2`, `python-docx`, `easyocr`), Job Match, and History. |
| **Frontend UI Flows** | Implemented | Conditional | 17 screens exist (`lib/screens/`), covering Login, Signup, OTP Verification, Password Recovery/Change, Dashboard, Company/Mock Interview, Aptitude Test, Resume Analyzer, Job Match, History, Profile, Settings. |
| **Automated Tests** | Incomplete | **Blocker** | `test/widget_test.dart` is still the default Flutter counter template (fails against `InterviewIQApp`). Backend unit/API tests added in `backend/test_backend.py`. |
| **Security & Auth** | Incomplete | **Blocker** | No JWT/session tokens on API routes. Unauthenticated `GET /history` (when `user_email` omitted) and `GET /resume-history` expose all users' records. `POST /change-password` and `POST /save-history` have no bearer/session verification. |
| **Build & Dependencies** | Incomplete | **Blocker** | `backend/requirements.txt` omits `python-dotenv` (imported in `main.py`). `android/app/src/main/AndroidManifest.xml` omits `INTERNET` permission and `usesCleartextTraffic` for release builds. `lib/config/api_config.dart` hardcodes emulator URL `http://10.0.2.2:8000`. |
| **Feature & UI Parity** | Partial | Warning | Resume picker allows `.odt`, `.rtf`, `.json`, `.txt`, but `/analyze-resume` rejects them (`Unsupported format`). Theme toggle callback in `LoginScreen`/`ProfileScreen` is a no-op. `ProfileScreen` fields (`careerGoal`, `interviewLevel`, `practiceStreak`) are never written. Orphaned screens (`TestSetupScreen`, `ResetPasswordScreen`) & 5 empty 0-byte scaffold files exist. |
| **Runtime Operations** | Partial | Warning | `/analyze-audio` leaks temp audio files (`os.unlink` missing) and can return negative confidence scores. `WhisperModel` and `easyocr.Reader` load at module import time; `ollama.chat` runs synchronously inside `async def` handlers. Relative `sqlite:///users.db` created two separate DB files (`interviewiq/users.db` and `backend/users.db`). |

---

### Release Readiness Checklist (Before Deployment)

1. **Must-Fix Blockers (P0):**
   - Add token/session authentication (`JWT`/Bearer) to `/generate`, `/generate-test`, `/analyze-audio`, `/analyze-resume`, `/save-history`, `/history`, `/resume-history`, and `/change-password`, and enforce ownership filtering.
   - Add `python-dotenv` to `backend/requirements.txt`.
   - Add `<uses-permission android:name="android.permission.INTERNET"/>` to `android/app/src/main/AndroidManifest.xml` and replace hardcoded `http://10.0.2.2:8000` with environment/flavor configuration (`--dart-define` or HTTPS endpoint).
   - Replace the broken counter smoke test in `test/widget_test.dart` with real InterviewIQ widget tests and expand CI test execution.
2. **High-Priority Fixes (P1):**
   - Align `/analyze-resume` supported file formats with `ResumeAnalyzerScreen` (`FilePicker` allows `.txt`, `.odt`, `.rtf`, `.json` — either parse them or remove them from `allowedExtensions`).
   - Add `finally: os.unlink(temp_path)` in `/analyze-audio` and clamp `confidence_score` to `[0, 100]` using `max(0, min(100, ...))`; use word-boundary regex for filler words (`\bso\b`, `\blike\b`) instead of `.count()`.
   - Wire `toggleTheme` from `InterviewIQApp` properly to `DashboardScreen` and `SettingsScreen`, or use `InheritedWidget`/provider state.
   - Use an absolute/env-configured SQLite path (or PostgreSQL in production) so `users.db` does not depend on working directory.
3. **Cleanup (P2):**
   - Implement or remove the 5 empty 0-byte files (`user_model.dart`, `api_service.dart`, `auth_service.dart`, `custom_button.dart`, `glass_card.dart`), remove unused `TestSetupScreen` / `ResetPasswordScreen` / `ResumeHistory` model, and update `README.md`.

---

## 2. Test Suite Overview

| Category | ID Range | Count | Focus |
|---|---|---|---|
| **UI/UX Testing** | `TC-001` – `TC-030` | 30 | Visual layout, glassmorphism, state indicators, timers, navigation, responsiveness, accessibility |
| **Functional Testing** | `TC-031` – `TC-065` | 35 | End-to-end user journeys, API integration, audio/OCR/AI flows, persistence, migrations |
| **Unit Testing** | `TC-066` – `TC-095` | 30 | Isolated backend & frontend functions: ATS scoring, Job Match math, OTP/password helpers, JSON cleaning, Dart models/scoring |
| **Validation & Security Testing** | `TC-096` – `TC-125` | 30 | Input constraints, boundaries, error codes, auth isolation, file limits, temp cleanup |
| **Total** | **`TC-001` – `TC-125`** | **125** | **100% Unique Scenarios** |

---

## 3. UI/UX Test Cases (`TC-001` – `TC-030`)

| ID | Screen / Component | Test Scenario | Preconditions / Steps | Expected Result |
|---|---|---|---|---|
| `TC-001` | `LoginScreen` | Initial launch UI & gradient backdrop | Launch `InterviewIQApp` fresh. | `LoginScreen` renders dark gradient background, glass card, email/password fields, Login button, Forgot Password link, Sign Up link. |
| `TC-002` | `LoginScreen` | Password visibility eye-icon toggle | Type `"Secret123!"` in password field; tap suffix visibility icon twice. | First tap reveals plain text (`obscureText == false`); second tap masks characters again. |
| `TC-003` | `LoginScreen` | Loading spinner & button lock during login | Enter valid credentials and tap Login against slow server. | Login button displays `CircularProgressIndicator` / disabled state (`isLoading == true`) preventing duplicate submissions. |
| `TC-004` | `SignupScreen` | Real-time password strength indicator — Very Weak | Enter `"ab"` in password field. | Strength meter shows `"Very Weak"` (score 1/5: lowercase only) and 4 requirement rows remain unchecked. |
| `TC-005` | `SignupScreen` | Real-time password strength indicator — Very Strong | Enter `"Abcdef1!"` in password field. | All 5 requirement indicators (8+ chars, uppercase, lowercase, number, special char) turn valid and meter shows `"Very Strong"`. |
| `TC-006` | `SignupScreen` | Keyboard dismissal on submit | Focus email input, open soft keyboard, tap Sign Up button. | `FocusScope.of(context).unfocus()` dismisses keyboard cleanly before validation/HTTP request. |
| `TC-007` | `VerifyEmailScreen` | 60-second resend OTP countdown display | Navigate to `VerifyEmailScreen` from Signup. | Countdown starts at `60` and decrements every second; Resend OTP button remains inactive while `secondsRemaining > 0`. |
| `TC-008` | `VerifyEmailScreen` | Resend OTP button activation at 0s | Wait until `secondsRemaining == 0`. | Countdown stops at `0` and Resend OTP action becomes enabled/clickable. |
| `TC-009` | `ForgotPasswordScreen` | Two-stage OTP reveal transition | Enter registered email and tap Send OTP (200 OK). | UI switches `otpSent = true`, revealing 6-digit OTP, new password, confirm password fields, and Reset Password button. |
| `TC-010` | `ChangePasswordScreen` | Independent obscure toggles for 3 password fields | Tap eye icons on Current, New, and Confirm password fields independently. | Each field's visibility toggles independently without affecting the other two fields. |
| `TC-011` | `ChangePasswordScreen` | Success modal dialog barrier & navigation pop | Submit valid password change (200 OK). | Non-dismissible (`barrierDismissible: false`) `AlertDialog` appears; confirming pops twice back to `SettingsScreen`. |
| `TC-012` | `DashboardScreen` | Quick-action glass cards layout & scrollability | Open `DashboardScreen` on a small viewport (e.g., 360x640). | All 5 glass cards (Resume Analyzer, Job Match, Company Interview, Mock Interview, Interview History) and Tip card scroll smoothly without overflow. |
| `TC-013` | `DashboardScreen` | Navigation drawer sections & items | Open hamburger drawer on `DashboardScreen`. | Drawer header shows InterviewIQ branding; sections display Main, Career Tools, Interview, Insights, Account, and red Logout item. |
| `TC-014` | `InterviewSetupScreen` | Dropdown selections for type & count | Open `InterviewSetupScreen`; change type to `"Technical"` and count to `15`. | Dropdowns update cleanly (`"HR"`, `"Technical"`, `"Mixed"`, `"Behavioral"` and `5, 10, 15, 20 Questions`) with readable white text on dark menu. |
| `TC-015` | `QuestionScreen` | Loading screen during `/generate` | Start interview from setup screen. | Full-screen dark gradient with white `CircularProgressIndicator` displays while waiting for `/generate`. |
| `TC-016` | `QuestionScreen` | Active recording visual state toggle | Tap Record button, allow mic permission, then tap Stop. | UI reflects `isRecording == true` during capture and resets `isRecording == false` on stop before showing AI feedback dialog. |
| `TC-017` | `MockInterviewScreen` | Mode cards distinct styling & button icons | Open `MockInterviewScreen`. | Interview card displays mic icon (`Icons.mic`); Aptitude & Skills Test card displays play icon (`Icons.play_arrow`), both readable inside `glassBox`. |
| `TC-018` | `TestScreen` | Countdown timer `MM:SS` formatting | Start a 10-question test. | Header timer renders zero-padded `MM:SS` format and ticks down once per second without flickering. |
| `TC-019` | `TestScreen` | Selected MCQ option highlight & navigation | Tap option B on Q1, tap Next, then tap Previous. | Option B stays visually highlighted on Q1 when navigating back from Q2. |
| `TC-020` | `TestScreen` | Results color coding across score bands | Finish tests scoring `85%`, `65%`, and `35%`. | `resultColor()` renders green accent (`>=80`), orange accent (`>=60`), and red accent (`<60`) respectively, plus per-question explanations. |
| `TC-021` | `ResumeAnalyzerScreen` | Loading indicator & field reset on re-upload | Analyze one resume, then pick a second file. | Previous `atsScore`, `atsBreakdown`, `detectedSkills`, `recommendations`, and `result` clear immediately when second upload starts. |
| `TC-022` | `ResumeAnalyzerScreen` | ATS breakdown & skill chips visual rendering | Complete resume analysis returning 8 breakdown categories and 10 skills. | Score badge, category progress bars, skill chips, AI feedback text, and "Match Resume With Job Description" gradient button render without clipping. |
| `TC-023` | `JobMatchScreen` | Auto-loaded saved resume indicator | Analyze a resume first, then open `JobMatchScreen` from Dashboard. | Screen shows saved resume filename/status loaded from `SharedPreferences` (`saved_resume_text`). |
| `TC-024` | `JobMatchScreen` | Empty saved resume prompt state | Open `JobMatchScreen` with no prior resume analyzed. | UI indicates no saved resume is available rather than silently sending an empty request. |
| `TC-025` | `HistoryScreen` | Mixed activity card types & score badge colors | Load history containing `company_interview`, `mock_interview`, `test`, and `resume_analysis`. | Each card shows type-appropriate badge/title/date and `scoreColor()` thresholds (`>=80` green, `>=60` orange, `<60` red). |
| `TC-026` | `HistoryScreen` | Empty history state when no attempts exist | Log in as a brand-new verified user and open `HistoryScreen`. | Loading spinner finishes cleanly and shows an empty-state message instead of crashing or hanging. |
| `TC-027` | `ProfileScreen` | Default fallback display for unset profile fields | Open `ProfileScreen` for newly logged-in user. | Name and email render from `SharedPreferences`; unset `careerGoal`, `interviewLevel`, `practiceStreak` display `"Not set"` and `"0 days"`. |
| `TC-028` | `ProfileScreen` | Reload profile state upon returning from Settings | Tap Settings icon in `ProfileScreen` app bar, then navigate back. | `openSettings()` awaits `Navigator.push` and triggers `loadProfile()` on return. |
| `TC-029` | `SettingsScreen` | Dark Mode switch visual persistence & callback defect | Toggle Dark Mode switch in `SettingsScreen` opened after Login. | Switch toggles and persists `darkMode` in `SharedPreferences`, **currently defective** for live `MaterialApp` theme update because `LoginScreen` passes a no-op `onThemeChange`. |
| `TC-030` | `SettingsScreen` | About InterviewIQ dialog presentation | Tap `"About InterviewIQ"` tile. | `showAboutDialog` renders `"InterviewIQ"`, `"1.0.0"`, and legalese text cleanly. |

---

## 4. Functional Test Cases (`TC-031` – `TC-065`)

| ID | Feature / Flow | Test Scenario | Preconditions / Steps | Expected Result |
|---|---|---|---|---|
| `TC-031` | Signup & OTP | Successful new user registration | `POST /signup` with unique valid name, email, strong password; SMTP configured. | User row created with `email_verified=False`; hashed 6-digit OTP stored in `email_otps` (purpose=`"signup"`); OTP email sent; navigates to `VerifyEmailScreen`. |
| `TC-032` | Signup & OTP | Re-signup for unverified existing account | Call `POST /signup` again with same unverified email and updated name/password. | Updates `existing.name` and `existing.password`, deletes old `"signup"` OTP, sends new OTP, returns `200` `requires_verification: true`. |
| `TC-033` | Email Verification | Verify email with valid 6-digit OTP | Submit OTP received by email to `POST /verify-email`. | `User.email_verified` becomes `True`; `EmailOTP` record deleted; `VerifyEmailScreen` navigates to `LoginScreen` clearing route stack. |
| `TC-034` | Email Verification | Resend OTP for unverified user | Wait 60s on `VerifyEmailScreen` and tap Resend (`POST /resend-otp`). | Old OTP deleted, new 6-digit OTP generated with fresh 10-minute expiry, email sent, timer resets to 60s. |
| `TC-035` | Login & Persistence | Successful login & credential persistence | Enter verified email & password in `LoginScreen`; tap Login (`POST /login`). | Saves `isLoggedIn=true`, `email`, `savedEmail`, `name`, `rememberLogin=true` in `SharedPreferences` and `savedPassword` in `FlutterSecureStorage`; opens `DashboardScreen`. |
| `TC-036` | Login & Logout | Logout preserves saved autofill credentials | Tap Logout in `DashboardScreen` drawer, then view `LoginScreen`. | `isLoggedIn` is removed, route stack cleared to `LoginScreen`, and saved email/password autofill remains intact as commented in `logout()`. |
| `TC-037` | Password Recovery | Complete forgot-password & reset flow | Tap `"Forgot Password?"` -> enter verified email (`POST /forgot-password`) -> enter 6-digit OTP + strong new password (`POST /reset-password`) -> login with new password. | Reset OTP verified & deleted, password re-hashed in `users`, login succeeds with new password and fails with old password. |
| `TC-038` | Change Password | Authenticated user changes password in Settings | Open `SettingsScreen` -> Change Password -> enter current & valid new password (`POST /change-password`). | Backend verifies `current_password`, updates hash in `users`, returns `200`, and subsequent login works only with new password. |
| `TC-039` | Company Interview | Generate company & role questions | In `InterviewSetupScreen`, enter `"Google"`, `"Backend Engineer"`, `"Technical"`, `5` -> Start (`POST /generate`). | Backend prompts `ollama.chat(model="mistral")` and returns `{"questions": [...]}`; `QuestionScreen` displays first question. |
| `TC-040` | Voice Playback | Text-to-Speech question narration | Open `QuestionScreen` and trigger TTS speaker button. | `FlutterTts` speaks the current interview question text aloud. |
| `TC-041` | Audio Analysis | Record, upload, transcribe, and score answer | Record spoken answer on `QuestionScreen`, stop recording -> `POST /analyze-audio` multipart WAV/AAC file. | `WhisperModel` transcribes audio, `librosa` computes duration & RMS energy, `ollama.chat` returns strengths/weaknesses/suggestions, UI displays `AI Feedback` dialog. |
| `TC-042` | Interview History Save | Final interview report persistence | Complete interview questions in `QuestionScreen` -> `showReport()` calls `POST /save-history`. | Row saved in `history` table with normalized `user_email`, `company`, `role`, `confidence`, `fillers`, `hireability`, `date`; Final Report dialog shows average score. |
| `TC-043` | Mock Interview | Launch Mock Interview session | In `MockInterviewScreen`, enter target role `"Data Analyst"`, select `"Mixed"`, `10` questions -> Start. | Navigates to `QuestionScreen` with `company: "Mock Interview"`, `role: "Data Analyst"`, `type: "Mixed"`, `count: 10`. |
| `TC-044` | MCQ Test Generation | Generate unique placement test questions | In `MockInterviewScreen`, select category `"Technical"`, `"Medium"`, `5` -> Start Test (`POST /generate-test`). | Backend queries last 100 `GeneratedTestQuestion` rows for exclusion, validates Mistral JSON output, saves new questions to DB, returns 5 valid 4-option MCQs. |
| `TC-045` | MCQ Test Execution | Manual test submission & history logging | Answer all 5 questions in `TestScreen` and tap Submit. | Computes score/percentage/hireability, posts `"Aptitude & Skills Test"` record to `POST /save-history`, and displays `submitted = true` results breakdown. |
| `TC-046` | MCQ Test Timer | Automatic submission when timer hits zero | Start test and let `secondsRemaining` count down to `0`. | `startTimer()` cancels timer and automatically invokes `submitTest()`, saving current answers to history. |
| `TC-047` | Resume Analyzer (PDF) | Upload & analyze digital PDF resume | Pick a text-based `.pdf` resume -> `POST /analyze-resume` with `user_email`. | `PyPDF2` extracts text, `calculate_ats_score` computes score/breakdown/skills/recommendations, `ollama` generates review, record saved to `resume_analysis_history`, `saved_resume_text` cached in `SharedPreferences`. |
| `TC-048` | Resume Analyzer (DOCX) | Upload & analyze `.docx` resume | Pick a `.docx` file -> `POST /analyze-resume`. | `python-docx` extracts paragraph text, returns full ATS breakdown + AI analysis + `resume_text`. |
| `TC-049` | Resume Analyzer (Image) | Upload & OCR image resume (`.png`/`.jpg`) | Pick a clear `.png` or `.jpg` resume screenshot -> `POST /analyze-resume`. | `easyocr.Reader` extracts text lines, runs ATS scoring + AI feedback, and unlinks temp image file in `finally`. |
| `TC-050` | Resume Analyzer (Parity Bug) | Upload `.txt` / `.odt` / `.rtf` / `.json` allowed by UI | Pick a `.txt` or `.odt` resume (allowed by `FilePicker` in `ResumeAnalyzerScreen`). | **Currently fails:** Backend `/analyze-resume` only branches on `.pdf`, `.docx`, `.jpg/.jpeg/.png` and returns `{"error": "Unsupported format"}`. |
| `TC-051` | Resume -> Job Match | Deep-link resume text to Job Match | After analyzing resume, tap `"Match Resume With Job Description"`. | Navigates to `JobMatchScreen(resumeText: resumeText)`, pre-populating resume text without re-uploading. |
| `TC-052` | Job Match | Calculate resume vs job description match | Enter job description and tap Analyze (`POST /calculate-job-match`). | Returns `job_match_score`, `skill_match_percentage`, `keyword_match_percentage`, `job_required_skills`, `matched_skills`, `missing_skills`, and `recommendations`. |
| `TC-053` | History Aggregation | Fetch unified user history | Open `HistoryScreen` -> `GET /history?user_email=<email>`. | Returns combined `InterviewHistory` (classified as `test`, `mock_interview`, `company_interview`) and `ResumeAnalysisHistory` (`resume_analysis`) sorted by `date` descending. |
| `TC-054` | Resume History API | Fetch resume-only history endpoint | Send `GET /resume-history`. | Returns `ResumeAnalysisHistory` rows ordered by `id` descending with split `detected_skills` and `recommendations` lists. |
| `TC-055` | DB Migration | Automatic schema upgrade on legacy SQLite DB | Start backend against an older `users.db` missing `users.email_verified`, `history.user_email`, `resume_analysis_history.user_email`. | `migrate_existing_database()` executes `ALTER TABLE` statements adding the missing columns without data loss. |
| `TC-056` | OTP Lifecycle | SMTP failure rolls back stored OTP | Configure invalid SMTP credentials and trigger `POST /signup`. | `create_and_send_otp()` catches exception, deletes the newly added `EmailOTP` record, commits rollback, and raises HTTP 500. |
| `TC-057` | Progress Shortcut | Drawer `"Progress"` opens History | Open Dashboard drawer and tap `"Progress"`. | Navigates to `HistoryScreen` (same destination as `"History"`). |
| `TC-058` | Cross-Screen Auth | Verify email blocks unverified user login | Sign up without verifying OTP, then attempt `POST /login`. | Backend returns `403` `"Please verify your email before logging in."`; `LoginScreen` displays prompt/navigation to verify. |
| `TC-059` | Interview Report | Fallback when user email missing in prefs | Clear `"email"` from `SharedPreferences` and finish `QuestionScreen`. | `showReport()` logs missing email, skips `/save-history` gracefully, and still shows Final Report `AlertDialog`. |
| `TC-060` | Test Deduplication | Previously generated questions excluded | Generate test twice for same category `"Aptitude"`. | First batch is persisted in `generated_test_questions`; second call includes those questions in prompt's `PREVIOUS QUESTIONS THAT MUST NOT BE REPEATED` block. |
| `TC-061` | Resume Persistence | Re-opening Job Match reloads cached resume | Analyze resume, close `JobMatchScreen`, reopen from Dashboard. | `loadSavedResume()` reads `saved_resume_text` and `saved_resume_filename` from `SharedPreferences`. |
| `TC-062` | Audio Analysis | Handling empty/silent audio recording | Upload valid silent audio clip to `POST /analyze-audio`. | `WhisperModel` yields empty transcript (`""`), `filler_count == 0`, returns `200` with transcript and AI feedback (no crash). |
| `TC-063` | JSON Cleanup | Mistral wraps MCQ JSON in markdown fences | Mock `ollama.chat` returning ````json\n[...]\n```` with preamble text. | `clean_generated_json()` strips fences/preamble so `json.loads()` succeeds and `/generate-test` returns `200`. |
| `TC-064` | Orphaned Screens | Check reachability of `TestSetupScreen` & `ResetPasswordScreen` | Inspect all `Navigator.push` routes across `lib/screens/`. | **Finding:** Neither `TestSetupScreen` nor `ResetPasswordScreen` is reachable from any screen (dead code). |
| `TC-065` | Error Recovery | Backend unreachable during Resume Analysis | Stop FastAPI server and upload a PDF in `ResumeAnalyzerScreen`. | App catches timeout/socket error and displays friendly `"Connection Error: Cannot reach the backend server..."` message without crashing. |

---

## 5. Unit Test Cases (`TC-066` – `TC-095`)

| ID | Target Function / Class | Unit Case | Input | Expected Output / Behavior |
|---|---|---|---|---|
| `TC-066` | `validate_password` | Too short (<8 chars) | `"Aa1!xyz"` (7 chars) | `(False, "Password must contain at least 8 characters.")` |
| `TC-067` | `validate_password` | Missing uppercase letter | `"abcdef1!"` | `(False, "Password must contain at least one uppercase letter.")` |
| `TC-068` | `validate_password` | Missing lowercase letter | `"ABCDEF1!"` | `(False, "Password must contain at least one lowercase letter.")` |
| `TC-069` | `validate_password` | Missing numeric digit | `"Abcdefg!"` | `(False, "Password must contain at least one number.")` |
| `TC-070` | `validate_password` | Missing special character | `"Abcdef12"` | `(False, "Password must contain at least one special character.")` |
| `TC-071` | `validate_password` | Exact 8-character valid password | `"Abcdef1!"` | `(True, "Strong password")` |
| `TC-072` | `generate_otp` | Range & digit format check | Call `generate_otp()` 100 times | Every result is a 6-character numeric string between `"100000"` and `"999999"`. |
| `TC-073` | `hash_otp` | Deterministic SHA-256 digest | `hash_otp("123456")` twice | Returns identical 64-char hex digest matching `hashlib.sha256(b"123456").hexdigest()`. |
| `TC-074` | `verify_otp_code` | Valid OTP deletes record | Matching OTP before `expires_at` and `< 5` attempts | Returns `True` and deletes `EmailOTP` row from DB. |
| `TC-075` | `verify_otp_code` | Wrong OTP increments attempt counter | Non-matching OTP on record with `attempts=0` | Raises HTTP `400` `"Invalid OTP."` and persists `attempts == 1`. |
| `TC-076` | `verify_otp_code` | Lockout at 5 failed attempts | Record with `attempts=5`, even if correct OTP supplied | Raises HTTP `400` `"Too many incorrect OTP attempts. Please request a new OTP."` |
| `TC-077` | `verify_otp_code` | Expired OTP cleanup | Record with `expires_at` in the past | Deletes expired `EmailOTP` row and raises HTTP `400` `"OTP expired. Please request a new OTP."` |
| `TC-078` | `clean_generated_json` | Strips markdown code fences | ```` ```json\n[{"a":1}]\n``` ```` | Returns `'[{"a":1}]'`. |
| `TC-079` | `clean_generated_json` | Extracts array from surrounding prose | `'Here is the list:\n[{"q": "hi"}]\nHope this helps!'` | Returns `'[{"q": "hi"}]'`. |
| `TC-080` | `clean_generated_json` | Plain JSON without brackets/fences | `'No array here'` | Returns `'No array here'` safely without raising `IndexError`. |
| `TC-081` | `calculate_ats_score` | Contact info maximum 10 points | Text with email, phone `+1-555-123-4567`, `linkedin.com`, `github.com` | `breakdown["Contact Information"] == 10`. |
| `TC-082` | `calculate_ats_score` | Section score capped at 20 points | Text containing all 6 section headings (`summary`, `skills`, `experience`, `education`, `projects`, `certifications`) | Raw sum 20 capped at `breakdown["Resume Sections"] == 20`. |
| `TC-083` | `calculate_ats_score` | Technical skills deduplication & tiers | Resume repeating `"python"` 5 times plus `"sql"` and `"git"` (3 unique skills) | `len(detected_skills) == 3`, `breakdown["Skills & Keywords"] == 6`. |
| `TC-084` | `calculate_ats_score` | Year exclusion in quantified metrics | Resume with `"2022 2023 2024"` only vs `"2024 40% 3x 12"` | Years `2020–2026` excluded; `"40%"`, `"12"` counted toward `Quantified Achievements`. |
| `TC-085` | `calculate_ats_score` | ATS formatting penalties | Text with `">>>"`, `"|||"`, and >3% non-ASCII characters | `breakdown["ATS-Friendly Structure"]` drops from `10` to `4` (`10 - 3 - 2 - 1`). |
| `TC-086` | `calculate_ats_score` | Recommendations for bare resume | Minimal text `"John Doe"` | Includes all 7 missing recommendations (LinkedIn, GitHub, Skills, Experience, Projects, action verbs, numbers, skills count — 8 total). |
| `TC-087` | `calculate_job_match` | Weighted score formula (70/30) | Resume matching 2/2 job skills (`100%`) and partial keywords | `job_match_score == int(skill_match * 0.70 + keyword_match * 0.30)`. |
| `TC-088` | `calculate_job_match` | Zero required skills division guard | Job description containing none of `common_skills` | `skill_match_percentage == 0` (no `ZeroDivisionError`). |
| `TC-089` | `calculate_job_match` | Stop-word exclusion in keywords | Job description with `"experience years strong developer required"` | Stop words excluded from `job_keywords` denominator. |
| `TC-090` | `calculate_job_match` | Missing skills & low-match recommendations | Job requires `python`, `docker`, `aws`; resume has only `python` | `missing_skills == ["aws", "docker"]`; recommendations include missing skills list and `< 60%` warning. |
| `TC-091` | `TestQuestion.fromJson` (Dart) | Parses complete and partial JSON maps | Valid map and map with missing keys | Valid map populates fields; missing keys fall back to `""`, `[]`, `0` safely. |
| `TC-092` | `TestScreen` `formatTime` (Dart) | Seconds to `MM:SS` conversion | `0`, `9`, `65`, `600` | `"00:00"`, `"00:09"`, `"01:05"`, `"10:00"`. |
| `TC-093` | `TestScreen` `calculatePercentage` (Dart) | Empty question list guard & rounding | `questions = []` and 2/3 correct | Returns `0` when empty; returns `67` for 2/3. |
| `TC-094` | `TestScreen` hireability tiers (Dart) | Score-to-hireability mapping | Percentages `80`, `79`, `60`, `40`, `39` | Maps to `90`, `75`, `75`, `60`, `40` respectively. |
| `TC-095` | `SignupScreen` `strengthText` (Dart) | Password strength score mapping | Scores `0..5` | Maps to `"Very Weak"`, `"Weak"`, `"Medium"`, `"Strong"`, `"Very Strong"`. |

---

## 6. Validation, Boundary & Security Test Cases (`TC-096` – `TC-125`)

| ID | Endpoint / Screen | Validation / Security Scenario | Input / Action | Expected Result |
|---|---|---|---|---|
| `TC-096` | `POST /signup` | Blank / whitespace-only name | `name: "   "`, valid email & password | HTTP `400` `"Name is required."` |
| `TC-097` | `POST /signup` | Invalid email missing `@` | `email: "user.example.com"` | HTTP `400` `"Please enter a valid email address."` |
| `TC-098` | `POST /signup` | Email normalization on duplicate signup | Verify `"User@Test.com"`, then signup with `"  user@test.com "` | HTTP `400` `"An account with this email already exists."` |
| `TC-099` | `POST /signup` | Weak password rejected server-side | Bypass UI and send `password: "weak"` directly to `/signup` | HTTP `400` with `validate_password()` failure detail. |
| `TC-100` | `POST /login` | Unregistered email | `email: "nobody@test.com"`, any password | HTTP `401` `"Invalid email or password."` |
| `TC-101` | `POST /login` | Wrong password for verified account | Correct email, incorrect password | HTTP `401` `"Invalid email or password."` (same message prevents enumeration). |
| `TC-102` | `LoginScreen` | Empty email or password client check | Tap Login with empty email or empty password | Displays validation message locally without firing `/login` HTTP request. |
| `TC-103` | `VerifyEmailScreen` | OTP shorter or longer than 6 chars | Enter `"12345"` and tap Verify | Shows `"Please enter the 6-digit OTP."` without calling `/verify-email`. |
| `TC-104` | `POST /verify-email` | Non-existent email | `email: "missing@test.com", otp: "123456"` | HTTP `404` `"Account not found."` |
| `TC-105` | `POST /resend-otp` | Already verified email | Call `/resend-otp` for verified user | HTTP `400` `"Email is already verified."` |
| `TC-106` | `POST /resend-otp` | Non-existent email privacy check | Call `/resend-otp` for unknown email | HTTP `200` generic message `"If the account exists, a new OTP has been sent."` |
| `TC-107` | `POST /forgot-password` | Non-existent email privacy check | Call `/forgot-password` with unknown email | HTTP `200` generic message (no user enumeration). |
| `TC-108` | `POST /forgot-password` | Unverified account blocked from reset | Call `/forgot-password` for unverified user | HTTP `403` `"Please verify your email before resetting your password."` |
| `TC-109` | `POST /reset-password` | Weak `new_password` rejected | Valid OTP/email with `new_password: "123"` | HTTP `400` password strength message; existing password unchanged. |
| `TC-110` | `POST /change-password` | Same current & new password rejected | `current_password == new_password` | HTTP `400` `"New password must be different from your current password."` |
| `TC-111` | `POST /change-password` | Wrong current password | Wrong `current_password`, strong `new_password` | HTTP `401` `"Current password is incorrect."` |
| `TC-112` | `POST /change-password` | Missing authentication token **(Security Gap)** | Call `/change-password` with no Authorization header | **Security Risk:** Succeeds without session token as long as caller knows email & current password (no token/rate limit). |
| `TC-113` | `POST /generate-test` | Question count below minimum (`count = 0`) | `{"category": "Maths", "difficulty": "Easy", "count": 0}` | HTTP `400` `"Question count must be at least 1."` |
| `TC-114` | `POST /generate-test` | Question count above maximum (`count = 51`) | `{"category": "Maths", "difficulty": "Easy", "count": 51}` | HTTP `400` `"Question count cannot exceed 50."` |
| `TC-115` | `POST /generate-test` | Boundary counts (`count = 1` and `count = 50`) | Valid AI response with exact boundary counts | Accepted (`count = 1` and `count = 50` pass validation). |
| `TC-116` | `POST /generate-test` | Malformed AI items filtered out | AI returns items with 3 options, `correct_answer: 5`, empty option, or duplicate question | Invalid items skipped; raises HTTP `500` if remaining `valid_questions < req.count`. |
| `TC-117` | `POST /generate-test` | Non-list or unparseable AI JSON | AI returns `{"error": "bad"}` or non-JSON prose | Raises HTTP `500` `"AI returned an invalid question format."` or `"Could not generate test questions..."`. |
| `TC-118` | `POST /analyze-resume` | Short/empty extracted text (<20 chars) | Upload near-empty PDF/DOCX (`"Hi"`) | Returns `{"error": "Could not extract text from resume"}`. |
| `TC-119` | `POST /analyze-resume` | Disallowed extension (`.exe` / `.zip`) | Upload `malware.exe` | Returns `{"error": "Unsupported format"}` and cleans up temp file in `finally`. |
| `TC-120` | `POST /calculate-job-match` | Whitespace-only `resume_text` or `job_description` | `resume_text: "   "` or `job_description: "\n\t"` | HTTP `400` `"Resume text is required."` / `"Job description is required."` |
| `TC-121` | `POST /analyze-audio` | Excessive fillers cause negative score **(Bug)** | Transcript with 20 filler words on short 2s clip | `score = int(min(100, ...))` lacks lower clamp `max(0, ...)` and yields negative score; `"so"`/`"like"` match substrings (`"software"`, `"likely"`). |
| `TC-122` | `POST /analyze-audio` | Temporary file leak check **(Bug)** | Send valid/invalid audio upload to `/analyze-audio` | Temp file created via `NamedTemporaryFile(delete=False)` is **never unlinked**, leaking disk files. |
| `TC-123` | `GET /history` | Unfiltered access when `user_email` omitted **(Security Gap)** | `GET /history` with no `user_email` query param and no auth token | **Security Risk:** Returns all users' interview and resume analysis records. |
| `TC-124` | `GET /resume-history` | Global data exposure **(Security Gap)** | `GET /resume-history` without auth or user filter | **Security Risk:** Exposes all users' resume filenames, ATS scores, and skills unconditionally. |
| `TC-125` | `InterviewSetupScreen` | Empty company/role input validation **(UI Gap)** | Leave Company and Role empty and tap `"Start Interview"` | Navigates to `QuestionScreen` sending empty strings to `/generate` instead of validating required fields (unlike `MockInterviewScreen` which validates `role.isEmpty`). |
