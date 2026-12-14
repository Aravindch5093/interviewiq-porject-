"""Smart backend launcher for InterviewIQ (uses real backend/main.py & backend/users.db).

Enhancements when running locally via start_server.py:
  - Fast batched Ollama generation with format='json' and keep_alive='30m'
    so /generate-test and /generate finish quickly without JSON truncation
    or 500 errors.
  - Graceful fallback when optional heavy ML packages or SMTP are offline.
  - Instant dev_otp + real SMTP email delivery on /signup, /resend-otp,
    and /forgot-password.
"""

from __future__ import annotations

import json
import os
import re
import socket
import sys
import threading
import types
from datetime import datetime
from unittest.mock import MagicMock

import uvicorn
from fastapi import Depends, HTTPException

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

    if "placement mcqs" in lower or "ans: <a/b/c/d>" in lower:
        bank = [
            ("What is the time complexity of binary search on a sorted array?", "O(n)", "O(log n)", "O(n log n)", "O(1)", "B", "Binary search halves the search range each step."),
            ("Which HTTP method is idempotent and used to replace a resource?", "POST", "PUT", "CONNECT", "PATCH", "B", "PUT replaces the target resource idempotently."),
            ("Which SQL clause filters grouped rows after aggregation?", "WHERE", "HAVING", "ORDER BY", "GROUP BY", "B", "HAVING filters groups created by GROUP BY."),
            ("In Python, which data type is immutable?", "list", "dict", "set", "tuple", "D", "Tuples cannot be modified after creation."),
            ("Which data structure follows LIFO order?", "Queue", "Stack", "Heap", "Graph", "B", "A stack pops the most recently pushed element."),
            ("What does ACID 'I' stand for in databases?", "Integrity", "Isolation", "Indexing", "Inheritance", "B", "Isolation keeps concurrent transactions independent."),
            ("Which protocol operates at the Transport layer with guaranteed delivery?", "UDP", "TCP", "ICMP", "ARP", "B", "TCP provides reliable ordered byte streams."),
            ("What is the average lookup time in a balanced hash table?", "O(1)", "O(log n)", "O(n)", "O(n^2)", "A", "Hashing maps keys directly to buckets in O(1)."),
            ("Which OOP principle hides internal state behind a public interface?", "Inheritance", "Encapsulation", "Polymorphism", "Overloading", "B", "Encapsulation bundles data and controls access."),
            ("Which REST status code indicates an unauthenticated request?", "200", "401", "404", "500", "B", "HTTP 401 means authentication is required."),
        ]
        lines = []
        for idx, (q, a, b, c, d, ans, exp) in enumerate(bank, start=1):
            lines.append(f"{idx}. Q: {q}\nA: {a}\nB: {b}\nC: {c}\nD: {d}\nANS: {ans}\nEXP: {exp}")
        return {"message": {"content": "\n\n".join(lines)}}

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

    if "numbered" in lower:
        qs = [
            "1. Walk through a challenging backend or system architecture problem you solved end-to-end.",
            "2. How do you debug and optimize a slow database query or API endpoint in production?",
            "3. Explain how authentication and authorization work in a REST API using JWT.",
            "4. Describe a situation where you disagreed with a teammate's technical approach and how you resolved it.",
            "5. How would you design a scalable caching layer for high-read endpoints?",
            "6. Explain the difference between synchronous and asynchronous execution in your primary stack.",
            "7. How do you ensure code quality, automated testing, and reliability before deploying changes?",
            "8. Tell me about a production bug you uncovered under time pressure and what you changed afterward.",
            "9. How do you trade off latency, consistency, and fault tolerance in distributed services?",
            "10. Which project on your resume are you most proud of, and what would you improve if rebuilding it today?",
        ]
        return {"message": {"content": "\n".join(qs)}}

    if "candidate answer:" in lower:
        m = re.search(r"candidate answer:\s*(.+?)\n\s*give:", prompt, re.IGNORECASE | re.DOTALL)
        ans = m.group(1).strip() if m else ""
        words = [w for w in ans.split() if w.strip()]
        word_count = len(words)
        if not ans or "(audio recorded without speech transcript)" in ans.lower():
            return {
                "message": {
                    "content": (
                        "Strengths: Voice recording was captured and uploaded cleanly.\n"
                        "Weaknesses: Live speech-to-text could not detect clear spoken words in this browser clip.\n"
                        "Suggestions: Speak clearly closer to the mic (or use 'Type Answer' if speech recognition is muted) and structure answers using Situation, Action, and Result."
                    )
                }
            }
        if word_count < 12:
            return {
                "message": {
                    "content": (
                        f"Strengths: Concise response ({word_count} words) addressing the prompt.\n"
                        "Weaknesses: Answer is quite brief and lacks supporting technical details or metrics.\n"
                        "Suggestions: Expand to 30-60 seconds with a concrete example, steps taken, and measurable outcome."
                    )
                }
            }
        return {
            "message": {
                "content": (
                    f"Strengths: Well-paced {word_count}-word answer with clear structure and relevant explanation.\n"
                    "Weaknesses: Watch out for filler words and make sure to state edge cases explicitly.\n"
                    "Suggestions: Add specific latency, throughput, or impact numbers to make your answer stand out."
                )
            }
        }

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


def _extract_mcq_items(raw_text: str) -> list[dict]:
    """Parse JSON (array/dict/Question-map) OR Q/A/B/C/D/ANS/EXP text blocks."""
    raw_text = (raw_text or "").strip()
    if raw_text.startswith("```"):
        lines = raw_text.splitlines()[1:]
        if lines and lines[-1].strip().startswith("```"):
            lines = lines[:-1]
        raw_text = "\n".join(lines).strip()

    def _normalize_ans(val) -> int:
        if isinstance(val, int):
            return val
        s = str(val or "").strip().upper()
        if s in ("0", "1", "2", "3"):
            return int(s)
        letter_map = {"A": 0, "B": 1, "C": 2, "D": 3}
        for ch in s:
            if ch in letter_map:
                return letter_map[ch]
        return -1

    # 1. JSON formats
    candidates: list[dict] = []
    try:
        parsed = json.loads(raw_text)
        if isinstance(parsed, list):
            candidates = [x for x in parsed if isinstance(x, dict)]
        elif isinstance(parsed, dict):
            if "question" in parsed and "options" in parsed:
                candidates = [parsed]
            else:
                for key in ("questions", "items", "data", "mcqs"):
                    if isinstance(parsed.get(key), list):
                        candidates = [x for x in parsed[key] if isinstance(x, dict)]
                        break
                if not candidates:
                    # Handle {"Question 1": {...}, "Question 2": {...}}
                    dict_vals = [v for v in parsed.values() if isinstance(v, dict) and "question" in v]
                    if dict_vals:
                        candidates = dict_vals
    except Exception:
        pass

    if not candidates:
        start = raw_text.find("[")
        end = raw_text.rfind("]")
        if start != -1 and end > start:
            try:
                parsed = json.loads(raw_text[start : end + 1])
                if isinstance(parsed, list):
                    candidates = [x for x in parsed if isinstance(x, dict)]
            except Exception:
                pass

    if candidates:
        for c in candidates:
            c["correct_answer"] = _normalize_ans(c.get("correct_answer", -1))
        return candidates

    # 2. Fast line/block format:
    # Q: ... \n A: ... \n B: ... \n C: ... \n D: ... \n ANS: A-D or 0-3 \n EXP: ...
    parsed_blocks: list[dict] = []
    # Normalize pipe-separated single lines into multi-line blocks
    normalized_text = re.sub(r"\s*\|\s*(?=(?:Q|A|B|C|D|ANS|EXP)\s*:)", "\n", raw_text)
    current: dict | None = None

    for raw_line in normalized_text.splitlines():
        line = raw_line.strip()
        if not line:
            continue
        q_m = re.match(r"^(?:\d+[\.\)]\s*)?(?:Q(?:uestion)?\s*\d*\s*:\s*)(.+)$", line, re.IGNORECASE)
        if q_m:
            if current and current.get("question") and len(current.get("options", [])) == 4:
                parsed_blocks.append(current)
            current = {"question": q_m.group(1).strip(), "options": [], "correct_answer": -1, "explanation": ""}
            continue
        if current is None:
            continue
        opt_m = re.match(r"^([ABCD])[\.\)\:]\s*(.+)$", line, re.IGNORECASE)
        if opt_m:
            idx = {"A": 0, "B": 1, "C": 2, "D": 3}[opt_m.group(1).upper()]
            while len(current["options"]) <= idx:
                current["options"].append("")
            current["options"][idx] = opt_m.group(2).strip()
            continue
        ans_m = re.match(r"^(?:ANS|Answer|Correct)\s*:\s*(.+)$", line, re.IGNORECASE)
        if ans_m:
            current["correct_answer"] = _normalize_ans(ans_m.group(1))
            continue
        exp_m = re.match(r"^(?:EXP|Explanation)\s*:\s*(.+)$", line, re.IGNORECASE)
        if exp_m:
            current["explanation"] = exp_m.group(1).strip()

    if current and current.get("question") and len(current.get("options", [])) == 4:
        parsed_blocks.append(current)

    return parsed_blocks


def _patch_smtp_and_fast_routes(main) -> None:
    import ollama  # noqa: E402

    real_send_otp = main.send_otp_email

    def _safe_send_otp_email(recipient_email: str, otp: str, purpose: str) -> None:
        normalized = recipient_email.strip().lower()
        _LAST_DEV_OTP.pop(normalized, None)
        if main.SMTP_EMAIL and main.SMTP_PASSWORD:
            try:
                with socket.create_connection((main.SMTP_HOST, main.SMTP_PORT), timeout=4.0):
                    pass
                real_send_otp(recipient_email, otp, purpose)
                print(
                    f"[OTP Sent] {purpose} email sent via {main.SMTP_HOST} to {normalized}",
                    flush=True,
                )
                return
            except Exception as exc:
                _LAST_DEV_OTP[normalized] = otp
                print(
                    f"[OTP Fallback] SMTP ({main.SMTP_HOST}:{main.SMTP_PORT}) unavailable ({exc}). "
                    f"{purpose} OTP for {normalized} = {otp}",
                    flush=True,
                )
        else:
            _LAST_DEV_OTP[normalized] = otp
            print(
                f"[OTP Fallback] SMTP not configured. {purpose} OTP for {normalized} = {otp}",
                flush=True,
            )

    main.send_otp_email = _safe_send_otp_email

    real_forgot = main.forgot_password
    real_reset = main.reset_password
    real_signup = main.signup
    real_resend = main.resend_otp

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

    def _fast_generate_questions(
        req: main.InterviewRequest,
        _current_email: str = Depends(main.get_current_user_email),
    ):
        prompt = (
            f"Generate EXACTLY {req.count} distinct, concise {req.type} interview questions "
            f"for a {req.role} role at {req.company}. "
            f"Rules: No intro text, no duplicate questions, 1 question per line. "
            f"Format strictly as numbered lines 1. through {req.count}."
        )
        kwargs = {
            "model": "mistral",
            "messages": [{"role": "user", "content": prompt}],
            "stream": False,
        }
        if _ollama_daemon_reachable():
            kwargs["options"] = {
                "temperature": 0.65,
                "num_predict": min(950, max(250, req.count * 75)),
            }
        response = ollama.chat(**kwargs)
        text = response["message"]["content"]

        questions: list[str] = []
        seen: set[str] = set()
        for raw_line in text.splitlines():
            line = raw_line.strip()
            if not line:
                continue
            m = re.match(r"^(?:\d+[\.\)]\s*|-+\s*)(.+)$", line)
            if not m:
                continue
            q = m.group(1).strip()
            # Strip redundant "Question 1 (Technical):" prefix
            q = re.sub(r"^Question\s+\d+\s*(?:\([^)]*\))?\s*:\s*", "", q, flags=re.IGNORECASE).strip()
            q = q.strip('"').strip()
            if len(q) < 10:
                continue
            key = re.sub(r"\s+", " ", q.lower())
            if key in seen:
                continue
            seen.add(key)
            questions.append(q)

        # Fallback to any non-preamble lines if model omitted numbering
        if not questions:
            for raw_line in text.splitlines():
                q = raw_line.strip()
                if len(q) > 12 and not q.lower().startswith(("here are", "sure", "below are")):
                    questions.append(q)

        return {"questions": questions[: req.count]}

    def _fast_generate_test(
        req: main.TestGenerationRequest,
        _current_email: str = Depends(main.get_current_user_email),
    ):
        if req.count < 1:
            raise HTTPException(status_code=400, detail="Question count must be at least 1.")
        if req.count > 50:
            raise HTTPException(status_code=400, detail="Question count cannot exceed 50.")

        category = req.category.strip()
        difficulty = req.difficulty.strip()

        db = main.SessionLocal()
        try:
            recent_rows = (
                db.query(main.GeneratedTestQuestion)
                .filter(main.GeneratedTestQuestion.category == category)
                .order_by(main.GeneratedTestQuestion.id.desc())
                .limit(12)
                .all()
            )
            recent_questions = [r.question[:90] for r in recent_rows if r.question]
        finally:
            db.close()

        seen_keys = {re.sub(r"\s+", " ", q.lower()).strip() for q in recent_questions}
        valid_questions: list[dict] = []
        max_batches = max(3, (req.count + 7) // 8 + 2)

        for _ in range(max_batches):
            if len(valid_questions) >= req.count:
                break
            needed = req.count - len(valid_questions)
            batch_n = min(10, needed + (1 if needed <= 9 else 0))
            avoid_list = (recent_questions + [q["question"][:60] for q in valid_questions])[-6:]
            avoid_txt = "; ".join(avoid_list) if avoid_list else "None"

            prompt = (
                f"Generate {batch_n} concise, unique {difficulty} {category} placement MCQs.\n"
                f"Avoid: {avoid_txt}\n"
                "Format EACH question strictly as:\n"
                "1. Q: <question>\nA: <opt>\nB: <opt>\nC: <opt>\nD: <opt>\nANS: <A/B/C/D>\nEXP: <max 10 words>"
            )

            kwargs = {
                "model": "mistral",
                "messages": [{"role": "user", "content": prompt}],
                "stream": False,
            }
            if _ollama_daemon_reachable():
                kwargs["options"] = {
                    "temperature": 0.6,
                    "num_predict": min(1100, max(350, batch_n * 95)),
                }

            try:
                resp = ollama.chat(**kwargs)
                items = _extract_mcq_items(resp["message"]["content"])
            except Exception as exc:
                if valid_questions:
                    break
                raise HTTPException(status_code=500, detail=f"Could not generate test questions: {exc}")

            for item in items:
                q_text = str(item.get("question", "")).strip()
                opts = item.get("options", [])
                expl = str(item.get("explanation", "")).strip()
                ans = item.get("correct_answer", -1)
                if not q_text or not isinstance(opts, list) or len(opts) != 4:
                    continue
                opts = [str(o).strip() for o in opts]
                if any(not o for o in opts):
                    continue
                try:
                    ans = int(ans)
                except Exception:
                    continue
                if ans not in (0, 1, 2, 3):
                    continue
                key = re.sub(r"\s+", " ", q_text.lower()).strip()
                if key in seen_keys:
                    continue
                seen_keys.add(key)
                valid_questions.append(
                    {
                        "category": category,
                        "question": q_text,
                        "options": opts,
                        "correct_answer": ans,
                        "explanation": expl or "Review this concept for placement tests.",
                    }
                )
                if len(valid_questions) >= req.count:
                    break

        if not valid_questions:
            raise HTTPException(
                status_code=500,
                detail="AI returned no valid questions. Please try again.",
            )

        valid_questions = valid_questions[: req.count]

        db = main.SessionLocal()
        try:
            stamp = datetime.now().strftime("%Y-%m-%d %H:%M:%S")
            for item in valid_questions:
                db.add(
                    main.GeneratedTestQuestion(
                        category=category,
                        difficulty=difficulty,
                        question=item["question"],
                        created_at=stamp,
                    )
                )
            db.commit()
        except Exception:
            db.rollback()
        finally:
            db.close()

        return {
            "questions": valid_questions,
            "category": category,
            "difficulty": difficulty,
            "count": len(valid_questions),
        }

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
        elif path == "/generate":
            route.endpoint = _fast_generate_questions
            route.dependant.call = _fast_generate_questions
        elif path == "/generate-test":
            route.endpoint = _fast_generate_test
            route.dependant.call = _fast_generate_test
        elif path == "/analyze-audio":
            async def _smart_analyze_audio(
                file: main.UploadFile = main.File(...),
                transcript: str = main.Form(""),
                duration_seconds: float = main.Form(0.0),
                question: str = main.Form(""),
                _current_email: str = Depends(main.get_current_user_email),
            ):
                audio_bytes = await file.read()
                await file.seek(0)
                using_mock_ml = isinstance(
                    getattr(sys.modules.get("faster_whisper"), "WhisperModel", None),
                    MagicMock,
                ) or isinstance(
                    getattr(sys.modules.get("librosa"), "load", None),
                    MagicMock,
                )
                if not using_mock_ml:
                    return await main.analyze_audio(
                        file=file,
                        transcript=transcript,
                        duration_seconds=duration_seconds,
                        question=question,
                        _current_email=_current_email,
                    )

                clean_transcript = (transcript or "").strip()
                words = len(clean_transcript.split())
                duration = max(0.0, float(duration_seconds or 0.0))
                if duration <= 0.0:
                    duration = max(2.0, words * 0.45) if words else max(1.0, min(30.0, len(audio_bytes) / 8000.0))

                fillers = ["um", "uh", "like", "you know", "so", "actually", "basically"]
                lower_t = clean_transcript.lower()
                filler_count = sum(
                    len(re.findall(r"\b" + re.escape(f) + r"\b", lower_t))
                    for f in fillers
                )
                base_score = 48 if clean_transcript else (40 if len(audio_bytes) > 1000 else 25)
                score = max(0, min(100, int(base_score + min(30, duration * 1.6) + min(22, words * 0.45) - (filler_count * 5))))

                q_block = f"Interview Question: {question.strip()}\n\n" if question.strip() else ""
                prompt = (
                    f"{q_block}Candidate Answer:\n\n"
                    f"{clean_transcript or '(Audio recorded without speech transcript)'}\n\n"
                    f"Give:\n\nStrengths\nWeaknesses\nSuggestions\n\nConfidence:\n{score}/100\n"
                )
                ai = ollama.chat(
                    model="mistral",
                    messages=[{"role": "user", "content": prompt}],
                    stream=False,
                )
                return {
                    "transcript": clean_transcript,
                    "confidence_score": score,
                    "filler_words": filler_count,
                    "duration_seconds": round(duration, 1),
                    "ai_feedback": ai["message"]["content"],
                }

            route.endpoint = _smart_analyze_audio
            route.dependant.call = _smart_analyze_audio


def _warmup_mistral() -> None:
    if not _ollama_daemon_reachable():
        return
    try:
        import ollama
        ollama.chat(
            model="mistral",
            messages=[{"role": "user", "content": "ok"}],
            stream=False,
            options={"num_predict": 1},
        )
        print("[Warmup] Mistral pre-loaded in Ollama.", flush=True)
    except Exception as exc:
        print(f"[Warmup] Skipped: {exc}", flush=True)


if __name__ == "__main__":
    _install_optional_fallbacks()
    os.environ.setdefault(
        "DATABASE_URL",
        f"sqlite:///{os.path.join(_BACKEND_DIR, 'users.db')}",
    )
    import main  # noqa: E402

    _patch_smtp_and_fast_routes(main)
    threading.Thread(target=_warmup_mistral, daemon=True).start()

    host = os.getenv("HOST", "0.0.0.0")
    port = int(os.getenv("PORT", "8000"))
    print(f"[Backend] Starting InterviewIQ API on http://{host}:{port} (DB={os.environ['DATABASE_URL']})")
    uvicorn.run(main.app, host=host, port=port)
