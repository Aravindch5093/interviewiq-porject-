"""Isolated benchmark server wrapper for InterviewIQ backend.

Boots the real FastAPI app (backend/main.py) against a temporary SQLite database
and mocked ML/Ollama dependencies so 100-VU baseline load tests can measure real
FastAPI + SQLAlchemy + JobMatch + PBKDF2 throughput offline without modifying
workspace databases or requiring GPU/Ollama.
"""

from __future__ import annotations

import os
import sys
import json
import types
import tempfile
from unittest.mock import MagicMock

import uvicorn

_THIS_DIR = os.path.dirname(os.path.abspath(__file__))
_BACKEND_DIR = os.path.abspath(os.path.join(_THIS_DIR, "..", "backend"))
if _BACKEND_DIR not in sys.path:
    sys.path.insert(0, _BACKEND_DIR)

_TEMP_DIR = tempfile.TemporaryDirectory(ignore_cleanup_errors=True)
_ORIGINAL_CWD = os.getcwd()

_faster_whisper_stub = types.ModuleType("faster_whisper")
_faster_whisper_stub.WhisperModel = MagicMock(return_value=MagicMock())
_easyocr_stub = types.ModuleType("easyocr")
_easyocr_stub.Reader = MagicMock(return_value=MagicMock())
def _smart_ollama_chat(**kwargs):
    prompt = ""
    msgs = kwargs.get("messages") or []
    if msgs and isinstance(msgs[0], dict):
        prompt = str(msgs[0].get("content", ""))

    if "multiple-choice" in prompt.lower() or "json format" in prompt.lower():
        items = [
            {
                "category": "Mixed",
                "question": f"Sample aptitude question {i + 1}?",
                "options": ["Option A", "Option B", "Option C", "Option D"],
                "correct_answer": i % 4,
                "explanation": f"Explanation for question {i + 1}.",
            }
            for i in range(20)
        ]
        return {"message": {"content": json.dumps(items)}}

    if "numbered list" in prompt.lower():
        lines = [f"{i + 1}. Explain a real project challenge you solved ({i + 1})." for i in range(20)]
        return {"message": {"content": "\n".join(lines)}}

    return {
        "message": {
            "content": "Strengths: Strong Python and FastAPI skills.\nImprovements: Add measurable latency metrics."
        }
    }


_ollama_stub = types.ModuleType("ollama")
_ollama_stub.chat = MagicMock(side_effect=_smart_ollama_chat)
_librosa_stub = types.ModuleType("librosa")
_librosa_stub.load = MagicMock(return_value=([0.1, 0.2], 16000))
_librosa_stub.get_duration = MagicMock(return_value=10.0)
_librosa_stub.feature = types.SimpleNamespace(rms=MagicMock(return_value=[[0.2, 0.2]]))
_docx_stub = types.ModuleType("docx")
_docx_stub.Document = MagicMock()
_dotenv_stub = types.ModuleType("dotenv")
_dotenv_stub.load_dotenv = MagicMock()

sys.modules.setdefault("faster_whisper", _faster_whisper_stub)
sys.modules.setdefault("easyocr", _easyocr_stub)
sys.modules.setdefault("ollama", _ollama_stub)
sys.modules.setdefault("librosa", _librosa_stub)
sys.modules.setdefault("docx", _docx_stub)
sys.modules.setdefault("dotenv", _dotenv_stub)

os.environ["DATABASE_URL"] = f"sqlite:///{os.path.join(_TEMP_DIR.name, 'bench_users.db')}"

import main  # noqa: E402

# Seed verified users for load testing and E2E automation
_db = main.SessionLocal()
try:
    for _email, _pw, _name in [
        (os.getenv("TEST_EMAIL", "loadtest@example.com").strip().lower(), os.getenv("TEST_PASSWORD", "StrongPass1!"), "Load Test User"),
        ("qa.interviewiq@example.com", "StrongPass1!", "QA Automation User"),
    ]:
        if not _db.query(main.User).filter(main.User.email == _email).first():
            _db.add(
                main.User(
                    name=_name,
                    email=_email,
                    password=main.pwd_context.hash(_pw),
                    email_verified=True,
                )
            )
    _db.commit()
finally:
    _db.close()

if __name__ == "__main__":
    port = int(os.getenv("BENCHMARK_PORT", "8765"))
    try:
        uvicorn.run(main.app, host="127.0.0.1", port=port, log_level="warning")
    finally:
        main.engine.dispose()
        _TEMP_DIR.cleanup()
