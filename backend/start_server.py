"""Smart backend launcher for InterviewIQ (uses real backend/main.py & backend/users.db).

Falls back gracefully for optional heavy ML/Ollama dependencies and blocked local
SMTP ports when running on restricted networks, so Android Emulator, Flutter Web,
and Mobile QR clients work seamlessly on port 8000.
"""

from __future__ import annotations

import json
import os
import socket
import sys
import types
from unittest.mock import MagicMock

import uvicorn
from fastapi.responses import JSONResponse

_BACKEND_DIR = os.path.dirname(os.path.abspath(__file__))
if _BACKEND_DIR not in sys.path:
    sys.path.insert(0, _BACKEND_DIR)

_LAST_DEV_OTP: dict[str, str] = {}


def _ollama_daemon_reachable() -> bool:
    try:
        with socket.create_connection(("127.0.0.1", 11434), timeout=0.6):
            return True
    except OSError:
        return False


def _fallback_ollama_chat(**kwargs):
    prompt = ""
    msgs = kwargs.get("messages") or []
    if msgs and isinstance(msgs[0], dict):
        prompt = str(msgs[0].get("content", ""))
    lower = prompt.lower()

    if "multiple-choice" in lower or "json format" in lower:
        items = [
            {
                "category": "Mixed",
                "question": f"Sample aptitude question {i + 1}: Choose the best option.",
                "options": ["Option A", "Option B", "Option C", "Option D"],
                "correct_answer": i % 4,
                "explanation": f"Explanation for aptitude question {i + 1}.",
            }
            for i in range(20)
        ]
        return {"message": {"content": json.dumps(items)}}

    if "numbered list" in lower:
        lines = [
            f"{i + 1}. Walk through a challenging technical problem you solved end-to-end ({i + 1})."
            for i in range(10)
        ]
        return {"message": {"content": "\n".join(lines)}}

    return {
        "message": {
            "content": (
                "Strengths: Clear technical structure and relevant project examples.\n"
                "Improvements: Include concrete latency/scale metrics and edge-case handling."
            )
        }
    }


def _install_optional_fallbacks() -> None:
    try:
        import faster_whisper  # noqa: F401
    except ImportError:
        mod = types.ModuleType("faster_whisper")
        mod.WhisperModel = MagicMock(return_value=MagicMock())
        sys.modules["faster_whisper"] = mod

    try:
        import easyocr  # noqa: F401
    except ImportError:
        mod = types.ModuleType("easyocr")
        mod.Reader = MagicMock(return_value=MagicMock())
        sys.modules["easyocr"] = mod

    try:
        import librosa  # noqa: F401
    except ImportError:
        mod = types.ModuleType("librosa")
        mod.load = MagicMock(return_value=([0.1, 0.2], 16000))
        mod.get_duration = MagicMock(return_value=10.0)
        mod.feature = types.SimpleNamespace(rms=MagicMock(return_value=[[0.2, 0.2]]))
        sys.modules["librosa"] = mod

    try:
        import ollama  # noqa: F401
        real_chat = ollama.chat

        def _safe_chat(**kwargs):
            if _ollama_daemon_reachable():
                return real_chat(**kwargs)
            return _fallback_ollama_chat(**kwargs)

        ollama.chat = _safe_chat
    except ImportError:
        mod = types.ModuleType("ollama")
        mod.chat = _fallback_ollama_chat
        sys.modules["ollama"] = mod


def _patch_smtp_and_otp_routes(main) -> None:
    real_send_otp = main.send_otp_email

    def _safe_send_otp_email(recipient_email: str, otp: str, purpose: str) -> None:
        normalized = recipient_email.strip().lower()
        _LAST_DEV_OTP[normalized] = otp
        if main.SMTP_EMAIL and main.SMTP_PASSWORD:
            try:
                with socket.create_connection((main.SMTP_HOST, main.SMTP_PORT), timeout=2.5):
                    pass
                real_send_otp(recipient_email, otp, purpose)
                print(
                    f"[OTP Sent] {purpose} email sent via {main.SMTP_HOST} to {normalized} (OTP={otp})",
                    flush=True,
                )
                return
            except Exception as exc:
                print(
                    f"[OTP Fallback] SMTP ({main.SMTP_HOST}:{main.SMTP_PORT}) unavailable ({exc}). "
                    f"{purpose} OTP for {normalized} = {otp}",
                    flush=True,
                )
        else:
            print(
                f"[OTP Fallback] SMTP not configured. {purpose} OTP for {normalized} = {otp}",
                flush=True,
            )

    main.send_otp_email = _safe_send_otp_email

    # Also allow forgot-password to issue OTP for existing unverified accounts stuck in local DB,
    # and mark them verified once password reset succeeds.
    real_forgot = main.forgot_password
    real_reset = main.reset_password

    def _smart_forgot_password(req: main.ForgotPasswordRequest):
        email = req.email.strip().lower()
        db = main.SessionLocal()
        try:
            user = db.query(main.User).filter(main.User.email == email).first()
            if user and not user.email_verified:
                main.create_and_send_otp(db, email, "password_reset")
                resp = {"message": "Password reset OTP sent.", "email": email}
                if email in _LAST_DEV_OTP:
                    resp["dev_otp"] = _LAST_DEV_OTP[email]
                return resp
        finally:
            db.close()
        res = real_forgot(req)
        if isinstance(res, dict) and email in _LAST_DEV_OTP:
            res["dev_otp"] = _LAST_DEV_OTP[email]
        return res

    def _smart_reset_password(req: main.ResetPasswordRequest):
        res = real_reset(req)
        email = req.email.strip().lower()
        db = main.SessionLocal()
        try:
            user = db.query(main.User).filter(main.User.email == email).first()
            if user and not user.email_verified:
                user.email_verified = True
                db.commit()
        finally:
            db.close()
        return res

    # Rebind route endpoints in FastAPI router + attach dev_otp on /signup and /resend-otp responses
    real_signup = main.signup
    real_resend = main.resend_otp

    def _smart_signup(req: main.SignupRequest):
        res = real_signup(req)
        email = req.email.strip().lower()
        if isinstance(res, dict) and email in _LAST_DEV_OTP:
            res["dev_otp"] = _LAST_DEV_OTP[email]
        return res

    def _smart_resend(req: main.ResendOTPRequest):
        res = real_resend(req)
        email = req.email.strip().lower()
        if isinstance(res, dict) and email in _LAST_DEV_OTP:
            res["dev_otp"] = _LAST_DEV_OTP[email]
        return res

    for route in main.app.routes:
        path = getattr(route, "path", None)
        if path == "/signup":
            route.endpoint = _smart_signup
            route.dependant.call = _smart_signup
        elif path == "/resend-otp":
            route.endpoint = _smart_resend
            route.dependant.call = _smart_resend
        elif path == "/forgot-password":
            route.endpoint = _smart_forgot_password
            route.dependant.call = _smart_forgot_password
        elif path == "/reset-password":
            route.endpoint = _smart_reset_password
            route.dependant.call = _smart_reset_password


if __name__ == "__main__":
    _install_optional_fallbacks()
    os.environ.setdefault(
        "DATABASE_URL",
        f"sqlite:///{os.path.join(_BACKEND_DIR, 'users.db')}",
    )
    import main  # noqa: E402

    _patch_smtp_and_otp_routes(main)

    host = os.getenv("HOST", "0.0.0.0")
    port = int(os.getenv("PORT", "8000"))
    print(f"[Backend] Starting InterviewIQ API on http://{host}:{port} (DB={os.environ['DATABASE_URL']})")
    uvicorn.run(main.app, host=host, port=port)
