# InterviewIQ — Mobile QR Code Launcher (iPhone & Android)

Opens **InterviewIQ** on both **iPhone (iOS Safari PWA)** and **Android (Chrome PWA)** by scanning a single QR code.

## Setup
1. Install dependencies (downloads `qrcode` and `cloudflared`):
   ```powershell
   cd mobile-qr
   npm install
   ```
2. Build Flutter Web (whenever `lib/` or `web/` changes):
   ```powershell
   cd ..
   flutter build web --no-pub
   ```

## Launch & Generate QR Code
1. Start your FastAPI backend (`uvicorn main:app --host 0.0.0.0 --port 8000`) + Ollama (`ollama serve`).
2. Start the Mobile QR + PWA + API Proxy server:
   ```powershell
   cd mobile-qr
   npm start
   ```
   - Prints a **scannable QR code** in the terminal and creates:
     - `mobile-qr/interviewiq_mobile_qr.png`
     - `mobile-qr/interviewiq_mobile_qr.svg`
     - `mobile-qr/open_qr.html` (also viewable at `http://127.0.0.1:8080/qr`)
   - For Wi-Fi-only offline LAN QR without tunnel: `npm run start:lan`.

## Installing on Phone
- **iPhone:** Scan QR with Camera -> tap link -> Safari **Share -> Add to Home Screen**.
- **Android:** Scan QR with Camera/Lens -> open in Chrome -> **Menu -> Install app / Add to Home screen**.
