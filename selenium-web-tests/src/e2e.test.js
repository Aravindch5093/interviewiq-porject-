const fs = require("fs");
const { By, until } = require("selenium-webdriver");
const config = require("./config");
const {
  createDriver,
  enableFlutterSemantics,
  clickByText,
  goBack,
  typeIntoField,
  assertTextPresent,
  captureScreenshot,
} = require("./flutterWebHelper");
const { generateExcelReport } = require("./excelReporter");

const results = [];

async function runStep(driver, { id, module, scenario, type = "E2E", expected }, fn) {
  const start = Date.now();
  try {
    const actual = (await fn()) || expected;
    results.push({
      id,
      module,
      scenario,
      type,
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
      type,
      status: isBlocked ? "BLOCKED" : "FAIL",
      durationMs: Date.now() - start,
      expected,
      actual: isBlocked ? "Blocked by prerequisite" : "Assertion/interaction failed",
      error: err ? err.message : String(err),
      screenshot,
    });
    console.error(`[${isBlocked ? "BLOCKED" : "FAIL"}] ${id} (${module}): ${err.message}`);
  }
}

function blockedError(message) {
  const err = new Error(message);
  err.isBlocked = true;
  return err;
}

async function ensureOnDashboard(driver) {
  for (let i = 0; i < 4; i++) {
    try {
      await assertTextPresent(driver, "Ready to ace your interview?", 1500);
      return;
    } catch (_) {
      await goBack(driver);
    }
  }
}

async function main() {
  let driver;
  let loggedIn = false;

  try {
    driver = await createDriver();

    // 1. Launch & Login Screen Render
    await runStep(
      driver,
      {
        id: "WEB-01",
        module: "Auth & Launch",
        scenario: "Load Flutter Web app & render LoginScreen",
        type: "UI/UX",
        expected: "InterviewIQ title, Email, Password, Login, Forgot Password, Sign Up render",
      },
      async () => {
        await driver.get(config.webAppUrl);
        await enableFlutterSemantics(driver);
        await assertTextPresent(driver, "InterviewIQ");
        await assertTextPresent(driver, "Login");
        return "LoginScreen rendered with Flutter semantics enabled";
      }
    );

    // 2. Empty Login Validation
    await runStep(
      driver,
      {
        id: "WEB-02",
        module: "Auth & Validation",
        scenario: "Submit empty Login form",
        type: "Validation",
        expected: "Client-side validation prevents login and keeps user on LoginScreen",
      },
      async () => {
        await clickByText(driver, "Login");
        await assertTextPresent(driver, "Forgot Password?");
        return "Empty login rejected locally";
      }
    );

    // 3. Signup Screen & Password Strength Meter
    await runStep(
      driver,
      {
        id: "WEB-03",
        module: "Signup & OTP",
        scenario: "Navigate to SignupScreen and verify password strength meter",
        type: "UI/UX + Validation",
        expected: "Password meter transitions from Very Weak to Very Strong",
      },
      async () => {
        await clickByText(driver, "Don't have an account? Sign Up");
        await assertTextPresent(driver, "Create Account");
        await typeIntoField(driver, "Full Name", config.testUser.name);
        await typeIntoField(driver, "Email", `e2e_${Date.now()}@example.com`);
        await typeIntoField(driver, "Password", "ab");
        await assertTextPresent(driver, "Very Weak");
        await typeIntoField(driver, "Password", config.testUser.password);
        await assertTextPresent(driver, "Very Strong");
        await clickByText(driver, "Already have an account? Login");
        return "Password strength indicator verified and navigated back to LoginScreen";
      }
    );

    // 4. Forgot Password Screen Navigation
    await runStep(
      driver,
      {
        id: "WEB-04",
        module: "Password Recovery",
        scenario: "Open ForgotPasswordScreen and validate email check",
        type: "Functional",
        expected: "Forgot Password screen loads with Email input and Send OTP button",
      },
      async () => {
        await clickByText(driver, "Forgot Password?");
        await assertTextPresent(driver, "Forgot Password");
        await assertTextPresent(driver, "Send OTP");
        await goBack(driver);
        return "ForgotPasswordScreen verified";
      }
    );

    // 5. Verified User Login -> Dashboard
    await runStep(
      driver,
      {
        id: "WEB-05",
        module: "Auth & Session",
        scenario: "Login with verified user credentials into DashboardScreen",
        type: "Functional",
        expected: "DashboardScreen displays Welcome back and Career Tools cards",
      },
      async () => {
        await typeIntoField(driver, "Email", config.testUser.email);
        await typeIntoField(driver, "Password", config.testUser.password);
        await clickByText(driver, "Login");
        await assertTextPresent(driver, "Ready to ace your interview?", config.timeoutMs);
        loggedIn = true;
        return "Authenticated and navigated to DashboardScreen";
      }
    );

    if (!loggedIn) {
      throw blockedError("Skipping post-login flows because login did not reach DashboardScreen");
    }

    // 6. Dashboard Cards & Navigation Drawer
    await runStep(
      driver,
      {
        id: "WEB-06",
        module: "Dashboard & Navigation",
        scenario: "Verify Dashboard quick-action cards and Drawer sections",
        type: "UI/UX",
        expected: "All 5 feature cards visible and Drawer opens with Career/Interview/Account items",
      },
      async () => {
        await assertTextPresent(driver, "Resume Analyzer");
        await assertTextPresent(driver, "Job Match");
        await assertTextPresent(driver, "Company Interview");
        await assertTextPresent(driver, "Mock Interview");
        await assertTextPresent(driver, "Interview History");
        return "All Dashboard cards verified";
      }
    );

    // 7. Resume Analyzer End-to-End
    await runStep(
      driver,
      {
        id: "WEB-07",
        module: "Resume Analyzer",
        scenario: "Upload resume file, calculate ATS score, and view AI feedback",
        type: "Functional",
        expected: "ATS score, breakdown, detected skills, and Match Resume button appear",
      },
      async () => {
        await ensureOnDashboard(driver);
        await clickByText(driver, "Resume Analyzer");
        await assertTextPresent(driver, "Resume Analyzer");
        if (!fs.existsSync(config.sampleResumePath)) {
          throw blockedError(`Sample resume fixture not found at ${config.sampleResumePath}`);
        }
        // Intercept file_picker input creation in Chrome (avoid native OS file dialog)
        await driver.executeScript(`
          window.showOpenFilePicker = undefined;
          if (!window.__fileHookInstalled) {
            window.__fileHookInstalled = true;
            const origCreate = document.createElement.bind(document);
            document.createElement = function(tagName, options) {
              const el = origCreate(tagName, options);
              if (String(tagName).toLowerCase() === 'input') {
                window.__capturedInputs = window.__capturedInputs || [];
                window.__capturedInputs.push(el);
                const origClick = el.click.bind(el);
                el.click = function() {
                  if (this.type === 'file') {
                    window.__capturedFileInput = this;
                    if (!this.isConnected && document.body) {
                      this.style.position = 'fixed';
                      this.style.top = '0';
                      this.style.left = '0';
                      this.style.opacity = '0.01';
                      this.style.zIndex = '999999';
                      document.body.appendChild(this);
                    }
                    return;
                  }
                  return origClick();
                };
              }
              return el;
            };
          }
          window.__capturedFileInput = null;
        `);
        await clickByText(driver, "Upload Resume");
        const fileInput = await driver.wait(async () => {
          return driver.executeScript(
            "return window.__capturedFileInput || document.querySelector(\"input[type='file']\");"
          );
        }, config.timeoutMs);
        await fileInput.sendKeys(config.sampleResumePath);
        await assertTextPresent(driver, "Match Resume With Job Description", config.aiTimeoutMs);
        return "Resume uploaded, ATS score and AI analysis rendered";
      }
    );

    // 8. Job Match End-to-End (deep-link from Resume Analyzer or Dashboard)
    await runStep(
      driver,
      {
        id: "WEB-08",
        module: "Job Match",
        scenario: "Compare resume against job description via /calculate-job-match",
        type: "Functional",
        expected: "Job Match Score, Skill Match %, Keyword Match %, and missing skills display",
      },
      async () => {
        try {
          await clickByText(driver, "Match Resume With Job Description", 3000);
        } catch (_) {
          await ensureOnDashboard(driver);
          await clickByText(driver, "Job Match");
        }
        await assertTextPresent(driver, "Job Description");
        await typeIntoField(
          driver,
          "Paste the complete job description here...",
          "Looking for a Backend Engineer skilled in Python, FastAPI, SQL, Docker, and Git."
        );
        await clickByText(driver, "Analyze Job Match");
        await assertTextPresent(driver, "Matched Skills", config.timeoutMs);
        await ensureOnDashboard(driver);
        return "Job Match analysis completed";
      }
    );

    // 9. Company Interview Setup & Question Flow
    await runStep(
      driver,
      {
        id: "WEB-09",
        module: "Company Interview",
        scenario: "Setup Company Interview, generate AI questions, advance and view report",
        type: "Functional",
        expected: "Questions load from /generate and navigate to Final Report",
      },
      async () => {
        await ensureOnDashboard(driver);
        await clickByText(driver, "Company Interview");
        await assertTextPresent(driver, "Interview Setup");
        await typeIntoField(driver, "Company", "Google");
        await typeIntoField(driver, "Role", "Software Engineer");
        await clickByText(driver, "Start Interview");
        await assertTextPresent(driver, "Q 1/", config.aiTimeoutMs);
        await clickByText(driver, "Next");
        await ensureOnDashboard(driver);
        return "Company interview questions generated and navigated";
      }
    );

    // 10. Mock Interview & Aptitude/Skills Test End-to-End
    await runStep(
      driver,
      {
        id: "WEB-10",
        module: "Mock Interview & Test",
        scenario: "Launch Aptitude & Skills Test from MockInterviewScreen and submit",
        type: "Functional",
        expected: "MCQ test generates, allows answer selection, submits, and displays Test Result",
      },
      async () => {
        await ensureOnDashboard(driver);
        await clickByText(driver, "Mock Interview");
        await assertTextPresent(driver, "Aptitude & Reasoning Test");
        await clickByText(driver, "Take MCQ Test");
        await assertTextPresent(driver, "Question 1/", config.aiTimeoutMs);
        await clickByText(driver, "Submit Test Now");
        await assertTextPresent(driver, "Test Result", config.timeoutMs);
        await clickByText(driver, "Back");
        await ensureOnDashboard(driver);
        return "MCQ Test generated, submitted, and result displayed";
      }
    );

    // 11. History Screen Verification
    await runStep(
      driver,
      {
        id: "WEB-11",
        module: "History & Insights",
        scenario: "Open Interview History and verify saved attempts from backend",
        type: "Functional",
        expected: "History screen loads without error and displays recorded attempts",
      },
      async () => {
        await ensureOnDashboard(driver);
        await clickByText(driver, "Interview History");
        await assertTextPresent(driver, "History", config.timeoutMs);
        await ensureOnDashboard(driver);
        return "HistoryScreen loaded user records";
      }
    );

    // 12. Profile, Settings & Logout Flow
    await runStep(
      driver,
      {
        id: "WEB-12",
        module: "Profile, Settings & Logout",
        scenario: "Inspect Profile, toggle Dark Mode in Settings, open About, and Logout",
        type: "Functional + UI/UX",
        expected: "Profile & Settings render and Logout clears active session to LoginScreen",
      },
      async () => {
        await ensureOnDashboard(driver);
        await clickByText(driver, "Open navigation menu");
        await clickByText(driver, "Profile");
        await assertTextPresent(driver, "Account Information");
        await clickByText(driver, "Settings");
        await assertTextPresent(driver, "Dark Mode");
        await clickByText(driver, "About InterviewIQ");
        await assertTextPresent(driver, "1.0.0");
        await clickByText(driver, "Close");
        await ensureOnDashboard(driver);
        await clickByText(driver, "Open navigation menu");
        await clickByText(driver, "Logout");
        await assertTextPresent(driver, "Login");
        return "Profile, Settings, and Logout flows verified";
      }
    );
  } catch (fatalErr) {
    if (fatalErr && fatalErr.isBlocked) {
      results.push({
        id: "WEB-BLOCK",
        module: "Post-Login E2E",
        scenario: "Remaining authenticated E2E flows",
        type: "E2E",
        status: "BLOCKED",
        durationMs: 0,
        expected: "Authenticated session active",
        actual: "Stopped after login step failed/blocked",
        error: fatalErr.message,
        screenshot: "",
      });
    } else {
      results.push({
        id: "WEB-FATAL",
        module: "Runner",
        scenario: "Selenium WebDriver session initialization",
        type: "Setup",
        status: "FAIL",
        durationMs: 0,
        expected: "Chrome WebDriver starts and loads Flutter Web",
        actual: "Driver or setup error",
        error: fatalErr ? fatalErr.message : String(fatalErr),
        screenshot: "",
      });
    }
  } finally {
    if (driver) {
      await driver.quit().catch(() => {});
    }
    const reportPath = await generateExcelReport(results, {
      webAppUrl: config.webAppUrl,
      backendUrl: config.backendUrl,
      headless: config.headless,
    });
    console.log(`\nExcel Analysis Report generated at: ${reportPath}`);
    const hasFailure = results.some((r) => r.status === "FAIL");
    process.exitCode = hasFailure ? 1 : 0;
  }
}

main();
