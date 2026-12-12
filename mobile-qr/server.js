const fs = require("fs");
const http = require("http");
const path = require("path");

const WEB_ROOT = path.resolve(__dirname, "..", "build", "web");
const QR_HTML = path.resolve(__dirname, "open_qr.html");
const PORT = Number(process.env.WEB_PORT || 8080);
const BACKEND_HOST = process.env.BACKEND_HOST || "127.0.0.1";
const BACKEND_PORT = Number(process.env.BACKEND_PORT || 8000);

const MIME_TYPES = {
  ".html": "text/html; charset=utf-8",
  ".js": "application/javascript; charset=utf-8",
  ".mjs": "application/javascript; charset=utf-8",
  ".css": "text/css; charset=utf-8",
  ".json": "application/json; charset=utf-8",
  ".png": "image/png",
  ".jpg": "image/jpeg",
  ".jpeg": "image/jpeg",
  ".svg": "image/svg+xml",
  ".wasm": "application/wasm",
  ".ttf": "font/ttf",
  ".otf": "font/otf",
  ".ico": "image/x-icon",
};

function proxyApiRequest(req, res, apiPath) {
  const headers = { ...req.headers, host: `${BACKEND_HOST}:${BACKEND_PORT}` };
  const proxyReq = http.request(
    {
      hostname: BACKEND_HOST,
      port: BACKEND_PORT,
      path: apiPath || "/",
      method: req.method,
      headers,
    },
    (proxyRes) => {
      res.writeHead(proxyRes.statusCode || 502, proxyRes.headers);
      proxyRes.pipe(res);
    }
  );

  proxyReq.on("error", (err) => {
    if (!res.headersSent) {
      res.writeHead(503, { "Content-Type": "application/json; charset=utf-8" });
    }
    res.end(
      JSON.stringify({
        detail: `InterviewIQ backend is not reachable at http://${BACKEND_HOST}:${BACKEND_PORT} (${err.message}). Start uvicorn main:app --port ${BACKEND_PORT}.`,
      })
    );
  });

  req.pipe(proxyReq);
}

function startServer() {
  return new Promise((resolve, reject) => {
    const server = http.createServer((req, res) => {
      const rawUrl = req.url || "/";
      const pathname = decodeURIComponent(rawUrl.split("?")[0]);

      if (pathname === "/qr" || pathname === "/qr/") {
        if (fs.existsSync(QR_HTML)) {
          res.writeHead(200, { "Content-Type": "text/html; charset=utf-8" });
          fs.createReadStream(QR_HTML).pipe(res);
          return;
        }
      }

      if (pathname === "/interviewiq_mobile_qr.png" || pathname === "/interviewiq_mobile_qr.svg") {
        const asset = path.join(__dirname, path.basename(pathname));
        if (fs.existsSync(asset)) {
          const ext = path.extname(asset).toLowerCase();
          res.writeHead(200, { "Content-Type": MIME_TYPES[ext] || "application/octet-stream" });
          fs.createReadStream(asset).pipe(res);
          return;
        }
      }

      if (pathname.startsWith("/api/")) {
        const targetPath = rawUrl.slice(4); // strips "/api", preserves "/endpoint?query"
        proxyApiRequest(req, res, targetPath);
        return;
      }

      if (!fs.existsSync(WEB_ROOT)) {
        res.writeHead(500, { "Content-Type": "text/plain" });
        res.end("Flutter web build not found. Run 'flutter build web' first.");
        return;
      }

      const rel = pathname === "/" ? "index.html" : pathname.replace(/^\/+/, "");
      let filePath = path.join(WEB_ROOT, rel);
      if (!filePath.startsWith(WEB_ROOT) || !fs.existsSync(filePath) || fs.statSync(filePath).isDirectory()) {
        filePath = path.join(WEB_ROOT, "index.html");
      }

      const ext = path.extname(filePath).toLowerCase();
      res.writeHead(200, { "Content-Type": MIME_TYPES[ext] || "application/octet-stream" });
      fs.createReadStream(filePath).pipe(res);
    });

    server.on("error", reject);
    server.listen(PORT, "0.0.0.0", () => {
      resolve(server);
    });
  });
}

if (require.main === module) {
  startServer()
    .then(() => {
      console.log(`InterviewIQ Mobile PWA & API Proxy listening on http://0.0.0.0:${PORT}`);
    })
    .catch((err) => {
      console.error("Failed to start server:", err);
      process.exit(1);
    });
}

module.exports = { startServer, PORT };
