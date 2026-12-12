const { spawn } = require("child_process");
const path = require("path");
const { bin: cloudflaredBin } = require("cloudflared");
const { startServer, PORT } = require("./server");
const { getLanIPv4, generateQrAssets } = require("./generate_qr");

async function main() {
  const useTunnel = !process.argv.includes("--lan");
  const lanUrl = `http://${getLanIPv4()}:${PORT}`;

  await startServer();
  console.log(`[Server] InterviewIQ Web + /api proxy running at http://127.0.0.1:${PORT}`);
  console.log(`[Server] Wi-Fi LAN URL: ${lanUrl}`);

  if (!useTunnel) {
    const res = await generateQrAssets(lanUrl, lanUrl);
    console.log(`\nQR Code ready for LAN: ${lanUrl}`);
    console.log(`QR PNG : ${res.pngPath}`);
    console.log(`QR Page: http://127.0.0.1:${PORT}/qr`);
    console.log("\n" + res.ascii);
    return;
  }

  console.log("[Tunnel] Starting Cloudflare Quick Tunnel (HTTPS over HTTP/2 for iPhone & Android)...");
  const tunnelProc = spawn(
    cloudflaredBin,
    ["tunnel", "--protocol", "http2", "--url", `http://127.0.0.1:${PORT}`],
    {
      stdio: ["ignore", "pipe", "pipe"],
    }
  );

  let qrCreated = false;
  const handleOutput = async (chunk) => {
    const text = chunk.toString();
    const match = text.match(/https:\/\/[a-zA-Z0-9-]+\.trycloudflare\.com/);
    if (match && !qrCreated) {
      qrCreated = true;
      const publicUrl = match[0];
      const res = await generateQrAssets(publicUrl, lanUrl);
      console.log("\n============================================================");
      console.log(`MOBILE_QR_URL=${publicUrl}`);
      console.log(`LAN_FALLBACK_URL=${lanUrl}`);
      console.log(`QR_PNG=${res.pngPath}`);
      console.log(`QR_PAGE=http://127.0.0.1:${PORT}/qr`);
      console.log("============================================================\n");
      console.log(res.ascii);
    }
  };

  tunnelProc.stdout.on("data", handleOutput);
  tunnelProc.stderr.on("data", handleOutput);

  tunnelProc.on("exit", async (code) => {
    if (!qrCreated) {
      console.warn(`[Tunnel] cloudflared exited (code ${code}) before providing URL. Falling back to LAN QR.`);
      const res = await generateQrAssets(lanUrl, lanUrl);
      console.log(`MOBILE_QR_URL=${lanUrl}`);
      console.log(`QR_PNG=${res.pngPath}`);
      console.log("\n" + res.ascii);
    }
  });
}

main().catch((err) => {
  console.error("Launch failed:", err);
  process.exit(1);
});
