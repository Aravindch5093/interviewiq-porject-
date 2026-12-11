# InterviewIQ — Appium Mobile E2E Tests (Node.js)

Separate Node.js project using **Appium (`UiAutomator2`)** + **WebdriverIO** + **ExcelJS** to test the **InterviewIQ** Flutter Android application end-to-end.

## Target Android App Configuration
- `appPackage`: `com.example.interviewiq` (from `android/app/build.gradle.kts`)
- `appActivity`: `com.example.interviewiq.MainActivity`
- `autoGrantPermissions`: `true` (auto-grants `RECORD_AUDIO` during interview testing)

## Prerequisites
1. **Backend Running** on host machine (`uvicorn main:app --host 0.0.0.0 --port 8000`) — the Android emulator connects via `http://10.0.2.2:8000` (`lib/config/api_config.dart`).
2. **Android Emulator / Device Connected** (`adb devices`) with InterviewIQ installed, or build debug APK:
   ```powershell
   cd ..
   flutter build apk --debug
   ```
3. **Appium UiAutomator2 Driver Installed**:
   ```powershell
   cd appium-mobile-tests
   npm install
   npx appium driver install uiautomator2
   ```

## Run Tests
1. Start Appium server in Terminal 1:
   ```powershell
   cd appium-mobile-tests
   npm run appium:server
   ```
2. Run E2E suite in Terminal 2:
   ```powershell
   cd appium-mobile-tests
   $env:APK_PATH="..\build\app\outputs\flutter-apk\app-debug.apk"
   $env:TEST_USER_EMAIL="your-verified-user@example.com"
   $env:TEST_USER_PASSWORD="YourStrongPassword1!"
   npm test
   ```

## Excel Output
Generates `appium-mobile-tests/reports/InterviewIQ_Mobile_E2E_Analysis_Report_<timestamp>.xlsx` containing:
- **Executive Summary**
- **Mobile Test Results**
- **Mobile Release Gaps**
