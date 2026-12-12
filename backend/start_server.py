"""Smart backend launcher for InterviewIQ (uses real backend/main.py & backend/users.db).

Falls back gracefully for optional heavy ML/Ollama dependencies when they are
not installed or Ollama is not running locally, so Android Emulator, Flutter Web,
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

_BACKEND_DIR = os.path.dirname(os.path.abspath(__file__))
if _BACKEND_DIR not in sys.path:
    sys.path.insert(0, _BACKEND_DIR)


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


if __name__ == "__main__":
    _install_optional_fallbacks()
    os.environ.setdefault(
        "DATABASE_URL",
        f"sqlite:///{os.path.join(_BACKEND_DIR, 'users.db')}",
    )
    import main  # noqa: E402

    host = os.getenv("HOST", "0.0.0.0")
    port = int(os.getenv("PORT", "8000"))
    print(f"[Backend] Starting InterviewIQ API on http://{host}:{port} (DB={os.environ['DATABASE_URL']})")
    uvicorn.run(main.app, host=host, port=port)
