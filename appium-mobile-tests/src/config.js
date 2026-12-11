const path = require("path");

module.exports = {
  appiumHost: process.env.APPIUM_HOST || "127.0.0.1",
  appiumPort: Number(process.env.APPIUM_PORT || 4723),
  appiumPath: process.env.APPIUM_PATH || "/",
  timeoutMs: Number(process.env.TIMEOUT_MS || 20000),
  aiTimeoutMs: Number(process.env.AI_TIMEOUT_MS || 90000),

  capabilities: {
    platformName: "Android",
    "appium:automationName": "UiAutomator2",
    "appium:deviceName": process.env.ANDROID_DEVICE_NAME || "emulator-5554",
    "appium:appPackage": "com.example.interviewiq",
    "appium:appActivity": "com.example.interviewiq.MainActivity",
    "appium:noReset": false,
    "appium:autoGrantPermissions": true,
    "appium:newCommandTimeout": 180,
    ...(process.env.APK_PATH
      ? { "appium:app": path.resolve(process.env.APK_PATH) }
      : {}),
  },

  testUser: {
    name: process.env.TEST_USER_NAME || "QA Mobile User",
    email: process.env.TEST_USER_EMAIL || "qa.interviewiq@example.com",
    password: process.env.TEST_USER_PASSWORD || "StrongPass1!",
  },

  reportsDir: path.resolve(__dirname, "..", "reports"),
  screenshotsDir: path.resolve(__dirname, "..", "reports", "screenshots"),
};
