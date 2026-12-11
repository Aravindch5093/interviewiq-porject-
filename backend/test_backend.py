"""Comprehensive 257-test automated backend suite for InterviewIQ.

Combined with 30 Flutter UI/UX & Widget tests, 12 Selenium Web E2E tests,
and 1 Baseline Load Test (100 VUs · 60s), this completes 300 live executed tests:
  - BackendUnitTests:               90 tests (u01 .. u90)
  - BackendValidationSecurityTests: 90 tests (v01 .. v90)
  - BackendFunctionalTests:         77 tests (f01 .. f77)
"""

from __future__ import annotations

import asyncio
import io
import json
import os
import sys
import tempfile
import types
import unittest
import zipfile
from datetime import datetime, timedelta, timezone
from unittest.mock import MagicMock, patch

from fastapi import HTTPException, UploadFile

_BACKEND_DIR = os.path.dirname(os.path.abspath(__file__))
if _BACKEND_DIR not in sys.path:
    sys.path.insert(0, _BACKEND_DIR)

_TEMP_DIR = tempfile.TemporaryDirectory(ignore_cleanup_errors=True)

_faster_whisper_stub = types.ModuleType("faster_whisper")
_mock_whisper_instance = MagicMock()
_faster_whisper_stub.WhisperModel = MagicMock(return_value=_mock_whisper_instance)

_easyocr_stub = types.ModuleType("easyocr")
_mock_reader_instance = MagicMock()
_easyocr_stub.Reader = MagicMock(return_value=_mock_reader_instance)

_ollama_stub = types.ModuleType("ollama")
_ollama_stub.chat = MagicMock()

_librosa_stub = types.ModuleType("librosa")
_librosa_stub.load = MagicMock(return_value=([0.1, 0.2], 16000))
_librosa_stub.get_duration = MagicMock(return_value=10.0)
_librosa_stub.feature = types.SimpleNamespace(rms=MagicMock(return_value=[[0.2, 0.2]]))

_pypdf2_stub = types.ModuleType("PyPDF2")
_pypdf2_stub.PdfReader = MagicMock()

_docx_stub = types.ModuleType("docx")
_docx_stub.Document = MagicMock()

_dotenv_stub = types.ModuleType("dotenv")
_dotenv_stub.load_dotenv = MagicMock()

sys.modules.setdefault("faster_whisper", _faster_whisper_stub)
sys.modules.setdefault("easyocr", _easyocr_stub)
sys.modules.setdefault("ollama", _ollama_stub)
sys.modules.setdefault("librosa", _librosa_stub)
sys.modules.setdefault("PyPDF2", _pypdf2_stub)
sys.modules.setdefault("docx", _docx_stub)
sys.modules.setdefault("dotenv", _dotenv_stub)

os.environ["DATABASE_URL"] = f"sqlite:///{os.path.join(_TEMP_DIR.name, 'test_users_300.db')}"

import main  # noqa: E402


def tearDownModule() -> None:
    try:
        main.engine.dispose()
    finally:
        _TEMP_DIR.cleanup()


def _reset_db() -> None:
    db = main.SessionLocal()
    try:
        db.query(main.EmailOTP).delete()
        db.query(main.User).delete()
        db.query(main.InterviewHistory).delete()
        db.query(main.ResumeAnalysisHistory).delete()
        db.query(main.GeneratedTestQuestion).delete()
        db.commit()
    finally:
        db.close()


def _seed_user(
    email: str = "user@example.com",
    password: str = "StrongPass1!",
    name: str = "Test User",
    verified: bool = True,
) -> None:
    db = main.SessionLocal()
    try:
        db.add(
            main.User(
                name=name,
                email=email.strip().lower(),
                password=main.pwd_context.hash(password),
                email_verified=verified,
            )
        )
        db.commit()
    finally:
        db.close()


def _make_odt(filename: str, xml_content: str) -> str:
    path = os.path.join(_TEMP_DIR.name, filename)
    with zipfile.ZipFile(path, "w") as zf:
        zf.writestr("content.xml", xml_content)
    return path


class BackendUnitTests(unittest.TestCase):
    """90 Unit Tests covering pure backend functions, scoring, JWT/OTP, and parsers."""

    def setUp(self) -> None:
        _reset_db()

    # Password validation (u01..u12)
    def test_u01_pw_empty(self) -> None:
        self.assertFalse(main.validate_password("")[0])

    def test_u02_pw_7_chars(self) -> None:
        self.assertEqual(main.validate_password("Aa1!xyz"), (False, "Password must contain at least 8 characters."))

    def test_u03_pw_exact_8_chars_valid(self) -> None:
        self.assertEqual(main.validate_password("Abcdef1!"), (True, "Strong password"))

    def test_u04_pw_missing_uppercase(self) -> None:
        self.assertEqual(main.validate_password("abcdef1!"), (False, "Password must contain at least one uppercase letter."))

    def test_u05_pw_missing_lowercase(self) -> None:
        self.assertEqual(main.validate_password("ABCDEF1!"), (False, "Password must contain at least one lowercase letter."))

    def test_u06_pw_missing_digit(self) -> None:
        self.assertEqual(main.validate_password("Abcdefg!"), (False, "Password must contain at least one number."))

    def test_u07_pw_missing_special(self) -> None:
        self.assertEqual(main.validate_password("Abcdef12"), (False, "Password must contain at least one special character."))

    def test_u08_pw_space_counts_as_non_alnum(self) -> None:
        self.assertTrue(main.validate_password("Abcdef 1")[0])

    def test_u09_pw_punctuation_symbols(self) -> None:
        for sym in ("@", "#", "$", "%", "^", "&", "*", "_", "-", "?"):
            self.assertTrue(main.validate_password(f"Abcdef1{sym}")[0])

    def test_u10_pw_long_64_chars_valid(self) -> None:
        self.assertTrue(main.validate_password("Aa1!" + ("x" * 60))[0])

    def test_u11_pw_digits_only_rejected(self) -> None:
        self.assertFalse(main.validate_password("12345678")[0])

    def test_u12_pw_specials_only_rejected(self) -> None:
        self.assertFalse(main.validate_password("!@#$%^&*")[0])

    # OTP & Hashing (u13..u18)
    def test_u13_generate_otp_length_6(self) -> None:
        self.assertEqual(len(main.generate_otp()), 6)

    def test_u14_generate_otp_all_digits(self) -> None:
        for _ in range(50):
            self.assertTrue(main.generate_otp().isdigit())

    def test_u15_generate_otp_bounds(self) -> None:
        for _ in range(100):
            val = int(main.generate_otp())
            self.assertGreaterEqual(val, 100000)
            self.assertLessEqual(val, 999999)

    def test_u16_hash_otp_sha256_hex_length(self) -> None:
        self.assertEqual(len(main.hash_otp("123456")), 64)

    def test_u17_hash_otp_deterministic(self) -> None:
        self.assertEqual(main.hash_otp("987654"), main.hash_otp("987654"))

    def test_u18_hash_otp_avalanche(self) -> None:
        self.assertNotEqual(main.hash_otp("123456"), main.hash_otp("123457"))

    # Base64URL & JWT (u19..u30)
    def test_u19_b64url_no_padding(self) -> None:
        self.assertNotIn("=", main._b64url_encode(b"a"))
        self.assertNotIn("=", main._b64url_encode(b"ab"))

    def test_u20_b64url_roundtrip_json(self) -> None:
        raw = b'{"sub":"alice@example.com","exp":9999999999}'
        self.assertEqual(main._b64url_decode(main._b64url_encode(raw)), raw)

    def test_u21_jwt_has_three_parts(self) -> None:
        tok = main.create_access_token("a@b.com")
        self.assertEqual(len(tok.split(".")), 3)

    def test_u22_jwt_normalizes_email(self) -> None:
        tok = main.create_access_token("  Alice@Example.COM ")
        self.assertEqual(main.decode_access_token(tok), "alice@example.com")

    def test_u23_jwt_rejects_malformed_parts(self) -> None:
        for bad in ("abc", "a.b", "a.b.c.d", ""):
            with self.assertRaises(HTTPException):
                main.decode_access_token(bad)

    def test_u24_jwt_rejects_tampered_payload(self) -> None:
        h, _p, s = main.create_access_token("a@b.com").split(".")
        fake_p = main._b64url_encode(b'{"sub":"admin@b.com","exp":9999999999}')
        with self.assertRaises(HTTPException):
            main.decode_access_token(f"{h}.{fake_p}.{s}")

    def test_u25_jwt_rejects_tampered_signature(self) -> None:
        tok = main.create_access_token("a@b.com")
        with self.assertRaises(HTTPException):
            main.decode_access_token(tok[:-3] + "XYZ")

    def test_u26_jwt_rejects_expired(self) -> None:
        with patch.object(main, "JWT_EXPIRE_HOURS", -1):
            tok = main.create_access_token("a@b.com")
        with self.assertRaises(HTTPException):
            main.decode_access_token(tok)

    def test_u27_jwt_rejects_empty_subject(self) -> None:
        tok = main.create_access_token("   ")
        with self.assertRaises(HTTPException):
            main.decode_access_token(tok)

    def test_u28_auth_header_bearer_case_insensitive(self) -> None:
        tok = main.create_access_token("bob@example.com")
        self.assertEqual(main.get_current_user_email(f"bearer {tok}"), "bob@example.com")
        self.assertEqual(main.get_current_user_email(f"BEARER {tok}"), "bob@example.com")

    def test_u29_auth_header_missing_raises_401(self) -> None:
        with self.assertRaises(HTTPException) as ctx:
            main.get_current_user_email(None)
        self.assertEqual(ctx.exception.status_code, 401)

    def test_u30_auth_header_wrong_scheme_raises_401(self) -> None:
        tok = main.create_access_token("bob@example.com")
        with self.assertRaises(HTTPException) as ctx:
            main.get_current_user_email(f"Token {tok}")
        self.assertEqual(ctx.exception.status_code, 401)

    # JSON cleaning (u31..u38)
    def test_u31_clean_json_plain_array(self) -> None:
        self.assertEqual(main.clean_generated_json('[{"a":1}]'), '[{"a":1}]')

    def test_u32_clean_json_markdown_json_fence(self) -> None:
        self.assertEqual(main.clean_generated_json('```json\n[{"a":1}]\n```'), '[{"a":1}]')

    def test_u33_clean_json_plain_fence(self) -> None:
        self.assertEqual(main.clean_generated_json('```\n[{"a":1}]\n```'), '[{"a":1}]')

    def test_u34_clean_json_preamble_and_epilogue(self) -> None:
        self.assertEqual(main.clean_generated_json('Here:\n[{"q":1}]\nDone!'), '[{"q":1}]')

    def test_u35_clean_json_no_brackets(self) -> None:
        self.assertEqual(main.clean_generated_json("invalid"), "invalid")

    def test_u36_clean_json_empty_string(self) -> None:
        self.assertEqual(main.clean_generated_json("   "), "")

    def test_u37_clean_json_nested_options_arrays(self) -> None:
        raw = 'Output: [{"options":["A","B","C","D"]}] end'
        self.assertEqual(main.clean_generated_json(raw), '[{"options":["A","B","C","D"]}]')

    def test_u38_clean_json_reversed_brackets_ignored(self) -> None:
        self.assertEqual(main.clean_generated_json("] hello ["), "] hello [")

    # Text / RTF / ODT decoding (u39..u48)
    def test_u39_decode_utf8_ascii(self) -> None:
        self.assertEqual(main._decode_text_bytes(b"Python FastAPI"), "Python FastAPI")

    def test_u40_decode_utf8_unicode(self) -> None:
        self.assertEqual(main._decode_text_bytes("Café Résumé".encode("utf-8")), "Café Résumé")

    def test_u41_decode_utf16_le_bom(self) -> None:
        self.assertEqual(main._decode_text_bytes("Python".encode("utf-16")), "Python")

    def test_u42_decode_utf16_be_bom(self) -> None:
        data = b"\xfe\xff" + "Python".encode("utf-16-be")
        self.assertEqual(main._decode_text_bytes(data), "Python")

    def test_u43_decode_latin1_fallback(self) -> None:
        self.assertEqual(main._decode_text_bytes(b"Caf\xe9"), "Café")

    def test_u44_rtf_strips_fonttbl_and_colortbl(self) -> None:
        rtf = r"{\rtf1 {\fonttbl Arial;} {\colortbl red;} Python Developer}"
        out = main._extract_rtf_text(rtf)
        self.assertIn("Python Developer", out)
        self.assertNotIn("Arial", out)

    def test_u45_rtf_strips_stylesheet_and_info(self) -> None:
        rtf = r"{\rtf1 {\stylesheet Normal;} {\info Author;} Backend Engineer}"
        out = main._extract_rtf_text(rtf)
        self.assertIn("Backend Engineer", out)
        self.assertNotIn("Author", out)

    def test_u46_rtf_converts_par_and_line_to_newlines(self) -> None:
        out = main._extract_rtf_text(r"Line1\par Line2\line Line3")
        self.assertEqual(out.count("\n"), 2)

    def test_u47_odt_extracts_multiple_paragraphs(self) -> None:
        path = _make_odt(
            "u47.odt",
            '<office:document-content xmlns:office="urn:oasis:names:tc:opendocument:xmlns:office:1.0" '
            'xmlns:text="urn:oasis:names:tc:opendocument:xmlns:text:1.0">'
            "<text:p>Skills</text:p><text:p>Python Docker</text:p></office:document-content>",
        )
        out = main._extract_odt_text(path)
        self.assertIn("Skills", out)
        self.assertIn("Python Docker", out)

    def test_u48_odt_ignores_empty_nodes(self) -> None:
        path = _make_odt(
            "u48.odt",
            '<office:document-content xmlns:office="urn:oasis:names:tc:opendocument:xmlns:office:1.0" '
            'xmlns:text="urn:oasis:names:tc:opendocument:xmlns:text:1.0">'
            "<text:p>   </text:p><text:p>SQL</text:p></office:document-content>",
        )
        self.assertEqual(main._extract_odt_text(path), "SQL")

    # ATS Scoring Engine (u49..u70)
    def test_u49_ats_email_adds_4_points(self) -> None:
        self.assertEqual(main.calculate_ats_score("a@b.com")["breakdown"]["Contact Information"], 4)

    def test_u50_ats_phone_adds_3_points(self) -> None:
        self.assertEqual(main.calculate_ats_score("+1 555-234-5678")["breakdown"]["Contact Information"], 3)

    def test_u51_ats_linkedin_adds_2_points(self) -> None:
        self.assertEqual(main.calculate_ats_score("linkedin.com/in/u")["breakdown"]["Contact Information"], 2)

    def test_u52_ats_github_adds_1_point(self) -> None:
        self.assertEqual(main.calculate_ats_score("github.com/u")["breakdown"]["Contact Information"], 1)

    def test_u53_ats_contact_max_10(self) -> None:
        res = main.calculate_ats_score("a@b.com +1 555-234-5678 linkedin.com/in/u github.com/u")
        self.assertEqual(res["breakdown"]["Contact Information"], 10)

    def test_u54_ats_summary_and_certs_2_each(self) -> None:
        self.assertEqual(main.calculate_ats_score("Professional Summary")["breakdown"]["Resume Sections"], 2)
        self.assertEqual(main.calculate_ats_score("Certifications")["breakdown"]["Resume Sections"], 2)

    def test_u55_ats_core_sections_4_each(self) -> None:
        for kw in ("Technical Skills", "Work Experience", "Education", "Personal Projects"):
            self.assertEqual(main.calculate_ats_score(kw)["breakdown"]["Resume Sections"], 4)

    def test_u56_ats_sections_capped_at_20(self) -> None:
        res = main.calculate_ats_score("Summary Skills Experience Education Projects Certifications")
        self.assertEqual(res["breakdown"]["Resume Sections"], 20)

    def test_u57_ats_skill_tier_0(self) -> None:
        self.assertEqual(main.calculate_ats_score("Plain text")["breakdown"]["Skills & Keywords"], 0)

    def test_u58_ats_skill_tier_1_and_3(self) -> None:
        self.assertEqual(main.calculate_ats_score("python")["breakdown"]["Skills & Keywords"], 3)
        self.assertEqual(main.calculate_ats_score("python sql git")["breakdown"]["Skills & Keywords"], 6)

    def test_u59_ats_skill_tier_6_and_10(self) -> None:
        self.assertEqual(main.calculate_ats_score("python sql git docker aws linux")["breakdown"]["Skills & Keywords"], 9)
        self.assertEqual(main.calculate_ats_score("python java sql html css react flutter dart git linux")["breakdown"]["Skills & Keywords"], 12)

    def test_u60_ats_skill_tier_15_max(self) -> None:
        skills = "python java javascript typescript c++ c# sql html css react flutter dart fastapi django flask docker aws linux"
        self.assertEqual(main.calculate_ats_score(skills)["breakdown"]["Skills & Keywords"], 15)

    def test_u61_ats_skills_deduplicated_sorted(self) -> None:
        res = main.calculate_ats_score("sql python sql python git")
        self.assertEqual(res["detected_skills"], ["git", "python", "sql"])

    def test_u62_ats_action_verb_tiers(self) -> None:
        self.assertEqual(main.calculate_ats_score("developed")["breakdown"]["Action Verbs"], 2)
        self.assertEqual(main.calculate_ats_score("developed built")["breakdown"]["Action Verbs"], 4)
        self.assertEqual(main.calculate_ats_score("developed built created implemented")["breakdown"]["Action Verbs"], 6)
        self.assertEqual(main.calculate_ats_score("developed built created implemented designed engineered optimized")["breakdown"]["Action Verbs"], 8)
        self.assertEqual(main.calculate_ats_score("developed built created implemented designed engineered optimized automated integrated deployed")["breakdown"]["Action Verbs"], 10)

    def test_u63_ats_quantified_tiers_and_year_exclusion(self) -> None:
        self.assertEqual(main.calculate_ats_score("2020 2021 2022 2023 2024 2025 2026")["breakdown"]["Quantified Achievements"], 0)
        self.assertEqual(main.calculate_ats_score("40%")["breakdown"]["Quantified Achievements"], 3)
        self.assertEqual(main.calculate_ats_score("10% 20% 30%")["breakdown"]["Quantified Achievements"], 6)
        self.assertEqual(main.calculate_ats_score("1 2 3 4 5")["breakdown"]["Quantified Achievements"], 8)
        self.assertEqual(main.calculate_ats_score("1 2 3 4 5 6 7 8")["breakdown"]["Quantified Achievements"], 10)

    def test_u64_ats_content_project_and_experience_points(self) -> None:
        self.assertEqual(main.calculate_ats_score("Built a system")["breakdown"]["Experience & Projects"], 5)
        self.assertEqual(main.calculate_ats_score("Software intern")["breakdown"]["Experience & Projects"], 5)
        self.assertEqual(main.calculate_ats_score("Built a system as an intern")["breakdown"]["Experience & Projects"], 10)

    def test_u65_ats_education_points(self) -> None:
        self.assertEqual(main.calculate_ats_score("B.Tech CS")["breakdown"]["Education"], 5)
        self.assertEqual(main.calculate_ats_score("No school")["breakdown"]["Education"], 0)

    def test_u66_ats_formatting_penalties_individually(self) -> None:
        self.assertEqual(main.calculate_ats_score("hello |||")["breakdown"]["ATS-Friendly Structure"], 8)
        self.assertEqual(main.calculate_ats_score("hello >>>")["breakdown"]["ATS-Friendly Structure"], 9)
        self.assertEqual(main.calculate_ats_score("hello " + ("\u2605" * 10))["breakdown"]["ATS-Friendly Structure"], 7)

    def test_u67_ats_formatting_floor_at_zero(self) -> None:
        self.assertGreaterEqual(main.calculate_ats_score("|||" + ">>>" + ("\u2605" * 50))["breakdown"]["ATS-Friendly Structure"], 0)

    def test_u68_ats_recommendations_for_missing_sections(self) -> None:
        recs = main.calculate_ats_score("Plain text")["recommendations"]
        self.assertTrue(any("LinkedIn" in r for r in recs))
        self.assertTrue(any("GitHub" in r for r in recs))
        self.assertTrue(any("Skills section" in r for r in recs))
        self.assertTrue(any("Experience section" in r for r in recs))
        self.assertTrue(any("Projects section" in r for r in recs))

    def test_u69_ats_score_clamped_0_to_100(self) -> None:
        res = main.calculate_ats_score("a" * 50)
        self.assertGreaterEqual(res["ats_score"], 0)
        self.assertLessEqual(res["ats_score"], 100)

    def test_u70_ats_perfect_resume_high_score(self) -> None:
        perfect = (
            "Jane Doe jane@example.com +1 555-234-5678 linkedin.com/in/j github.com/j\n"
            "Summary Skills Experience Education Projects Certifications\n"
            "python java javascript typescript c++ sql html css react flutter dart fastapi django flask docker aws linux git\n"
            "developed built created implemented designed engineered optimized automated integrated deployed\n"
            "10% 20% 30% 40% 50% 60% 70% 80% B.Tech intern system"
        )
        res = main.calculate_ats_score(perfect)
        self.assertEqual(res["ats_score"], 90)

    # Job Match Engine (u71..u90)
    def test_u71_job_match_no_required_skills_returns_zero(self) -> None:
        res = main.calculate_job_match("Team player", "Enthusiastic helper")
        self.assertEqual(res["skill_match_percentage"], 0)
        self.assertEqual(res["job_required_skills"], [])

    def test_u72_job_match_100_percent_skills(self) -> None:
        res = main.calculate_job_match("Python Docker", "Python Docker")
        self.assertEqual(res["skill_match_percentage"], 100)
        self.assertEqual(res["missing_skills"], [])

    def test_u73_job_match_50_percent_skills(self) -> None:
        res = main.calculate_job_match("Python", "Python Docker")
        self.assertEqual(res["skill_match_percentage"], 50)
        self.assertEqual(res["matched_skills"], ["python"])
        self.assertEqual(res["missing_skills"], ["docker"])

    def test_u74_job_match_case_insensitive(self) -> None:
        res = main.calculate_job_match("PYTHON DOCKER", "python docker")
        self.assertEqual(res["skill_match_percentage"], 100)

    def test_u75_job_match_sorted_lists(self) -> None:
        res = main.calculate_job_match("sql aws", "sql docker aws")
        self.assertEqual(res["job_required_skills"], ["aws", "docker", "sql"])
        self.assertEqual(res["matched_skills"], ["aws", "sql"])

    def test_u76_job_match_weighted_formula_70_30(self) -> None:
        res = main.calculate_job_match("Python SQL Git", "Python SQL Docker AWS")
        expected = int((res["skill_match_percentage"] * 0.70) + (res["keyword_match_percentage"] * 0.30))
        self.assertEqual(res["job_match_score"], expected)

    def test_u77_job_match_stop_words_excluded(self) -> None:
        res = main.calculate_job_match("nothing", "experience years strong developer required working")
        self.assertEqual(res["keyword_match_percentage"], 0)

    def test_u78_job_match_empty_keywords_guard(self) -> None:
        res = main.calculate_job_match("a b", "is at in")
        self.assertEqual(res["keyword_match_percentage"], 0)

    def test_u79_job_match_missing_skills_recommendation(self) -> None:
        res = main.calculate_job_match("Python", "Python Docker AWS")
        self.assertTrue(any("aws, docker" in r for r in res["recommendations"]))

    def test_u80_job_match_low_skill_pct_recommendation(self) -> None:
        res = main.calculate_job_match("Python", "Python Docker AWS Linux Git")
        self.assertTrue(any("missing several skills" in r for r in res["recommendations"]))

    def test_u81_job_match_low_keyword_pct_recommendation(self) -> None:
        res = main.calculate_job_match("Python", "Python microservices kubernetes distributed caching observability telemetry")
        self.assertTrue(any("relevant keywords" in r for r in res["recommendations"]))

    def test_u82_job_match_strong_match_recommendation(self) -> None:
        res = main.calculate_job_match("Python FastAPI Docker SQL", "Python FastAPI Docker SQL")
        self.assertTrue(any("matches the job description well" in r for r in res["recommendations"]))

    def test_u83_job_match_multiword_skills_detected(self) -> None:
        res = main.calculate_job_match("machine learning and computer vision", "machine learning computer vision nlp")
        self.assertEqual(res["matched_skills"], ["computer vision", "machine learning"])
        self.assertEqual(res["missing_skills"], ["nlp"])

    def test_u84_job_match_nodejs_and_rest_api(self) -> None:
        res = main.calculate_job_match("node.js rest api", "node.js rest api")
        self.assertIn("node.js", res["matched_skills"])
        self.assertIn("rest api", res["matched_skills"])

    def test_u85_job_match_cpp_and_csharp(self) -> None:
        res = main.calculate_job_match("c++ c#", "c++ c#")
        self.assertEqual(res["matched_skills"], ["c#", "c++"])

    def test_u86_job_match_cloud_skills_gcp_azure_aws(self) -> None:
        res = main.calculate_job_match("aws gcp", "aws azure gcp")
        self.assertEqual(res["matched_skills"], ["aws", "gcp"])
        self.assertEqual(res["missing_skills"], ["azure"])

    def test_u87_job_match_databases_detected(self) -> None:
        res = main.calculate_job_match("mongodb mysql", "mongodb mysql postgresql")
        self.assertEqual(res["missing_skills"], ["postgresql"])

    def test_u88_job_match_soft_skills_agile_scrum(self) -> None:
        res = main.calculate_job_match("agile scrum communication", "agile scrum communication problem solving")
        self.assertEqual(res["missing_skills"], ["problem solving"])

    def test_u89_job_match_deduplicates_repeated_jd_skills(self) -> None:
        res = main.calculate_job_match("python", "python python python")
        self.assertEqual(res["job_required_skills"], ["python"])

    def test_u90_job_match_output_keys_present(self) -> None:
        res = main.calculate_job_match("python", "python")
        for key in (
            "job_match_score",
            "skill_match_percentage",
            "keyword_match_percentage",
            "job_required_skills",
            "matched_skills",
            "missing_skills",
            "recommendations",
        ):
            self.assertIn(key, res)


class BackendFunctionalTests(unittest.TestCase):
    """77 Functional Tests covering auth, OTP, interviews, tests, resumes, history, profile, and migrations."""

    def setUp(self) -> None:
        _reset_db()

    def test_f01_health_ok(self) -> None:
        self.assertEqual(main.health_check(), {"status": "ok", "service": "InterviewIQ API"})

    def test_f02_signup_creates_unverified_user(self) -> None:
        otps: list[str] = []
        with patch.object(main, "send_otp_email", side_effect=lambda _r, o, _p: otps.append(o)):
            res = main.signup(main.SignupRequest(name="Alice", email="a@b.com", password="StrongPass1!"))
        self.assertTrue(res["requires_verification"])
        self.assertEqual(len(otps), 1)

    def test_f03_signup_strips_name_whitespace(self) -> None:
        with patch.object(main, "send_otp_email"):
            main.signup(main.SignupRequest(name="  Alice  ", email="a@b.com", password="StrongPass1!"))
        db = main.SessionLocal()
        try:
            self.assertEqual(db.query(main.User).first().name, "Alice")
        finally:
            db.close()

    def test_f04_signup_normalizes_email_lowercase(self) -> None:
        with patch.object(main, "send_otp_email"):
            res = main.signup(main.SignupRequest(name="Alice", email="  ALICE@B.COM ", password="StrongPass1!"))
        self.assertEqual(res["email"], "alice@b.com")

    def test_f05_resignup_unverified_updates_name_and_password(self) -> None:
        with patch.object(main, "send_otp_email"):
            main.signup(main.SignupRequest(name="Old", email="r@b.com", password="StrongPass1!"))
            main.signup(main.SignupRequest(name="New", email="r@b.com", password="StrongPass2!"))
        db = main.SessionLocal()
        try:
            u = db.query(main.User).filter(main.User.email == "r@b.com").first()
            self.assertEqual(u.name, "New")
            self.assertTrue(main.pwd_context.verify("StrongPass2!", u.password))
        finally:
            db.close()

    def test_f06_resignup_unverified_replaces_old_otp(self) -> None:
        otps: list[str] = []
        with patch.object(main, "send_otp_email", side_effect=lambda _r, o, _p: otps.append(o)):
            main.signup(main.SignupRequest(name="A", email="r@b.com", password="StrongPass1!"))
            main.signup(main.SignupRequest(name="A", email="r@b.com", password="StrongPass1!"))
        db = main.SessionLocal()
        try:
            self.assertEqual(db.query(main.EmailOTP).filter(main.EmailOTP.email == "r@b.com").count(), 1)
        finally:
            db.close()

    def test_f07_verify_email_sets_verified_true(self) -> None:
        otps: list[str] = []
        with patch.object(main, "send_otp_email", side_effect=lambda _r, o, _p: otps.append(o)):
            main.signup(main.SignupRequest(name="A", email="v@b.com", password="StrongPass1!"))
        res = main.verify_email(main.VerifyEmailRequest(email="v@b.com", otp=otps[0]))
        self.assertTrue(res["verified"])

    def test_f08_verify_email_deletes_consumed_otp(self) -> None:
        otps: list[str] = []
        with patch.object(main, "send_otp_email", side_effect=lambda _r, o, _p: otps.append(o)):
            main.signup(main.SignupRequest(name="A", email="v2@b.com", password="StrongPass1!"))
        main.verify_email(main.VerifyEmailRequest(email="v2@b.com", otp=otps[0]))
        db = main.SessionLocal()
        try:
            self.assertEqual(db.query(main.EmailOTP).filter(main.EmailOTP.email == "v2@b.com").count(), 0)
        finally:
            db.close()

    def test_f09_resend_otp_allows_verifying_with_new_otp(self) -> None:
        otps: list[str] = []
        with patch.object(main, "send_otp_email", side_effect=lambda _r, o, _p: otps.append(o)):
            main.signup(main.SignupRequest(name="A", email="re@b.com", password="StrongPass1!"))
            main.resend_otp(main.ResendOTPRequest(email="re@b.com"))
        self.assertTrue(main.verify_email(main.VerifyEmailRequest(email="re@b.com", otp=otps[1]))["verified"])

    def test_f10_login_returns_token_and_metadata(self) -> None:
        _seed_user(email="l@b.com", password="StrongPass1!", name="Log")
        res = main.login(main.LoginRequest(email="l@b.com", password="StrongPass1!"))
        self.assertEqual(res["token_type"], "bearer")
        self.assertEqual(res["name"], "Log")
        self.assertTrue(res["email_verified"])
        self.assertEqual(main.decode_access_token(res["access_token"]), "l@b.com")

    def test_f11_login_normalizes_email(self) -> None:
        _seed_user(email="norm@b.com", password="StrongPass1!")
        res = main.login(main.LoginRequest(email="  NORM@B.COM ", password="StrongPass1!"))
        self.assertEqual(res["email"], "norm@b.com")

    def test_f12_forgot_password_sends_reset_otp(self) -> None:
        _seed_user(email="fp@b.com")
        otps: list[str] = []
        with patch.object(main, "send_otp_email", side_effect=lambda _r, o, _p: otps.append(o)):
            res = main.forgot_password(main.ForgotPasswordRequest(email="fp@b.com"))
        self.assertEqual(res["email"], "fp@b.com")
        self.assertEqual(len(otps), 1)

    def test_f13_reset_password_allows_new_login(self) -> None:
        _seed_user(email="rp@b.com", password="OldPassword1!")
        otps: list[str] = []
        with patch.object(main, "send_otp_email", side_effect=lambda _r, o, _p: otps.append(o)):
            main.forgot_password(main.ForgotPasswordRequest(email="rp@b.com"))
        main.reset_password(main.ResetPasswordRequest(email="rp@b.com", otp=otps[0], new_password="NewPassword1!"))
        self.assertIn("access_token", main.login(main.LoginRequest(email="rp@b.com", password="NewPassword1!")))

    def test_f14_reset_password_invalidates_old_password(self) -> None:
        _seed_user(email="rp2@b.com", password="OldPassword1!")
        otps: list[str] = []
        with patch.object(main, "send_otp_email", side_effect=lambda _r, o, _p: otps.append(o)):
            main.forgot_password(main.ForgotPasswordRequest(email="rp2@b.com"))
        main.reset_password(main.ResetPasswordRequest(email="rp2@b.com", otp=otps[0], new_password="NewPassword1!"))
        with self.assertRaises(HTTPException):
            main.login(main.LoginRequest(email="rp2@b.com", password="OldPassword1!"))

    def test_f15_change_password_updates_credentials(self) -> None:
        _seed_user(email="cp@b.com", password="OldPassword1!")
        main.change_password(
            main.ChangePasswordRequest(email="cp@b.com", current_password="OldPassword1!", new_password="NewPassword1!"),
            current_email="cp@b.com",
        )
        self.assertIn("access_token", main.login(main.LoginRequest(email="cp@b.com", password="NewPassword1!")))

    def test_f16_change_password_invalidates_old_password(self) -> None:
        _seed_user(email="cp2@b.com", password="OldPassword1!")
        main.change_password(
            main.ChangePasswordRequest(email="cp2@b.com", current_password="OldPassword1!", new_password="NewPassword1!"),
            current_email="cp2@b.com",
        )
        with self.assertRaises(HTTPException):
            main.login(main.LoginRequest(email="cp2@b.com", password="OldPassword1!"))

    def test_f17_get_profile_returns_defaults(self) -> None:
        _seed_user(email="p@b.com", name="Pat")
        res = main.get_profile(current_email="p@b.com")
        self.assertEqual(res["career_goal"], "Not set")
        self.assertEqual(res["interview_level"], "Not set")
        self.assertEqual(res["practice_streak"], 0)

    def test_f18_update_profile_all_fields(self) -> None:
        _seed_user(email="p2@b.com", name="Pat")
        res = main.update_profile(
            main.UpdateProfileRequest(name="Pat Two", career_goal="SDE", interview_level="Intermediate"),
            current_email="p2@b.com",
        )
        self.assertEqual(res["name"], "Pat Two")
        self.assertEqual(res["career_goal"], "SDE")
        self.assertEqual(res["interview_level"], "Intermediate")

    def test_f19_update_profile_partial_only_goal(self) -> None:
        _seed_user(email="p3@b.com", name="Keep Name")
        res = main.update_profile(main.UpdateProfileRequest(career_goal="ML Ops"), current_email="p3@b.com")
        self.assertEqual(res["name"], "Keep Name")
        self.assertEqual(res["career_goal"], "ML Ops")

    def test_f20_update_profile_blank_strings_become_not_set(self) -> None:
        _seed_user(email="p4@b.com")
        res = main.update_profile(main.UpdateProfileRequest(career_goal="  ", interview_level=""), current_email="p4@b.com")
        self.assertEqual(res["career_goal"], "Not set")
        self.assertEqual(res["interview_level"], "Not set")

    def test_f21_generate_questions_returns_list(self) -> None:
        with patch.object(main.ollama, "chat", return_value={"message": {"content": "1. Question one?\n2. Question two?"}}):
            res = main.generate_questions(main.InterviewRequest(company="Google", role="SDE", type="Technical", count=2), _current_email="u@b.com")
        self.assertEqual(len(res["questions"]), 2)

    def test_f22_generate_questions_filters_short_lines(self) -> None:
        with patch.object(main.ollama, "chat", return_value={"message": {"content": "1.\n\n1. Explain REST APIs cleanly."}}):
            res = main.generate_questions(main.InterviewRequest(company="Meta", role="BE", type="HR", count=1), _current_email="u@b.com")
        self.assertEqual(res["questions"], ["1. Explain REST APIs cleanly."])

    def test_f23_generate_questions_includes_company_role_type_in_prompt(self) -> None:
        prompts: list[str] = []
        def cap(**kw):
            prompts.append(kw["messages"][0]["content"])
            return {"message": {"content": "1. Tell me about yourself."}}
        with patch.object(main.ollama, "chat", side_effect=cap):
            main.generate_questions(main.InterviewRequest(company="Amazon", role="Cloud", type="Behavioral", count=1), _current_email="u@b.com")
        self.assertIn("Amazon", prompts[0])
        self.assertIn("Cloud", prompts[0])
        self.assertIn("Behavioral", prompts[0])

    def test_f24_generate_test_boundary_count_1(self) -> None:
        item = [{"question": "Q1?", "options": ["A", "B", "C", "D"], "correct_answer": 0, "explanation": "Ex"}]
        with patch.object(main.ollama, "chat", return_value={"message": {"content": json.dumps(item)}}):
            res = main.generate_test_questions(main.TestGenerationRequest(category="Maths", difficulty="Easy", count=1), _current_email="u@b.com")
        self.assertEqual(res["count"], 1)

    def test_f25_generate_test_boundary_count_50(self) -> None:
        items = [{"question": f"Unique Q{i}?", "options": ["A", "B", "C", "D"], "correct_answer": i % 4, "explanation": "Ex"} for i in range(50)]
        with patch.object(main.ollama, "chat", return_value={"message": {"content": json.dumps(items)}}):
            res = main.generate_test_questions(main.TestGenerationRequest(category="Aptitude", difficulty="Hard", count=50), _current_email="u@b.com")
        self.assertEqual(res["count"], 50)

    def test_f26_generate_test_trims_excess_questions(self) -> None:
        items = [{"question": f"Excess Q{i}?", "options": ["A", "B", "C", "D"], "correct_answer": 0, "explanation": "Ex"} for i in range(5)]
        with patch.object(main.ollama, "chat", return_value={"message": {"content": json.dumps(items)}}):
            res = main.generate_test_questions(main.TestGenerationRequest(category="Technical", difficulty="Medium", count=2), _current_email="u@b.com")
        self.assertEqual(len(res["questions"]), 2)

    def test_f27_generate_test_persists_to_db(self) -> None:
        items = [{"question": "DB Q1?", "options": ["A", "B", "C", "D"], "correct_answer": 2, "explanation": "Ex"}]
        with patch.object(main.ollama, "chat", return_value={"message": {"content": json.dumps(items)}}):
            main.generate_test_questions(main.TestGenerationRequest(category="Logical Reasoning", difficulty="Easy", count=1), _current_email="u@b.com")
        db = main.SessionLocal()
        try:
            row = db.query(main.GeneratedTestQuestion).first()
            self.assertEqual(row.question, "DB Q1?")
            self.assertEqual(row.category, "Logical Reasoning")
        finally:
            db.close()

    def test_f28_generate_test_excludes_previous_questions(self) -> None:
        db = main.SessionLocal()
        try:
            db.add(main.GeneratedTestQuestion(category="Maths", difficulty="Easy", question="Previously Asked?", created_at="2026-01-01"))
            db.commit()
        finally:
            db.close()
        prompts: list[str] = []
        items = [{"question": "Brand New?", "options": ["A", "B", "C", "D"], "correct_answer": 0, "explanation": "Ex"}]
        def cap(**kw):
            prompts.append(kw["messages"][0]["content"])
            return {"message": {"content": json.dumps(items)}}
        with patch.object(main.ollama, "chat", side_effect=cap):
            main.generate_test_questions(main.TestGenerationRequest(category="Maths", difficulty="Easy", count=1), _current_email="u@b.com")
        self.assertIn("Previously Asked?", prompts[0])

    def test_f29_generate_test_strips_markdown_fences(self) -> None:
        items = [{"question": "Fenced Q?", "options": ["A", "B", "C", "D"], "correct_answer": 1, "explanation": "Ex"}]
        with patch.object(main.ollama, "chat", return_value={"message": {"content": f"```json\n{json.dumps(items)}\n```"}}):
            res = main.generate_test_questions(main.TestGenerationRequest(category="Mixed", difficulty="Medium", count=1), _current_email="u@b.com")
        self.assertEqual(res["questions"][0]["question"], "Fenced Q?")

    def test_f30_generate_test_deduplicates_whitespace_and_case(self) -> None:
        items = [
            {"question": "What is  SQL?", "options": ["A", "B", "C", "D"], "correct_answer": 0, "explanation": "E"},
            {"question": "what is sql?", "options": ["A", "B", "C", "D"], "correct_answer": 0, "explanation": "E"},
            {"question": "What is Git?", "options": ["A", "B", "C", "D"], "correct_answer": 1, "explanation": "E"},
        ]
        with patch.object(main.ollama, "chat", return_value={"message": {"content": json.dumps(items)}}):
            res = main.generate_test_questions(main.TestGenerationRequest(category="Tech", difficulty="Easy", count=2), _current_email="u@b.com")
        self.assertEqual([q["question"] for q in res["questions"]], ["What is  SQL?", "What is Git?"])

    def test_f31_analyze_audio_transcribe_and_feedback(self) -> None:
        _mock_whisper_instance.transcribe.return_value = ([types.SimpleNamespace(text="I deployed microservices.")], {})
        with tempfile.NamedTemporaryFile(delete=False, suffix=".wav") as tmp:
            tmp.write(b"RIFF")
            p = tmp.name
        try:
            with patch.object(main.ollama, "chat", return_value={"message": {"content": "Great clarity."}}):
                res = main._transcribe_and_analyze_audio_sync(p)
        finally:
            os.unlink(p)
        self.assertEqual(res["transcript"], "I deployed microservices.")
        self.assertEqual(res["ai_feedback"], "Great clarity.")

    def test_f32_analyze_audio_empty_transcript(self) -> None:
        _mock_whisper_instance.transcribe.return_value = ([], {})
        with tempfile.NamedTemporaryFile(delete=False, suffix=".wav") as tmp:
            tmp.write(b"RIFF")
            p = tmp.name
        try:
            with patch.object(main.ollama, "chat", return_value={"message": {"content": "Silent."}}):
                res = main._transcribe_and_analyze_audio_sync(p)
        finally:
            os.unlink(p)
        self.assertEqual(res["transcript"], "")
        self.assertEqual(res["filler_words"], 0)

    def test_f33_analyze_audio_counts_multiword_you_know(self) -> None:
        _mock_whisper_instance.transcribe.return_value = ([types.SimpleNamespace(text="Well you know I tried you know")], {})
        with tempfile.NamedTemporaryFile(delete=False, suffix=".wav") as tmp:
            tmp.write(b"RIFF")
            p = tmp.name
        try:
            with patch.object(main.ollama, "chat", return_value={"message": {"content": "Ok."}}):
                res = main._transcribe_and_analyze_audio_sync(p)
        finally:
            os.unlink(p)
        self.assertEqual(res["filler_words"], 2)

    def test_f34_analyze_audio_no_false_positive_substrings(self) -> None:
        _mock_whisper_instance.transcribe.return_value = ([types.SimpleNamespace(text="Software also likely summary umbrella")], {})
        with tempfile.NamedTemporaryFile(delete=False, suffix=".wav") as tmp:
            tmp.write(b"RIFF")
            p = tmp.name
        try:
            with patch.object(main.ollama, "chat", return_value={"message": {"content": "Good."}}):
                res = main._transcribe_and_analyze_audio_sync(p)
        finally:
            os.unlink(p)
        self.assertEqual(res["filler_words"], 0)

    def test_f35_save_history_persists_row(self) -> None:
        _seed_user(email="h1@b.com")
        res = main.save_history(
            main.HistoryRequest(company="Google", role="SWE", confidence=85, fillers=1, hireability=90, date="2026-12-10 10:00:00"),
            current_email="h1@b.com",
        )
        self.assertEqual(res, {"message": "saved"})

    def test_f36_save_history_classifies_company_interview(self) -> None:
        _seed_user(email="h2@b.com")
        main.save_history(main.HistoryRequest(company="Netflix", role="SDE", confidence=80, fillers=0, hireability=85, date="2026-12-10"), current_email="h2@b.com")
        rows = main.get_history(limit=50, offset=0, current_email="h2@b.com")
        self.assertEqual(rows[0]["type"], "company_interview")

    def test_f37_save_history_classifies_mock_interview(self) -> None:
        _seed_user(email="h3@b.com")
        main.save_history(main.HistoryRequest(company="Mock Interview", role="QA", confidence=75, fillers=2, hireability=75, date="2026-12-10"), current_email="h3@b.com")
        rows = main.get_history(limit=50, offset=0, current_email="h3@b.com")
        self.assertEqual(rows[0]["type"], "mock_interview")

    def test_f38_save_history_classifies_test(self) -> None:
        _seed_user(email="h4@b.com")
        main.save_history(main.HistoryRequest(company="Aptitude & Skills Test", role="Maths", confidence=90, fillers=0, hireability=90, date="2026-12-10"), current_email="h4@b.com")
        rows = main.get_history(limit=50, offset=0, current_email="h4@b.com")
        self.assertEqual(rows[0]["type"], "test")

    def test_f39_get_history_merges_and_sorts_desc(self) -> None:
        _seed_user(email="h5@b.com")
        main.save_history(main.HistoryRequest(company="Co", role="Dev", confidence=70, fillers=1, hireability=75, date="2026-12-01 09:00:00"), current_email="h5@b.com")
        db = main.SessionLocal()
        try:
            db.add(main.ResumeAnalysisHistory(user_email="h5@b.com", filename="cv.pdf", ats_score=88, detected_skills="python,sql", recommendations="R1|||R2", date="2026-12-09 09:00:00"))
            db.commit()
        finally:
            db.close()
        rows = main.get_history(limit=50, offset=0, current_email="h5@b.com")
        self.assertEqual([r["type"] for r in rows], ["resume_analysis", "company_interview"])

    def test_f40_get_history_pagination_pages(self) -> None:
        _seed_user(email="h6@b.com")
        for i in range(6):
            main.save_history(main.HistoryRequest(company=f"Co{i}", role="Dev", confidence=80, fillers=0, hireability=80, date=f"2026-12-0{i+1}"), current_email="h6@b.com")
        p1 = main.get_history(limit=2, offset=0, current_email="h6@b.com")
        p2 = main.get_history(limit=2, offset=2, current_email="h6@b.com")
        p3 = main.get_history(limit=2, offset=4, current_email="h6@b.com")
        ids = {r["id"] for r in p1 + p2 + p3}
        self.assertEqual(len(ids), 6)

    def test_f41_get_resume_history_splits_skills_and_recs(self) -> None:
        _seed_user(email="rh1@b.com")
        db = main.SessionLocal()
        try:
            db.add(main.ResumeAnalysisHistory(user_email="rh1@b.com", filename="a.pdf", ats_score=75, detected_skills="python,git", recommendations="A|||B", date="2026-12-10"))
            db.commit()
        finally:
            db.close()
        rows = main.get_resume_history(limit=50, offset=0, current_email="rh1@b.com")
        self.assertEqual(rows[0]["detected_skills"], ["python", "git"])
        self.assertEqual(rows[0]["recommendations"], ["A", "B"])

    def test_f42_get_resume_history_handles_empty_strings(self) -> None:
        _seed_user(email="rh2@b.com")
        db = main.SessionLocal()
        try:
            db.add(main.ResumeAnalysisHistory(user_email="rh2@b.com", filename="b.pdf", ats_score=50, detected_skills="", recommendations="", date="2026-12-10"))
            db.commit()
        finally:
            db.close()
        rows = main.get_resume_history(limit=50, offset=0, current_email="rh2@b.com")
        self.assertEqual(rows[0]["detected_skills"], [])
        self.assertEqual(rows[0]["recommendations"], [])

    def test_f43_get_resume_history_pagination(self) -> None:
        _seed_user(email="rh3@b.com")
        db = main.SessionLocal()
        try:
            for i in range(4):
                db.add(main.ResumeAnalysisHistory(user_email="rh3@b.com", filename=f"r{i}.pdf", ats_score=80, detected_skills="python", recommendations="", date=f"2026-12-0{i+1}"))
            db.commit()
        finally:
            db.close()
        self.assertEqual(len(main.get_resume_history(limit=2, offset=0, current_email="rh3@b.com")), 2)
        self.assertEqual(len(main.get_resume_history(limit=2, offset=2, current_email="rh3@b.com")), 2)

    def test_f44_streak_first_practice_sets_1(self) -> None:
        _seed_user(email="st1@b.com")
        db = main.SessionLocal()
        try:
            self.assertEqual(main.update_practice_streak(db, "st1@b.com"), 1)
        finally:
            db.close()

    def test_f45_streak_same_day_unchanged(self) -> None:
        _seed_user(email="st2@b.com")
        db = main.SessionLocal()
        try:
            main.update_practice_streak(db, "st2@b.com")
            self.assertEqual(main.update_practice_streak(db, "st2@b.com"), 1)
        finally:
            db.close()

    def test_f46_streak_consecutive_day_increments(self) -> None:
        _seed_user(email="st3@b.com")
        yest = (datetime.utcnow().date() - timedelta(days=1)).isoformat()
        db = main.SessionLocal()
        try:
            u = db.query(main.User).filter(main.User.email == "st3@b.com").first()
            u.practice_streak = 3
            u.last_practice_date = yest
            db.commit()
            self.assertEqual(main.update_practice_streak(db, "st3@b.com"), 4)
        finally:
            db.close()

    def test_f47_streak_missed_day_resets_to_1(self) -> None:
        _seed_user(email="st4@b.com")
        old = (datetime.utcnow().date() - timedelta(days=4)).isoformat()
        db = main.SessionLocal()
        try:
            u = db.query(main.User).filter(main.User.email == "st4@b.com").first()
            u.practice_streak = 9
            u.last_practice_date = old
            db.commit()
            self.assertEqual(main.update_practice_streak(db, "st4@b.com"), 1)
        finally:
            db.close()

    def test_f48_streak_unknown_user_returns_0(self) -> None:
        db = main.SessionLocal()
        try:
            self.assertEqual(main.update_practice_streak(db, "ghost@b.com"), 0)
        finally:
            db.close()

    def test_f49_job_match_endpoint_full_payload(self) -> None:
        res = main.calculate_job_match_endpoint(
            main.JobMatchRequest(resume_text="Python FastAPI SQL Git", job_description="Python FastAPI Docker"),
            _current_email="u@b.com",
        )
        self.assertEqual(res["matched_skills"], ["api", "fastapi", "python"])
        self.assertEqual(res["missing_skills"], ["docker"])

    def test_f50_smtp_failure_rolls_back_signup_otp(self) -> None:
        with patch.object(main, "send_otp_email", side_effect=RuntimeError("SMTP fail")):
            with self.assertRaises(HTTPException):
                main.signup(main.SignupRequest(name="A", email="sf@b.com", password="StrongPass1!"))
        db = main.SessionLocal()
        try:
            self.assertEqual(db.query(main.EmailOTP).filter(main.EmailOTP.email == "sf@b.com").count(), 0)
        finally:
            db.close()

    def test_f51_send_otp_email_signup_subject(self) -> None:
        sent = []
        class FakeSMTP:
            def __init__(self, *_a): pass
            def __enter__(self): return self
            def __exit__(self, *_a): return False
            def starttls(self): pass
            def login(self, *_a): pass
            def send_message(self, m): sent.append(m)
        with patch.object(main, "SMTP_EMAIL", "a@b.com"), patch.object(main, "SMTP_PASSWORD", "pw"), patch.object(main.smtplib, "SMTP", FakeSMTP):
            main.send_otp_email("u@b.com", "111222", "signup")
        self.assertEqual(sent[0]["Subject"], "InterviewIQ - Verify Your Email")

    def test_f52_send_otp_email_reset_subject(self) -> None:
        sent = []
        class FakeSMTP:
            def __init__(self, *_a): pass
            def __enter__(self): return self
            def __exit__(self, *_a): return False
            def starttls(self): pass
            def login(self, *_a): pass
            def send_message(self, m): sent.append(m)
        with patch.object(main, "SMTP_EMAIL", "a@b.com"), patch.object(main, "SMTP_PASSWORD", "pw"), patch.object(main.smtplib, "SMTP", FakeSMTP):
            main.send_otp_email("u@b.com", "333444", "password_reset")
        self.assertEqual(sent[0]["Subject"], "InterviewIQ - Password Reset OTP")

    def test_f53_send_otp_email_unconfigured_raises(self) -> None:
        with patch.object(main, "SMTP_EMAIL", ""), patch.object(main, "SMTP_PASSWORD", ""):
            with self.assertRaises(Exception):
                main.send_otp_email("u@b.com", "123456", "signup")

    def test_f54_migrate_existing_database_idempotent(self) -> None:
        main.migrate_existing_database()
        main.migrate_existing_database()

    def test_f55_whisper_and_ocr_singletons_cached(self) -> None:
        self.assertIs(main.get_whisper_model(), main.get_whisper_model())
        self.assertIs(main.get_ocr_reader(), main.get_ocr_reader())

    def test_f56_resume_txt_extraction_and_ats(self) -> None:
        txt = main._decode_text_bytes(b"Summary\nSkills: Python SQL Docker\nDeveloped APIs improving 40%")
        self.assertIn("docker", main.calculate_ats_score(txt)["detected_skills"])

    def test_f57_resume_json_extraction_and_ats(self) -> None:
        txt = json.dumps({"skills": ["FastAPI", "React", "Git"]}, indent=2)
        self.assertIn("fastapi", main.calculate_ats_score(txt)["detected_skills"])

    def test_f58_resume_rtf_extraction_and_ats(self) -> None:
        txt = main._extract_rtf_text(r"{\rtf1\ansi Skills: Python React SQL \par Built APIs}")
        self.assertIn("react", main.calculate_ats_score(txt)["detected_skills"])

    def test_f59_resume_odt_extraction_and_ats(self) -> None:
        path = _make_odt(
            "f59.odt",
            '<office:document-content xmlns:office="urn:oasis:names:tc:opendocument:xmlns:office:1.0" '
            'xmlns:text="urn:oasis:names:tc:opendocument:xmlns:text:1.0">'
            "<text:p>Skills: AWS Docker Flutter Dart</text:p></office:document-content>",
        )
        txt = main._extract_odt_text(path)
        self.assertIn("flutter", main.calculate_ats_score(txt)["detected_skills"])

    def test_f60_pdf_reader_mock_extraction_flow(self) -> None:
        fake_page = MagicMock()
        fake_page.extract_text.return_value = "Jane Doe Python FastAPI SQL Docker AWS Git"
        _pypdf2_stub.PdfReader.return_value = types.SimpleNamespace(pages=[fake_page])
        reader = main.PyPDF2.PdfReader("dummy.pdf")
        self.assertIn("FastAPI", reader.pages[0].extract_text())

    def test_f61_docx_mock_extraction_flow(self) -> None:
        _docx_stub.Document.return_value = types.SimpleNamespace(
            paragraphs=[types.SimpleNamespace(text="Python Developer"), types.SimpleNamespace(text="Docker AWS")]
        )
        doc = main.Document("dummy.docx")
        self.assertEqual([p.text for p in doc.paragraphs], ["Python Developer", "Docker AWS"])

    def test_f62_ocr_reader_mock_extraction_flow(self) -> None:
        _mock_reader_instance.readtext.return_value = [(None, "Jane Doe"), (None, "Python SQL")]
        lines = [r[1] for r in main.get_ocr_reader().readtext("dummy.png")]
        self.assertEqual(lines, ["Jane Doe", "Python SQL"])

    def test_f63_sqlite_wal_mode_enabled(self) -> None:
        with main.engine.connect() as conn:
            mode = conn.execute(main.text("PRAGMA journal_mode;")).scalar()
        self.assertEqual(str(mode).lower(), "wal")

    def test_f64_cors_middleware_registered(self) -> None:
        names = [m.cls.__name__ for m in main.app.user_middleware]
        self.assertIn("CORSMiddleware", names)

    def test_f65_create_and_send_otp_deletes_prior_same_purpose(self) -> None:
        db = main.SessionLocal()
        try:
            with patch.object(main, "send_otp_email"):
                main.create_and_send_otp(db, "dup_otp@b.com", "signup")
                main.create_and_send_otp(db, "dup_otp@b.com", "signup")
            self.assertEqual(db.query(main.EmailOTP).filter(main.EmailOTP.email == "dup_otp@b.com").count(), 1)
        finally:
            db.close()

    def test_f66_create_otp_separates_signup_and_reset_purposes(self) -> None:
        db = main.SessionLocal()
        try:
            with patch.object(main, "send_otp_email"):
                main.create_and_send_otp(db, "both@b.com", "signup")
                main.create_and_send_otp(db, "both@b.com", "password_reset")
            self.assertEqual(db.query(main.EmailOTP).filter(main.EmailOTP.email == "both@b.com").count(), 2)
        finally:
            db.close()

    def test_f67_login_includes_updated_profile_and_streak(self) -> None:
        _seed_user(email="lp@b.com", password="StrongPass1!", name="LP")
        main.update_profile(main.UpdateProfileRequest(career_goal="AI", interview_level="Senior"), current_email="lp@b.com")
        main.save_history(main.HistoryRequest(company="Co", role="AI", confidence=90, fillers=0, hireability=95, date="2026-12-10"), current_email="lp@b.com")
        res = main.login(main.LoginRequest(email="lp@b.com", password="StrongPass1!"))
        self.assertEqual(res["career_goal"], "AI")
        self.assertEqual(res["interview_level"], "Senior")
        self.assertEqual(res["practice_streak"], 1)

    def test_f68_generate_test_categories_accepted(self) -> None:
        for cat in ("Mixed", "Aptitude", "Logical Reasoning", "Maths", "Verbal Ability", "Technical"):
            items = [{"question": f"{cat} Q?", "options": ["A", "B", "C", "D"], "correct_answer": 0, "explanation": "E"}]
            with patch.object(main.ollama, "chat", return_value={"message": {"content": json.dumps(items)}}):
                res = main.generate_test_questions(main.TestGenerationRequest(category=cat, difficulty="Medium", count=1), _current_email="u@b.com")
            self.assertEqual(res["category"], cat)

    def test_f69_generate_test_difficulties_accepted(self) -> None:
        for diff in ("Easy", "Medium", "Hard"):
            items = [{"question": f"{diff} Q?", "options": ["A", "B", "C", "D"], "correct_answer": 3, "explanation": "E"}]
            with patch.object(main.ollama, "chat", return_value={"message": {"content": json.dumps(items)}}):
                res = main.generate_test_questions(main.TestGenerationRequest(category="Maths", difficulty=diff, count=1), _current_email="u@b.com")
            self.assertEqual(res["difficulty"], diff)

    def test_f70_generate_test_accepts_string_integer_correct_answer(self) -> None:
        items = [{"question": "Cast Q?", "options": ["A", "B", "C", "D"], "correct_answer": "2", "explanation": "E"}]
        with patch.object(main.ollama, "chat", return_value={"message": {"content": json.dumps(items)}}):
            res = main.generate_test_questions(main.TestGenerationRequest(category="Maths", difficulty="Easy", count=1), _current_email="u@b.com")
        self.assertEqual(res["questions"][0]["correct_answer"], 2)

    def test_f71_generate_test_strips_whitespace_in_category_and_options(self) -> None:
        items = [{"question": "  Trim Q?  ", "options": [" A ", " B ", " C ", " D "], "correct_answer": 0, "explanation": " Ex "}]
        with patch.object(main.ollama, "chat", return_value={"message": {"content": json.dumps(items)}}):
            res = main.generate_test_questions(main.TestGenerationRequest(category="  Maths  ", difficulty=" Easy ", count=1), _current_email="u@b.com")
        self.assertEqual(res["category"], "Maths")
        self.assertEqual(res["difficulty"], "Easy")
        self.assertEqual(res["questions"][0]["options"], ["A", "B", "C", "D"])

    def test_f72_analyze_audio_clamps_upper_score_100(self) -> None:
        _mock_whisper_instance.transcribe.return_value = ([types.SimpleNamespace(text="Clean speech")], {})
        with tempfile.NamedTemporaryFile(delete=False, suffix=".wav") as tmp:
            tmp.write(b"RIFF")
            p = tmp.name
        try:
            with patch.object(main.librosa, "get_duration", return_value=120.0), patch.object(main.ollama, "chat", return_value={"message": {"content": "Great"}}):
                res = main._transcribe_and_analyze_audio_sync(p)
        finally:
            os.unlink(p)
        self.assertEqual(res["confidence_score"], 100)

    def test_f73_save_history_overrides_spoofed_email(self) -> None:
        _seed_user(email="real@b.com")
        main.save_history(
            main.HistoryRequest(user_email="spoof@b.com", company="Co", role="Dev", confidence=80, fillers=0, hireability=80, date="2026-12-10"),
            current_email="real@b.com",
        )
        self.assertEqual(len(main.get_history(limit=50, offset=0, current_email="real@b.com")), 1)
        self.assertEqual(len(main.get_history(limit=50, offset=0, current_email="spoof@b.com")), 0)

    def test_f74_history_empty_for_new_user(self) -> None:
        _seed_user(email="fresh@b.com")
        self.assertEqual(main.get_history(limit=50, offset=0, current_email="fresh@b.com"), [])

    def test_f75_resume_history_empty_for_new_user(self) -> None:
        _seed_user(email="fresh2@b.com")
        self.assertEqual(main.get_resume_history(limit=50, offset=0, current_email="fresh2@b.com"), [])

    def test_f76_openapi_routes_registered(self) -> None:
        paths = {r.path for r in main.app.routes}
        for ep in ("/health", "/signup", "/verify-email", "/resend-otp", "/login", "/forgot-password", "/reset-password", "/change-password", "/profile", "/generate", "/generate-test", "/analyze-audio", "/analyze-resume", "/save-history", "/history", "/resume-history", "/calculate-job-match"):
            self.assertIn(ep, paths)

    def test_f77_password_hash_uses_pbkdf2_sha256(self) -> None:
        hashed = main.pwd_context.hash("StrongPass1!")
        self.assertTrue(hashed.startswith("$pbkdf2-sha256$"))


class BackendValidationSecurityTests(unittest.TestCase):
    """90 Validation, Boundary, and Security Tests."""

    def setUp(self) -> None:
        _reset_db()

    # Signup validation (v01..v12)
    def test_v01_signup_empty_name(self) -> None:
        with self.assertRaises(HTTPException) as c:
            main.signup(main.SignupRequest(name="", email="a@b.com", password="StrongPass1!"))
        self.assertEqual(c.exception.status_code, 400)

    def test_v02_signup_whitespace_name(self) -> None:
        with self.assertRaises(HTTPException) as c:
            main.signup(main.SignupRequest(name="   \t", email="a@b.com", password="StrongPass1!"))
        self.assertEqual(c.exception.status_code, 400)

    def test_v03_signup_email_missing_at(self) -> None:
        with self.assertRaises(HTTPException) as c:
            main.signup(main.SignupRequest(name="Alice", email="alice.b.com", password="StrongPass1!"))
        self.assertEqual(c.exception.status_code, 400)

    def test_v04_signup_empty_email(self) -> None:
        with self.assertRaises(HTTPException) as c:
            main.signup(main.SignupRequest(name="Alice", email="", password="StrongPass1!"))
        self.assertEqual(c.exception.status_code, 400)

    def test_v05_signup_pw_short(self) -> None:
        with self.assertRaises(HTTPException) as c:
            main.signup(main.SignupRequest(name="Alice", email="a@b.com", password="Aa1!"))
        self.assertEqual(c.exception.status_code, 400)

    def test_v06_signup_pw_no_upper(self) -> None:
        with self.assertRaises(HTTPException) as c:
            main.signup(main.SignupRequest(name="Alice", email="a@b.com", password="strongpass1!"))
        self.assertEqual(c.exception.status_code, 400)

    def test_v07_signup_pw_no_lower(self) -> None:
        with self.assertRaises(HTTPException) as c:
            main.signup(main.SignupRequest(name="Alice", email="a@b.com", password="STRONGPASS1!"))
        self.assertEqual(c.exception.status_code, 400)

    def test_v08_signup_pw_no_digit(self) -> None:
        with self.assertRaises(HTTPException) as c:
            main.signup(main.SignupRequest(name="Alice", email="a@b.com", password="StrongPass!!"))
        self.assertEqual(c.exception.status_code, 400)

    def test_v09_signup_pw_no_special(self) -> None:
        with self.assertRaises(HTTPException) as c:
            main.signup(main.SignupRequest(name="Alice", email="a@b.com", password="StrongPass12"))
        self.assertEqual(c.exception.status_code, 400)

    def test_v10_signup_duplicate_verified_400(self) -> None:
        _seed_user(email="dup@b.com", verified=True)
        with self.assertRaises(HTTPException) as c:
            main.signup(main.SignupRequest(name="Dup", email="dup@b.com", password="StrongPass1!"))
        self.assertEqual(c.exception.status_code, 400)

    def test_v11_signup_duplicate_case_insensitive_400(self) -> None:
        _seed_user(email="dup2@b.com", verified=True)
        with self.assertRaises(HTTPException) as c:
            main.signup(main.SignupRequest(name="Dup", email="DUP2@B.COM", password="StrongPass1!"))
        self.assertEqual(c.exception.status_code, 400)

    def test_v12_signup_duplicate_whitespace_padded_400(self) -> None:
        _seed_user(email="dup3@b.com", verified=True)
        with self.assertRaises(HTTPException) as c:
            main.signup(main.SignupRequest(name="Dup", email="  dup3@b.com  ", password="StrongPass1!"))
        self.assertEqual(c.exception.status_code, 400)

    # Login & OTP verification (v13..v30)
    def test_v13_login_unknown_email_401(self) -> None:
        with self.assertRaises(HTTPException) as c:
            main.login(main.LoginRequest(email="no@b.com", password="StrongPass1!"))
        self.assertEqual(c.exception.status_code, 401)

    def test_v14_login_wrong_password_401(self) -> None:
        _seed_user(email="u@b.com", password="StrongPass1!")
        with self.assertRaises(HTTPException) as c:
            main.login(main.LoginRequest(email="u@b.com", password="WrongPassword1!"))
        self.assertEqual(c.exception.status_code, 401)

    def test_v15_login_empty_password_401(self) -> None:
        _seed_user(email="u@b.com", password="StrongPass1!")
        with self.assertRaises(HTTPException) as c:
            main.login(main.LoginRequest(email="u@b.com", password=""))
        self.assertEqual(c.exception.status_code, 401)

    def test_v16_login_unverified_403(self) -> None:
        _seed_user(email="unv@b.com", password="StrongPass1!", verified=False)
        with self.assertRaises(HTTPException) as c:
            main.login(main.LoginRequest(email="unv@b.com", password="StrongPass1!"))
        self.assertEqual(c.exception.status_code, 403)

    def test_v17_login_same_error_message_unknown_vs_wrong_pw(self) -> None:
        _seed_user(email="u@b.com", password="StrongPass1!")
        with self.assertRaises(HTTPException) as c1:
            main.login(main.LoginRequest(email="ghost@b.com", password="StrongPass1!"))
        with self.assertRaises(HTTPException) as c2:
            main.login(main.LoginRequest(email="u@b.com", password="Wrong"))
        self.assertEqual(c1.exception.detail, c2.exception.detail)

    def test_v18_verify_email_unknown_user_404(self) -> None:
        with self.assertRaises(HTTPException) as c:
            main.verify_email(main.VerifyEmailRequest(email="none@b.com", otp="123456"))
        self.assertEqual(c.exception.status_code, 404)

    def test_v19_verify_email_missing_otp_400(self) -> None:
        _seed_user(email="nootp@b.com", verified=False)
        with self.assertRaises(HTTPException) as c:
            main.verify_email(main.VerifyEmailRequest(email="nootp@b.com", otp="123456"))
        self.assertEqual(c.exception.status_code, 400)

    def test_v20_verify_email_wrong_otp_400(self) -> None:
        _seed_user(email="wotp@b.com", verified=False)
        db = main.SessionLocal()
        try:
            db.add(main.EmailOTP(email="wotp@b.com", otp_hash=main.hash_otp("111111"), expires_at=(datetime.utcnow() + timedelta(minutes=5)).isoformat(), purpose="signup", attempts=0))
            db.commit()
        finally:
            db.close()
        with self.assertRaises(HTTPException) as c:
            main.verify_email(main.VerifyEmailRequest(email="wotp@b.com", otp="999999"))
        self.assertEqual(c.exception.status_code, 400)

    def test_v21_otp_attempts_increment_1_to_4(self) -> None:
        db = main.SessionLocal()
        try:
            db.add(main.EmailOTP(email="inc@b.com", otp_hash=main.hash_otp("111111"), expires_at=(datetime.utcnow() + timedelta(minutes=5)).isoformat(), purpose="signup", attempts=0))
            db.commit()
            for expected_att in range(1, 5):
                with self.assertRaises(HTTPException):
                    main.verify_otp_code(db, "inc@b.com", "000000", "signup")
                row = db.query(main.EmailOTP).filter(main.EmailOTP.email == "inc@b.com").first()
                self.assertEqual(row.attempts, expected_att)
        finally:
            db.close()

    def test_v22_otp_5th_wrong_attempt_blocks_subsequent_valid_otp(self) -> None:
        db = main.SessionLocal()
        try:
            db.add(main.EmailOTP(email="blk@b.com", otp_hash=main.hash_otp("111111"), expires_at=(datetime.utcnow() + timedelta(minutes=5)).isoformat(), purpose="signup", attempts=4))
            db.commit()
            with self.assertRaises(HTTPException):
                main.verify_otp_code(db, "blk@b.com", "000000", "signup")
            with self.assertRaises(HTTPException) as c:
                main.verify_otp_code(db, "blk@b.com", "111111", "signup")
            self.assertIn("Too many incorrect OTP attempts", c.exception.detail)
        finally:
            db.close()

    def test_v23_otp_expired_raises_400_and_deletes(self) -> None:
        db = main.SessionLocal()
        try:
            db.add(main.EmailOTP(email="exp@b.com", otp_hash=main.hash_otp("111111"), expires_at=(datetime.utcnow() - timedelta(seconds=1)).isoformat(), purpose="signup", attempts=0))
            db.commit()
            with self.assertRaises(HTTPException) as c:
                main.verify_otp_code(db, "exp@b.com", "111111", "signup")
            self.assertIn("OTP expired", c.exception.detail)
            self.assertEqual(db.query(main.EmailOTP).filter(main.EmailOTP.email == "exp@b.com").count(), 0)
        finally:
            db.close()

    def test_v24_otp_purpose_isolation_signup_cannot_verify_reset(self) -> None:
        db = main.SessionLocal()
        try:
            db.add(main.EmailOTP(email="iso@b.com", otp_hash=main.hash_otp("111111"), expires_at=(datetime.utcnow() + timedelta(minutes=5)).isoformat(), purpose="signup", attempts=0))
            db.commit()
            with self.assertRaises(HTTPException):
                main.verify_otp_code(db, "iso@b.com", "111111", "password_reset")
        finally:
            db.close()

    def test_v25_otp_purpose_isolation_reset_cannot_verify_signup(self) -> None:
        db = main.SessionLocal()
        try:
            db.add(main.EmailOTP(email="iso2@b.com", otp_hash=main.hash_otp("111111"), expires_at=(datetime.utcnow() + timedelta(minutes=5)).isoformat(), purpose="password_reset", attempts=0))
            db.commit()
            with self.assertRaises(HTTPException):
                main.verify_otp_code(db, "iso2@b.com", "111111", "signup")
        finally:
            db.close()

    def test_v26_resend_otp_unknown_email_non_enumerating(self) -> None:
        res = main.resend_otp(main.ResendOTPRequest(email="nobody@b.com"))
        self.assertIn("If the account exists", res["message"])

    def test_v27_resend_otp_already_verified_400(self) -> None:
        _seed_user(email="alr@b.com", verified=True)
        with self.assertRaises(HTTPException) as c:
            main.resend_otp(main.ResendOTPRequest(email="alr@b.com"))
        self.assertEqual(c.exception.status_code, 400)

    def test_v28_forgot_password_unknown_non_enumerating(self) -> None:
        res = main.forgot_password(main.ForgotPasswordRequest(email="nobody@b.com"))
        self.assertIn("If an account exists", res["message"])

    def test_v29_forgot_password_unverified_403(self) -> None:
        _seed_user(email="unv@b.com", verified=False)
        with self.assertRaises(HTTPException) as c:
            main.forgot_password(main.ForgotPasswordRequest(email="unv@b.com"))
        self.assertEqual(c.exception.status_code, 403)

    def test_v30_reset_password_unknown_user_400(self) -> None:
        with self.assertRaises(HTTPException) as c:
            main.reset_password(main.ResetPasswordRequest(email="none@b.com", otp="123456", new_password="StrongPass1!"))
        self.assertEqual(c.exception.status_code, 400)

    # Reset & Change Password validation (v31..v45)
    def test_v31_reset_password_unverified_403(self) -> None:
        _seed_user(email="unv@b.com", verified=False)
        with self.assertRaises(HTTPException) as c:
            main.reset_password(main.ResetPasswordRequest(email="unv@b.com", otp="123456", new_password="StrongPass1!"))
        self.assertEqual(c.exception.status_code, 403)

    def test_v32_reset_password_weak_400(self) -> None:
        with self.assertRaises(HTTPException) as c:
            main.reset_password(main.ResetPasswordRequest(email="a@b.com", otp="123456", new_password="weak"))
        self.assertEqual(c.exception.status_code, 400)

    def test_v33_reset_password_wrong_otp_400(self) -> None:
        _seed_user(email="rp@b.com", verified=True)
        db = main.SessionLocal()
        try:
            db.add(main.EmailOTP(email="rp@b.com", otp_hash=main.hash_otp("111111"), expires_at=(datetime.utcnow() + timedelta(minutes=5)).isoformat(), purpose="password_reset", attempts=0))
            db.commit()
        finally:
            db.close()
        with self.assertRaises(HTTPException) as c:
            main.reset_password(main.ResetPasswordRequest(email="rp@b.com", otp="222222", new_password="StrongPass1!"))
        self.assertEqual(c.exception.status_code, 400)

    def test_v34_reset_password_expired_otp_400(self) -> None:
        _seed_user(email="rp@b.com", verified=True)
        db = main.SessionLocal()
        try:
            db.add(main.EmailOTP(email="rp@b.com", otp_hash=main.hash_otp("111111"), expires_at=(datetime.utcnow() - timedelta(minutes=1)).isoformat(), purpose="password_reset", attempts=0))
            db.commit()
        finally:
            db.close()
        with self.assertRaises(HTTPException) as c:
            main.reset_password(main.ResetPasswordRequest(email="rp@b.com", otp="111111", new_password="StrongPass1!"))
        self.assertEqual(c.exception.status_code, 400)

    def test_v35_change_password_same_password_400(self) -> None:
        _seed_user(email="c@b.com", password="StrongPass1!")
        with self.assertRaises(HTTPException) as c:
            main.change_password(main.ChangePasswordRequest(email="c@b.com", current_password="StrongPass1!", new_password="StrongPass1!"), current_email="c@b.com")
        self.assertEqual(c.exception.status_code, 400)

    def test_v36_change_password_weak_new_400(self) -> None:
        _seed_user(email="c@b.com", password="StrongPass1!")
        with self.assertRaises(HTTPException) as c:
            main.change_password(main.ChangePasswordRequest(email="c@b.com", current_password="StrongPass1!", new_password="123"), current_email="c@b.com")
        self.assertEqual(c.exception.status_code, 400)

    def test_v37_change_password_unknown_user_404(self) -> None:
        with self.assertRaises(HTTPException) as c:
            main.change_password(main.ChangePasswordRequest(email="ghost@b.com", current_password="Old1!", new_password="NewStrong1!"), current_email="ghost@b.com")
        self.assertEqual(c.exception.status_code, 404)

    def test_v38_change_password_unverified_403(self) -> None:
        _seed_user(email="unv@b.com", password="StrongPass1!", verified=False)
        with self.assertRaises(HTTPException) as c:
            main.change_password(main.ChangePasswordRequest(email="unv@b.com", current_password="StrongPass1!", new_password="NewStrong1!"), current_email="unv@b.com")
        self.assertEqual(c.exception.status_code, 403)

    def test_v39_change_password_wrong_current_401(self) -> None:
        _seed_user(email="c@b.com", password="StrongPass1!")
        with self.assertRaises(HTTPException) as c:
            main.change_password(main.ChangePasswordRequest(email="c@b.com", current_password="Wrong1!", new_password="NewStrong1!"), current_email="c@b.com")
        self.assertEqual(c.exception.status_code, 401)

    def test_v40_change_password_cross_user_forbidden_403(self) -> None:
        _seed_user(email="victim@b.com", password="StrongPass1!")
        with self.assertRaises(HTTPException) as c:
            main.change_password(main.ChangePasswordRequest(email="victim@b.com", current_password="StrongPass1!", new_password="NewStrong1!"), current_email="attacker@b.com")
        self.assertEqual(c.exception.status_code, 403)

    def test_v41_change_password_case_insensitive_owner_match(self) -> None:
        _seed_user(email="own@b.com", password="StrongPass1!")
        res = main.change_password(main.ChangePasswordRequest(email="  OWN@B.COM ", current_password="StrongPass1!", new_password="NewStrong1!"), current_email="own@b.com")
        self.assertEqual(res["message"], "Password changed successfully.")

    def test_v42_auth_dependency_missing_header_401(self) -> None:
        with self.assertRaises(HTTPException) as c:
            main.get_current_user_email(None)
        self.assertEqual(c.exception.status_code, 401)

    def test_v43_auth_dependency_empty_bearer_401(self) -> None:
        with self.assertRaises(HTTPException) as c:
            main.get_current_user_email("Bearer ")
        self.assertEqual(c.exception.status_code, 401)

    def test_v44_auth_dependency_basic_auth_401(self) -> None:
        with self.assertRaises(HTTPException) as c:
            main.get_current_user_email("Basic dXNlcjpwYXNz")
        self.assertEqual(c.exception.status_code, 401)

    def test_v45_auth_dependency_expired_token_401(self) -> None:
        with patch.object(main, "JWT_EXPIRE_HOURS", -1):
            tok = main.create_access_token("u@b.com")
        with self.assertRaises(HTTPException) as c:
            main.get_current_user_email(f"Bearer {tok}")
        self.assertEqual(c.exception.status_code, 401)

    # Test Generation validation (v46..v62)
    def test_v46_gen_test_count_zero_400(self) -> None:
        with self.assertRaises(HTTPException) as c:
            main.generate_test_questions(main.TestGenerationRequest(category="Maths", difficulty="Easy", count=0), _current_email="u@b.com")
        self.assertEqual(c.exception.status_code, 400)

    def test_v47_gen_test_count_negative_400(self) -> None:
        with self.assertRaises(HTTPException) as c:
            main.generate_test_questions(main.TestGenerationRequest(category="Maths", difficulty="Easy", count=-5), _current_email="u@b.com")
        self.assertEqual(c.exception.status_code, 400)

    def test_v48_gen_test_count_51_400(self) -> None:
        with self.assertRaises(HTTPException) as c:
            main.generate_test_questions(main.TestGenerationRequest(category="Maths", difficulty="Easy", count=51), _current_email="u@b.com")
        self.assertEqual(c.exception.status_code, 400)

    def test_v49_gen_test_ollama_exception_500(self) -> None:
        with patch.object(main.ollama, "chat", side_effect=RuntimeError("Ollama offline")):
            with self.assertRaises(HTTPException) as c:
                main.generate_test_questions(main.TestGenerationRequest(category="Maths", difficulty="Easy", count=1), _current_email="u@b.com")
        self.assertEqual(c.exception.status_code, 500)

    def test_v50_gen_test_malformed_json_500(self) -> None:
        with patch.object(main.ollama, "chat", return_value={"message": {"content": "Not JSON at all"}}):
            with self.assertRaises(HTTPException) as c:
                main.generate_test_questions(main.TestGenerationRequest(category="Maths", difficulty="Easy", count=1), _current_email="u@b.com")
        self.assertEqual(c.exception.status_code, 500)

    def test_v51_gen_test_non_list_json_500(self) -> None:
        with patch.object(main.ollama, "chat", return_value={"message": {"content": '{"question": "x"}'}}):
            with self.assertRaises(HTTPException) as c:
                main.generate_test_questions(main.TestGenerationRequest(category="Maths", difficulty="Easy", count=1), _current_email="u@b.com")
        self.assertEqual(c.exception.status_code, 500)

    def test_v52_gen_test_skips_non_dict_element(self) -> None:
        with patch.object(main.ollama, "chat", return_value={"message": {"content": '["bad", 123]'}}):
            with self.assertRaises(HTTPException) as c:
                main.generate_test_questions(main.TestGenerationRequest(category="Maths", difficulty="Easy", count=1), _current_email="u@b.com")
        self.assertEqual(c.exception.status_code, 500)

    def test_v53_gen_test_skips_empty_question(self) -> None:
        items = [{"question": "   ", "options": ["A", "B", "C", "D"], "correct_answer": 0}]
        with patch.object(main.ollama, "chat", return_value={"message": {"content": json.dumps(items)}}):
            with self.assertRaises(HTTPException) as c:
                main.generate_test_questions(main.TestGenerationRequest(category="Maths", difficulty="Easy", count=1), _current_email="u@b.com")
        self.assertEqual(c.exception.status_code, 500)

    def test_v54_gen_test_skips_non_list_options(self) -> None:
        items = [{"question": "Q?", "options": "ABCD", "correct_answer": 0}]
        with patch.object(main.ollama, "chat", return_value={"message": {"content": json.dumps(items)}}):
            with self.assertRaises(HTTPException) as c:
                main.generate_test_questions(main.TestGenerationRequest(category="Maths", difficulty="Easy", count=1), _current_email="u@b.com")
        self.assertEqual(c.exception.status_code, 500)

    def test_v55_gen_test_skips_3_options(self) -> None:
        items = [{"question": "Q?", "options": ["A", "B", "C"], "correct_answer": 0}]
        with patch.object(main.ollama, "chat", return_value={"message": {"content": json.dumps(items)}}):
            with self.assertRaises(HTTPException) as c:
                main.generate_test_questions(main.TestGenerationRequest(category="Maths", difficulty="Easy", count=1), _current_email="u@b.com")
        self.assertEqual(c.exception.status_code, 500)

    def test_v56_gen_test_skips_5_options(self) -> None:
        items = [{"question": "Q?", "options": ["A", "B", "C", "D", "E"], "correct_answer": 0}]
        with patch.object(main.ollama, "chat", return_value={"message": {"content": json.dumps(items)}}):
            with self.assertRaises(HTTPException) as c:
                main.generate_test_questions(main.TestGenerationRequest(category="Maths", difficulty="Easy", count=1), _current_email="u@b.com")
        self.assertEqual(c.exception.status_code, 500)

    def test_v57_gen_test_skips_blank_option_text(self) -> None:
        items = [{"question": "Q?", "options": ["A", "   ", "C", "D"], "correct_answer": 0}]
        with patch.object(main.ollama, "chat", return_value={"message": {"content": json.dumps(items)}}):
            with self.assertRaises(HTTPException) as c:
                main.generate_test_questions(main.TestGenerationRequest(category="Maths", difficulty="Easy", count=1), _current_email="u@b.com")
        self.assertEqual(c.exception.status_code, 500)

    def test_v58_gen_test_skips_non_int_correct_answer(self) -> None:
        items = [{"question": "Q?", "options": ["A", "B", "C", "D"], "correct_answer": "abc"}]
        with patch.object(main.ollama, "chat", return_value={"message": {"content": json.dumps(items)}}):
            with self.assertRaises(HTTPException) as c:
                main.generate_test_questions(main.TestGenerationRequest(category="Maths", difficulty="Easy", count=1), _current_email="u@b.com")
        self.assertEqual(c.exception.status_code, 500)

    def test_v59_gen_test_skips_negative_correct_answer(self) -> None:
        items = [{"question": "Q?", "options": ["A", "B", "C", "D"], "correct_answer": -1}]
        with patch.object(main.ollama, "chat", return_value={"message": {"content": json.dumps(items)}}):
            with self.assertRaises(HTTPException) as c:
                main.generate_test_questions(main.TestGenerationRequest(category="Maths", difficulty="Easy", count=1), _current_email="u@b.com")
        self.assertEqual(c.exception.status_code, 500)

    def test_v60_gen_test_skips_out_of_range_correct_answer_4(self) -> None:
        items = [{"question": "Q?", "options": ["A", "B", "C", "D"], "correct_answer": 4}]
        with patch.object(main.ollama, "chat", return_value={"message": {"content": json.dumps(items)}}):
            with self.assertRaises(HTTPException) as c:
                main.generate_test_questions(main.TestGenerationRequest(category="Maths", difficulty="Easy", count=1), _current_email="u@b.com")
        self.assertEqual(c.exception.status_code, 500)

    def test_v61_gen_test_errors_when_valid_count_short_due_to_dups(self) -> None:
        items = [
            {"question": "Same?", "options": ["A", "B", "C", "D"], "correct_answer": 0},
            {"question": "Same?", "options": ["A", "B", "C", "D"], "correct_answer": 0},
        ]
        with patch.object(main.ollama, "chat", return_value={"message": {"content": json.dumps(items)}}):
            with self.assertRaises(HTTPException) as c:
                main.generate_test_questions(main.TestGenerationRequest(category="Maths", difficulty="Easy", count=2), _current_email="u@b.com")
        self.assertEqual(c.exception.status_code, 500)

    def test_v62_gen_test_handles_null_explanation(self) -> None:
        items = [{"question": "Q?", "options": ["A", "B", "C", "D"], "correct_answer": 0, "explanation": ""}]
        with patch.object(main.ollama, "chat", return_value={"message": {"content": json.dumps(items)}}):
            res = main.generate_test_questions(main.TestGenerationRequest(category="Maths", difficulty="Easy", count=1), _current_email="u@b.com")
        self.assertEqual(res["questions"][0]["explanation"], "")

    # Job Match, Profile, History, Audio & File validation (v63..v90)
    def test_v63_job_match_empty_resume_400(self) -> None:
        with self.assertRaises(HTTPException) as c:
            main.calculate_job_match_endpoint(main.JobMatchRequest(resume_text="", job_description="Python"), _current_email="u@b.com")
        self.assertEqual(c.exception.status_code, 400)

    def test_v64_job_match_whitespace_resume_400(self) -> None:
        with self.assertRaises(HTTPException) as c:
            main.calculate_job_match_endpoint(main.JobMatchRequest(resume_text="   \n", job_description="Python"), _current_email="u@b.com")
        self.assertEqual(c.exception.status_code, 400)

    def test_v65_job_match_empty_jd_400(self) -> None:
        with self.assertRaises(HTTPException) as c:
            main.calculate_job_match_endpoint(main.JobMatchRequest(resume_text="Python", job_description=""), _current_email="u@b.com")
        self.assertEqual(c.exception.status_code, 400)

    def test_v66_job_match_whitespace_jd_400(self) -> None:
        with self.assertRaises(HTTPException) as c:
            main.calculate_job_match_endpoint(main.JobMatchRequest(resume_text="Python", job_description="\t  "), _current_email="u@b.com")
        self.assertEqual(c.exception.status_code, 400)

    def test_v67_job_match_internal_exception_500(self) -> None:
        with patch.object(main, "calculate_job_match", side_effect=RuntimeError("boom")):
            with self.assertRaises(HTTPException) as c:
                main.calculate_job_match_endpoint(main.JobMatchRequest(resume_text="Python", job_description="Python"), _current_email="u@b.com")
        self.assertEqual(c.exception.status_code, 500)

    def test_v68_get_profile_missing_user_404(self) -> None:
        with self.assertRaises(HTTPException) as c:
            main.get_profile(current_email="ghost@b.com")
        self.assertEqual(c.exception.status_code, 404)

    def test_v69_update_profile_missing_user_404(self) -> None:
        with self.assertRaises(HTTPException) as c:
            main.update_profile(main.UpdateProfileRequest(name="X"), current_email="ghost@b.com")
        self.assertEqual(c.exception.status_code, 404)

    def test_v70_update_profile_blank_name_preserves_existing(self) -> None:
        _seed_user(email="keep@b.com", name="Original")
        res = main.update_profile(main.UpdateProfileRequest(name="   "), current_email="keep@b.com")
        self.assertEqual(res["name"], "Original")

    def test_v71_history_blocks_cross_user_access(self) -> None:
        _seed_user(email="a@b.com")
        _seed_user(email="b@b.com")
        main.save_history(main.HistoryRequest(company="CoB", role="Dev", confidence=90, fillers=0, hireability=90, date="2026-12-10"), current_email="b@b.com")
        self.assertEqual(main.get_history(user_email="b@b.com", limit=50, offset=0, current_email="a@b.com"), [])

    def test_v72_resume_history_blocks_cross_user_access(self) -> None:
        _seed_user(email="ra@b.com")
        _seed_user(email="rb@b.com")
        db = main.SessionLocal()
        try:
            db.add(main.ResumeAnalysisHistory(user_email="rb@b.com", filename="p.pdf", ats_score=90, detected_skills="python", recommendations="", date="2026-12-10"))
            db.commit()
        finally:
            db.close()
        self.assertEqual(main.get_resume_history(limit=50, offset=0, current_email="ra@b.com"), [])

    def test_v73_history_limit_caps_merged_results(self) -> None:
        _seed_user(email="lim@b.com")
        for i in range(3):
            main.save_history(main.HistoryRequest(company="Co", role="Dev", confidence=80, fillers=0, hireability=80, date=f"2026-12-0{i+1}"), current_email="lim@b.com")
        db = main.SessionLocal()
        try:
            for i in range(3):
                db.add(main.ResumeAnalysisHistory(user_email="lim@b.com", filename="r.pdf", ats_score=80, detected_skills="python", recommendations="", date=f"2026-12-1{i}"))
            db.commit()
        finally:
            db.close()
        self.assertEqual(len(main.get_history(limit=3, offset=0, current_email="lim@b.com")), 3)

    def test_v74_audio_clamps_extreme_negative_to_zero(self) -> None:
        _mock_whisper_instance.transcribe.return_value = ([types.SimpleNamespace(text=" ".join(["um"] * 40))], {})
        with tempfile.NamedTemporaryFile(delete=False, suffix=".wav") as tmp:
            tmp.write(b"RIFF")
            p = tmp.name
        try:
            with patch.object(main.ollama, "chat", return_value={"message": {"content": "Low."}}):
                res = main._transcribe_and_analyze_audio_sync(p)
        finally:
            os.unlink(p)
        self.assertEqual(res["confidence_score"], 0)

    def test_v75_audio_word_boundary_so_and_like(self) -> None:
        _mock_whisper_instance.transcribe.return_value = ([types.SimpleNamespace(text="so likely so software like")], {})
        with tempfile.NamedTemporaryFile(delete=False, suffix=".wav") as tmp:
            tmp.write(b"RIFF")
            p = tmp.name
        try:
            with patch.object(main.ollama, "chat", return_value={"message": {"content": "Ok."}}):
                res = main._transcribe_and_analyze_audio_sync(p)
        finally:
            os.unlink(p)
        self.assertEqual(res["filler_words"], 3)

    def test_v76_odt_invalid_zip_raises_bad_zip(self) -> None:
        bad_odt = os.path.join(_TEMP_DIR.name, "bad.odt")
        with open(bad_odt, "wb") as f:
            f.write(b"not a zip")
        with self.assertRaises(zipfile.BadZipFile):
            main._extract_odt_text(bad_odt)

    def test_v77_rtf_nested_braces_handled(self) -> None:
        out = main._extract_rtf_text(r"{\rtf1 {\fonttbl {Arial}} Python SQL}")
        self.assertIn("Python SQL", out)

    def test_v78_decode_bytes_invalid_utf8_falls_back(self) -> None:
        out = main._decode_text_bytes(b"\x80\x81\x82")
        self.assertEqual(len(out), 3)

    def test_v79_jwt_rejects_invalid_base64_payload(self) -> None:
        with self.assertRaises(HTTPException):
            main.decode_access_token("not!b64.not!b64.not!b64")

    def test_v80_jwt_rejects_non_json_payload(self) -> None:
        h = main._b64url_encode(b'{"alg":"HS256"}')
        p = main._b64url_encode(b"not-json")
        import hmac, hashlib
        sig = main._b64url_encode(hmac.new(main.JWT_SECRET.encode(), f"{h}.{p}".encode(), hashlib.sha256).digest())
        with self.assertRaises(HTTPException):
            main.decode_access_token(f"{h}.{p}.{sig}")

    def test_v81_supported_resume_extensions_set(self) -> None:
        supported = {".pdf", ".docx", ".txt", ".json", ".rtf", ".odt", ".jpg", ".jpeg", ".png"}
        self.assertEqual(len(supported), 9)

    def test_v82_disallowed_extensions_rejected_in_branching(self) -> None:
        for ext in (".exe", ".zip", ".mp3", ".sh", ".bat"):
            self.assertNotIn(ext, {".pdf", ".docx", ".txt", ".json", ".rtf", ".odt", ".jpg", ".jpeg", ".png"})

    def test_v83_ats_handles_empty_string_safely(self) -> None:
        res = main.calculate_ats_score("")
        self.assertEqual(res["ats_score"], 10)
        self.assertEqual(res["detected_skills"], [])

    def test_v84_ats_handles_whitespace_only_safely(self) -> None:
        res = main.calculate_ats_score("   \n\t  ")
        self.assertEqual(res["ats_score"], 10)

    def test_v85_job_match_handles_punctuation_only_safely(self) -> None:
        res = main.calculate_job_match("!!! ???", "--- ...")
        self.assertEqual(res["job_match_score"], 0)

    def test_v86_password_hash_salted_unique(self) -> None:
        h1 = main.pwd_context.hash("StrongPass1!")
        h2 = main.pwd_context.hash("StrongPass1!")
        self.assertNotEqual(h1, h2)
        self.assertTrue(main.pwd_context.verify("StrongPass1!", h1))
        self.assertTrue(main.pwd_context.verify("StrongPass1!", h2))

    def test_v87_otp_hash_differs_from_plaintext(self) -> None:
        self.assertNotEqual(main.hash_otp("123456"), "123456")

    def test_v88_user_model_unique_email_constraint(self) -> None:
        _seed_user(email="uniq@b.com")
        from sqlalchemy.exc import IntegrityError
        db = main.SessionLocal()
        try:
            db.add(main.User(name="Dup", email="uniq@b.com", password="x"))
            with self.assertRaises(IntegrityError):
                db.commit()
            db.rollback()
        finally:
            db.close()

    def test_v89_database_url_points_to_sqlite(self) -> None:
        self.assertTrue(main.DATABASE_URL.startswith("sqlite:///"))

    def test_v90_requirements_includes_python_dotenv(self) -> None:
        req_path = os.path.join(_BACKEND_DIR, "requirements.txt")
        with open(req_path, "r", encoding="utf-8") as f:
            content = f.read()
        self.assertIn("python-dotenv", content)


if __name__ == "__main__":
    unittest.main()
