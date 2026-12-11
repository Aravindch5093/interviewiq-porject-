const path = require("path");

module.exports = {
  webAppUrl: process.env.WEB_APP_URL || "http://localhost:8080",
  backendUrl: process.env.BACKEND_URL || "http://127.0.0.1:8000",
  headless: process.argv.includes("--headless") || process.env.HEADLESS === "true",
  timeoutMs: Number(process.env.TIMEOUT_MS || 20000),
  aiTimeoutMs: Number(process.env.AI_TIMEOUT_MS || 90000),

  // Credentials for an already-verified test user (used for full logged-in E2E)
  testUser: {
    name: process.env.TEST_USER_NAME || "QA Automation User",
    email: process.env.TEST_USER_EMAIL || "qa.interviewiq@example.com",
    password: process.env.TEST_USER_PASSWORD || "StrongPass1!",
    newPassword: process.env.TEST_USER_NEW_PASSWORD || "StrongPass2!",
  },

  // Optional paths for file-upload tests
  sampleResumePath:
    process.env.SAMPLE_RESUME_PATH ||
    path.resolve(__dirname, "..", "fixtures", "sample_resume.pdf"),

  reportsDir: path.resolve(__dirname, "..", "reports"),
  screenshotsDir: path.resolve(__dirname, "..", "reports", "screenshots"),
};
