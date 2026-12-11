const fs = require("fs");
const path = require("path");
const { remote } = require("webdriverio");
const config = require("./config");

function ensureDirs() {
  fs.mkdirSync(config.reportsDir, { recursive: true });
  fs.mkdirSync(config.screenshotsDir, { recursive: true });
}

async function createMobileSession() {
  ensureDirs();
  return remote({
    hostname: config.appiumHost,
    port: config.appiumPort,
    path: config.appiumPath,
    logLevel: "warn",
    capabilities: config.capabilities,
  });
}

function escapeUiSelector(value) {
  return value.replace(/\\/g, "\\\\").replace(/"/g, '\\"');
}

async function findElementByTextOrDesc(driver, label, timeoutMs = config.timeoutMs) {
  const escaped = escapeUiSelector(label);
  const selectors = [
    `~${label}`,
    `android=new UiSelector().textContains("${escaped}")`,
    `android=new UiSelector().descriptionContains("${escaped}")`,
  ];

  const deadline = Date.now() + timeoutMs;
  while (Date.now() < deadline) {
    for (const sel of selectors) {
      try {
        const el = await driver.$(sel);
        if (await el.isExisting()) {
          return el;
        }
      } catch (_) {
        // try next selector strategy
      }
    }
    await driver.pause(400);
  }
  throw new Error(`Mobile element matching "${label}" not found within ${timeoutMs}ms`);
}

async function tapByText(driver, label, timeoutMs = config.timeoutMs) {
  const el = await findElementByTextOrDesc(driver, label, timeoutMs);
  await el.click();
  await driver.pause(400);
  return el;
}

async function scrollAndTap(driver, label, timeoutMs = config.timeoutMs) {
  const escaped = escapeUiSelector(label);
  try {
    const scrollable = await driver.$(
      `android=new UiScrollable(new UiSelector().scrollable(true)).scrollIntoView(new UiSelector().textContains("${escaped}"))`
    );
    if (await scrollable.isExisting()) {
      await scrollable.click();
      await driver.pause(400);
      return scrollable;
    }
  } catch (_) {
    // Fallback to direct lookup if container is not scrollable
  }
  return tapByText(driver, label, timeoutMs);
}

async function enterTextInEditText(driver, hintOrIndex, value, timeoutMs = config.timeoutMs) {
  let target;
  if (typeof hintOrIndex === "number") {
    const deadline = Date.now() + timeoutMs;
    while (Date.now() < deadline) {
      const fields = await driver.$$("android.widget.EditText");
      if (fields.length > hintOrIndex) {
        target = fields[hintOrIndex];
        break;
      }
      await driver.pause(300);
    }
    if (!target) {
      throw new Error(`EditText at index ${hintOrIndex} not found`);
    }
  } else {
    target = await findElementByTextOrDesc(driver, hintOrIndex, timeoutMs);
  }

  await target.click();
  await target.clearValue().catch(() => {});
  await target.setValue(value);
  await driver.hideKeyboard().catch(() => {});
  await driver.pause(250);
  return target;
}

async function assertTextVisible(driver, label, timeoutMs = config.timeoutMs) {
  return findElementByTextOrDesc(driver, label, timeoutMs);
}

async function captureScreenshot(driver, testId) {
  try {
    const safeName = testId.replace(/[^a-zA-Z0-9_-]/g, "_");
    const filePath = path.join(config.screenshotsDir, `${safeName}_${Date.now()}.png`);
    const base64 = await driver.takeScreenshot();
    fs.writeFileSync(filePath, base64, "base64");
    return filePath;
  } catch (_) {
    return "";
  }
}

module.exports = {
  createMobileSession,
  findElementByTextOrDesc,
  tapByText,
  scrollAndTap,
  enterTextInEditText,
  assertTextVisible,
  captureScreenshot,
};
