const fs = require("fs");
const path = require("path");
const { Builder, By, Key, until } = require("selenium-webdriver");
const chrome = require("selenium-webdriver/chrome");
const config = require("./config");

function ensureDirs() {
  fs.mkdirSync(config.reportsDir, { recursive: true });
  fs.mkdirSync(config.screenshotsDir, { recursive: true });
}

async function createDriver() {
  ensureDirs();
  const options = new chrome.Options();
  options.addArguments(
    "--window-size=1440,900",
    "--use-fake-ui-for-media-stream",
    "--use-fake-device-for-media-stream",
    "--disable-notifications",
    "--no-sandbox",
    "--disable-dev-shm-usage"
  );
  if (config.headless) {
    options.addArguments("--headless=new");
  }

  return new Builder()
    .forBrowser("chrome")
    .setChromeOptions(options)
    .build();
}

/**
 * Flutter Web renders into CanvasKit/HTML and exposes accessible DOM nodes
 * under <flt-semantics-host> once semantics is enabled. Clicking or focusing
 * <flt-semantics-placeholder> activates the semantics tree for Selenium.
 */
async function enableFlutterSemantics(driver, timeoutMs = config.timeoutMs) {
  await driver.wait(
    async () => {
      const ready = await driver.executeScript(
        "return document.readyState === 'complete';"
      );
      return ready;
    },
    timeoutMs,
    "Page did not finish loading"
  );

  const deadline = Date.now() + timeoutMs;
  while (Date.now() < deadline) {
    const activated = await driver.executeScript(`
      const host = document.querySelector('flt-semantics-host');
      if (host && host.children.length > 0) return true;
      const placeholder = document.querySelector('flt-semantics-placeholder');
      if (placeholder) {
        placeholder.click();
        return true;
      }
      return false;
    `);
    if (activated) {
      await driver.sleep(600);
      return;
    }
    await driver.sleep(300);
  }
  throw new Error("Flutter Web semantics tree did not initialize within timeout");
}

function xpathLiteral(text) {
  if (!text.includes("'")) return `'${text}'`;
  const parts = text.split("'").map((p) => `'${p}'`);
  return `concat(${parts.join(", \"'\", ")})`;
}

async function findByAriaOrText(driver, labelText, timeoutMs = config.timeoutMs) {
  const lit = xpathLiteral(labelText);
  const locator = By.xpath(
    `//*[contains(@aria-label, ${lit}) or contains(normalize-space(text()), ${lit})]`
  );
  return driver.wait(until.elementLocated(locator), timeoutMs);
}

async function clickByText(driver, labelText, timeoutMs = config.timeoutMs) {
  const el = await findByAriaOrText(driver, labelText, timeoutMs);
  await driver.executeScript("arguments[0].scrollIntoView({block: 'center'});", el);
  await driver.wait(until.elementIsVisible(el), timeoutMs).catch(() => {});
  try {
    await el.click();
  } catch (_) {
    await driver.executeScript("arguments[0].click();", el);
  }
  await driver.sleep(300);
  return el;
}

async function goBack(driver, timeoutMs = config.timeoutMs) {
  try {
    const backBtn = await driver.wait(
      until.elementLocated(By.xpath("//*[@aria-label='Back' or @aria-label='Navigate up']")),
      2500
    );
    await backBtn.click();
  } catch (_) {
    await driver.navigate().back();
  }
  await driver.sleep(400);
  await enableFlutterSemantics(driver, timeoutMs);
}

async function typeIntoField(driver, fieldLabel, value, timeoutMs = config.timeoutMs) {
  const lit = xpathLiteral(fieldLabel);
  const locator = By.xpath(
    `//input[contains(@aria-label, ${lit}) or contains(@placeholder, ${lit})] | //textarea[contains(@aria-label, ${lit}) or contains(@placeholder, ${lit})] | //flt-semantics[contains(@aria-label, ${lit})]//input | //flt-semantics[contains(@aria-label, ${lit})]//textarea`
  );
  const el = await driver.wait(until.elementLocated(locator), timeoutMs);
  await driver.executeScript("arguments[0].scrollIntoView({block: 'center'});", el);
  await el.click();
  await el.sendKeys(Key.chord(Key.CONTROL, "a"), Key.BACK_SPACE);
  if (value) {
    await el.sendKeys(value);
  }
  await driver.sleep(200);
  return el;
}

async function assertTextPresent(driver, text, timeoutMs = config.timeoutMs) {
  const el = await findByAriaOrText(driver, text, timeoutMs);
  if (!el) {
    throw new Error(`Expected text/label "${text}" was not found`);
  }
  return el;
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
  createDriver,
  enableFlutterSemantics,
  findByAriaOrText,
  clickByText,
  goBack,
  typeIntoField,
  assertTextPresent,
  captureScreenshot,
};
