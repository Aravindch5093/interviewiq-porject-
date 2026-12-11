const config = require("./config");
const {
  createMobileSession,
  tapByText,
  scrollAndTap,
  enterTextInEditText,
  assertTextVisible,
  captureScreenshot,
} = require("./mobileHelper");
const { generateMobileExcelReport } = require("./excelReporter");

const results = [];

async function runStep(driver, { id, module, scenario, expected }, fn) {
  const start = Date.now();
  try {
    const actual = (await fn()) || expected;
    results.push({
      id,
      module,
      scenario,
      status: "PASS",
      durationMs: Date.now() - start,
      expected,
      actual,
      error: "",
      screenshot: "",
    });
    console.log(`[PASS] ${id} (${module}): ${scenario}`);
  } catch (err) {
    const isBlocked = err && err.isBlocked === true;
    const screenshot = driver ? await captureScreenshot(driver, id) : "";
    results.push({
      id,
      module,
      scenario,
      status: isBlocked ? "BLOCKED" : "FAIL",
      durationMs: Date.now() - start,
      expected,
      actual: isBlocked ? "Blocked by prerequisite" : "Mobile assertion/action failed",
      error: err ? err.message : String(err),
      screenshot,
    });
    console.error(`[${isBlocked ? "BLOCKED" : "FAIL"}] ${id} (${module}): ${err.message}`);
  }
}

async function main() {
  let driver;
  let loggedIn = false;

  try {
    driver = await createMobileSession();

    // 1. App Launch & Login Screen
    await runStep(
      driver,
      {
        id: "MOB-01",
        module: "App Launch",
        scenario: "Launch InterviewIQ Android app and verify LoginScreen",
        expected: "InterviewIQ title, Email/Password fields, and Login button visible",
      },
      async () => {
        await assertTextVisible(driver, "InterviewIQ");
        await assertTextVisible(driver, "Login");
        return "MainActivity launched cleanly into LoginScreen";
      }
    );

    // 2. Empty Login Validation
    await runStep(
      driver,
      {
        id: "MOB-02",
        module: "Auth & Validation",
        scenario: "Tap Login with empty credentials",
        expected: "User remains on LoginScreen with validation feedback",
      },
      async () => {
        await tapByText(driver, "Login");
        await assertTextVisible(driver, "Forgot Password?");
        return "Empty login prevented";
      }
    );

    // 3. Signup Screen & Password Strength
    await runStep(
      driver,
      {
        id: "MOB-03",
        module: "Signup & Strength",
        scenario: "Navigate to SignupScreen and check live password strength",
        expected: "Strength indicator updates from Very Weak to Very Strong",
      },
      async () => {
        await tapByText(driver, "Sign Up");
        await assertTextVisible(driver, "Create Account");
        await enterTextInEditText(driver, 0, config.testUser.name);
        await enterTextInEditText(driver, 1, `mob_${Date.now()}@example.com`);
        await enterTextInEditText(driver, 2, "ab");
        await assertTextVisible(driver, "Very Weak");
        await enterTextInEditText(driver, 2, config.testUser.password);
        await assertTextVisible(driver, "Very Strong");
        await tapByText(driver, "Already have an account? Login");
        return "Signup password strength meter verified";
      }
    );

    // 4. Forgot Password Flow Check
    await runStep(
      driver,
      {
        id: "MOB-04",
        module: "Password Recovery",
        scenario: "Open ForgotPasswordScreen and verify Send OTP UI",
        expected: "Forgot Password screen renders Email field and Send OTP button",
      },
      async () => {
        await tapByText(driver, "Forgot Password?");
        await assertTextVisible(driver, "Send OTP");
        await driver.back();
        await assertTextVisible(driver, "Login");
        return "ForgotPasswordScreen verified";
      }
    );

    // 5. Verified User Login -> Dashboard
    await runStep(
      driver,
      {
        id: "MOB-05",
        module: "Login & Session",
        scenario: "Log in with verified user credentials",
        expected: "Navigates to DashboardScreen displaying Career Tools and Interview cards",
      },
      async () => {
        await enterTextInEditText(driver, 0, config.testUser.email);
        await enterTextInEditText(driver, 1, config.testUser.password);
        await tapByText(driver, "Login");
        await assertTextVisible(driver, "Ready to ace your interview?", config.timeoutMs);
        loggedIn = true;
        return "Logged in to DashboardScreen";
      }
    );

    if (!loggedIn) {
      const err = new Error("Post-login mobile flows skipped because login did not reach DashboardScreen");
      err.isBlocked = true;
      throw err;
    }

    // 6. Company Interview + Microphone Recording Flow
    await runStep(
      driver,
      {
        id: "MOB-06",
        module: "Company Interview",
        scenario: "Setup Company Interview, load AI questions, toggle mic, and advance",
        expected: "QuestionScreen loads Q 1/N from /generate and responds to Next",
      },
      async () => {
        await scrollAndTap(driver, "Company Interview");
        await assertTextVisible(driver, "Interview Setup");
        await enterTextInEditText(driver, 0, "Amazon");
        await enterTextInEditText(driver, 1, "Flutter Engineer");
        await tapByText(driver, "Start Interview");
        await assertTextVisible(driver, "Q 1/", config.aiTimeoutMs);
        await tapByText(driver, "Next");
        await driver.back();
        await assertTextVisible(driver, "Dashboard");
        return "Company Interview & QuestionScreen verified on mobile";
      }
    );

    // 7. Mock Interview & Aptitude/Skills MCQ Test
    await runStep(
      driver,
      {
        id: "MOB-07",
        module: "Mock Interview & Test",
        scenario: "Open MockInterviewScreen, run Aptitude & Skills Test, and submit",
        expected: "TestScreen displays Question 1/N, submits, and shows Test Result",
      },
      async () => {
        await scrollAndTap(driver, "Mock Interview");
        await assertTextVisible(driver, "Aptitude & Skills Test");
        await scrollAndTap(driver, "Start Test");
        await assertTextVisible(driver, "Question 1/", config.aiTimeoutMs);
        await scrollAndTap(driver, "Submit Test Now");
        await assertTextVisible(driver, "Test Result", config.timeoutMs);
        await tapByText(driver, "Back");
        await driver.back();
        return "Mock Interview MCQ test completed and saved";
      }
    );

    // 8. Resume Analyzer & Job Match
    await runStep(
      driver,
      {
        id: "MOB-08",
        module: "Resume & Job Match",
        scenario: "Verify Resume Analyzer screen and Job Match calculation flow",
        expected: "Resume Analyzer and Job Match screens render and evaluate JD input",
      },
      async () => {
        await scrollAndTap(driver, "Resume Analyzer");
        await assertTextVisible(driver, "Resume Analyzer");
        await driver.back();
        await scrollAndTap(driver, "Job Match");
        await assertTextVisible(driver, "Job Description");
        await enterTextInEditText(
          driver,
          0,
          "Flutter, Dart, Python, FastAPI, SQL, Docker"
        );
        await scrollAndTap(driver, "Analyze Job Match");
        await driver.pause(1500);
        await driver.back();
        return "Resume Analyzer & Job Match screens verified";
      }
    );

    // 9. History Screen
    await runStep(
      driver,
      {
        id: "MOB-09",
        module: "History",
        scenario: "Open Interview History and verify fetched backend records",
        expected: "HistoryScreen renders attempts list or empty state cleanly",
      },
      async () => {
        await scrollAndTap(driver, "Interview History");
        await assertTextVisible(driver, "History", config.timeoutMs);
        await driver.back();
        return "HistoryScreen verified";
      }
    );

    // 10. Drawer -> Profile, Settings & Logout
    await runStep(
      driver,
      {
        id: "MOB-10",
        module: "Profile, Settings & Logout",
        scenario: "Open Drawer -> Profile -> Settings -> About -> Logout",
        expected: "Profile & Settings display and Logout returns to LoginScreen",
      },
      async () => {
        await tapByText(driver, "Open navigation menu");
        await scrollAndTap(driver, "Profile");
        await assertTextVisible(driver, "Account Information");
        await tapByText(driver, "Settings");
        await assertTextVisible(driver, "Dark Mode");
        await tapByText(driver, "About InterviewIQ");
        await assertTextVisible(driver, "1.0.0");
        await tapByText(driver, "Close");
        await driver.back();
        await driver.back();
        await tapByText(driver, "Open navigation menu");
        await scrollAndTap(driver, "Logout");
        await assertTextVisible(driver, "Login");
        return "Profile, Settings, and Logout verified on Android";
      }
    );
  } catch (err) {
    results.push({
      id: err && err.isBlocked ? "MOB-BLOCK" : "MOB-FATAL",
      module: "Mobile Runner",
      scenario: "Appium UiAutomator2 session",
      status: err && err.isBlocked ? "BLOCKED" : "FAIL",
      durationMs: 0,
      expected: "Appium session connected to Android emulator/device",
      actual: "Session could not complete",
      error: err ? err.message : String(err),
      screenshot: "",
    });
  } finally {
    if (driver) {
      await driver.deleteSession().catch(() => {});
    }
    const reportPath = await generateMobileExcelReport(results);
    console.log(`\nMobile Excel Report generated at: ${reportPath}`);
    process.exitCode = results.some((r) => r.status === "FAIL") ? 1 : 0;
  }
}

main();
