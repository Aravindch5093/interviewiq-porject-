const fs = require("fs");
const os = require("os");
const path = require("path");
const QRCode = require("qrcode");

function getLanIPv4() {
  const nets = os.networkInterfaces();
  const candidates = [];
  for (const [iface, addrs] of Object.entries(nets)) {
    if (!addrs) continue;
    for (const addr of addrs) {
      if (addr.family === "IPv4" && !addr.internal && !addr.address.startsWith("169.254.")) {
        candidates.push({ iface, address: addr.address });
      }
    }
  }
  const wifi = candidates.find((c) => /wi-?fi|wlan/i.test(c.iface));
  return (wifi || candidates[0] || { address: "127.0.0.1" }).address;
}

async function generateQrAssets(targetUrl, lanUrl) {
  const pngPath = path.join(__dirname, "interviewiq_mobile_qr.png");
  const svgPath = path.join(__dirname, "interviewiq_mobile_qr.svg");
  const htmlPath = path.join(__dirname, "open_qr.html");

  await QRCode.toFile(pngPath, targetUrl, {
    width: 520,
    margin: 2,
    color: { dark: "#0F172A", light: "#FFFFFF" },
  });

  const svgStr = await QRCode.toString(targetUrl, { type: "svg", margin: 2 });
  fs.writeFileSync(svgPath, svgStr, "utf8");

  const ascii = await QRCode.toString(targetUrl, { type: "terminal", small: true });

  const html = `<!DOCTYPE html>
<html lang="en">
<head>
  <meta charset="UTF-8" />
  <meta name="viewport" content="width=device-width, initial-scale=1.0" />
  <title>InterviewIQ — Scan QR on iPhone &amp; Android</title>
  <style>
    body {
      margin: 0; font-family: system-ui, -apple-system, Segoe UI, Roboto, sans-serif;
      background: linear-gradient(135deg, #1A1A2E, #16213E, #0F3460);
      color: #F8FAFC; min-height: 100vh; display: flex; align-items: center; justify-content: center; padding: 24px;
    }
    .card {
      background: rgba(255,255,255,0.08); border: 1px solid rgba(255,255,255,0.2);
      border-radius: 22px; padding: 32px; max-width: 520px; width: 100%; text-align: center;
      box-shadow: 0 20px 50px rgba(0,0,0,0.4);
    }
    h1 { margin: 0 0 8px; font-size: 26px; }
    p.sub { color: #CBD5E1; margin: 0 0 22px; font-size: 14px; }
    .qr-wrap { background: #FFFFFF; padding: 16px; border-radius: 16px; display: inline-block; margin-bottom: 18px; }
    .qr-wrap img { display: block; width: 280px; height: 280px; }
    .url-box {
      background: rgba(0,0,0,0.3); border-radius: 10px; padding: 10px 14px;
      word-break: break-all; font-family: monospace; font-size: 13px; color: #38BDF8; margin-bottom: 18px;
    }
    .steps { text-align: left; background: rgba(255,255,255,0.05); border-radius: 12px; padding: 14px 18px; font-size: 13px; line-height: 1.6; color: #E2E8F0; }
    .steps strong { color: #38BDF8; }
  </style>
</head>
<body>
  <div class="card">
    <h1>InterviewIQ Mobile</h1>
    <p class="sub">Scan this QR code with your <strong>iPhone</strong> or <strong>Android</strong> camera</p>
    <div class="qr-wrap">
      <img src="interviewiq_mobile_qr.png" alt="InterviewIQ Mobile QR Code" />
    </div>
    <div class="url-box">${targetUrl}</div>
    ${lanUrl && lanUrl !== targetUrl ? `<div class="url-box" style="color:#94A3B8;font-size:12px;">Same Wi-Fi Fallback: ${lanUrl}</div>` : ""}
    <div class="steps">
      <div><strong>iPhone (Safari):</strong> Scan QR &rarr; open link &rarr; tap <em>Share &rarr; Add to Home Screen</em> to install as an app.</div>
      <div><strong>Android (Chrome):</strong> Scan QR &rarr; open link &rarr; tap <em>Menu (&vellip;) &rarr; Install app / Add to Home screen</em>.</div>
    </div>
  </div>
</body>
</html>`;
  fs.writeFileSync(htmlPath, html, "utf8");

  return { pngPath, svgPath, htmlPath, ascii };
}

const DEFAULT_PUBLIC_URL = "https://aravindch5093.github.io/interviewiq-porject-/";

if (require.main === module) {
  const argUrl = process.argv.find((a) => a.startsWith("--url="));
  const port = Number(process.env.WEB_PORT || 8080);
  const lanUrl = `http://${getLanIPv4()}:${port}`;
  const targetUrl = argUrl ? argUrl.slice("--url=".length) : DEFAULT_PUBLIC_URL;
  generateQrAssets(targetUrl, lanUrl).then((res) => {
    console.log("QR Code URL:", targetUrl);
    console.log("PNG :", res.pngPath);
    console.log("SVG :", res.svgPath);
    console.log("HTML:", res.htmlPath);
    console.log("\n" + res.ascii);
  });
}

module.exports = { getLanIPv4, generateQrAssets };
