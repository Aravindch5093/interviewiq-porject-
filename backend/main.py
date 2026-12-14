import asyncio
import base64
import hmac
import json
import zipfile
import xml.etree.ElementTree as ET

from faster_whisper import WhisperModel
from fastapi import Depends, FastAPI, File, Form, Header, HTTPException, Query, UploadFile
from fastapi.middleware.cors import CORSMiddleware
from pydantic import BaseModel
from dotenv import load_dotenv

load_dotenv()
from sqlalchemy import (
    create_engine,
    Column,
    Integer,
    String,
    Boolean,
    event,
    inspect,
    text,
)
from sqlalchemy.orm import sessionmaker, declarative_base
from passlib.context import CryptContext

import PyPDF2
from docx import Document
import tempfile
import ollama
import librosa
import numpy as np
import os
import easyocr
import secrets
import hashlib
import smtplib
import re
from collections import Counter
from email.message import EmailMessage
from datetime import datetime, timedelta, timezone


# ============================================================
# APP
# ============================================================

app = FastAPI(title="InterviewIQ API")

app.add_middleware(
    CORSMiddleware,
    allow_origins=["*"],
    allow_credentials=True,
    allow_methods=["*"],
    allow_headers=["*"],
)


# ============================================================
# DATABASE
# ============================================================

_BASE_DIR = os.path.dirname(os.path.abspath(__file__))
_DEFAULT_DB_PATH = os.path.join(_BASE_DIR, "users.db")
DATABASE_URL = os.getenv("DATABASE_URL", f"sqlite:///{_DEFAULT_DB_PATH}").strip()
if DATABASE_URL.startswith("postgres://"):
    DATABASE_URL = DATABASE_URL.replace("postgres://", "postgresql://", 1)
if DATABASE_URL.startswith("sqlite:////"):
    _db_parent = os.path.dirname(DATABASE_URL.replace("sqlite:////", "/", 1))
    if _db_parent:
        os.makedirs(_db_parent, exist_ok=True)

_connect_args = {"check_same_thread": False} if DATABASE_URL.startswith("sqlite") else {}

engine = create_engine(
    DATABASE_URL,
    connect_args=_connect_args,
    pool_pre_ping=not DATABASE_URL.startswith("sqlite"),
)

if DATABASE_URL.startswith("sqlite"):
    @event.listens_for(engine, "connect")
    def _set_sqlite_pragma(dbapi_connection, _connection_record):
        cursor = dbapi_connection.cursor()
        cursor.execute("PRAGMA journal_mode=WAL;")
        cursor.execute("PRAGMA synchronous=NORMAL;")
        cursor.close()

SessionLocal = sessionmaker(
    bind=engine
)

Base = declarative_base()


# ============================================================
# PASSWORD HASH
# ============================================================

pwd_context = CryptContext(
    schemes=["pbkdf2_sha256"],
    deprecated="auto"
)


# ============================================================
# USER MODEL
# ============================================================

class User(Base):
    __tablename__ = "users"

    id = Column(
        Integer,
        primary_key=True,
        index=True
    )

    name = Column(String)

    email = Column(
        String,
        unique=True,
        index=True
    )

    password = Column(String)

    # NEW
    email_verified = Column(
        Boolean,
        default=False
    )

    career_goal = Column(
        String,
        default="Not set"
    )

    interview_level = Column(
        String,
        default="Not set"
    )

    practice_streak = Column(
        Integer,
        default=0
    )

    last_practice_date = Column(
        String,
        nullable=True
    )


# ============================================================
# OTP MODEL
# ============================================================

class EmailOTP(Base):
    __tablename__ = "email_otps"

    id = Column(
        Integer,
        primary_key=True,
        index=True
    )

    email = Column(
        String,
        index=True
    )

    otp_hash = Column(String)

    expires_at = Column(String)

    purpose = Column(String)

    attempts = Column(
        Integer,
        default=0
    )


# ============================================================
# INTERVIEW HISTORY
# ============================================================

class InterviewHistory(Base):
    __tablename__ = "history"

    id = Column(
        Integer,
        primary_key=True,
        index=True
    )

    user_email = Column(
        String,
        index=True,
        nullable=True
    )

    company = Column(String)

    role = Column(String)

    confidence = Column(Integer)

    fillers = Column(Integer)

    hireability = Column(Integer)

    date = Column(String)


# ============================================================
# RESUME ANALYSIS HISTORY
# ============================================================

class ResumeAnalysisHistory(Base):
    __tablename__ = "resume_analysis_history"

    id = Column(
        Integer,
        primary_key=True,
        index=True
    )

    user_email = Column(
        String,
        index=True,
        nullable=True
    )

    filename = Column(String)

    ats_score = Column(Integer)

    detected_skills = Column(String)

    recommendations = Column(String)

    analysis = Column(String, nullable=True)

    date = Column(String)


# ============================================================
# GENERATED TEST QUESTION HISTORY
# ============================================================

class GeneratedTestQuestion(Base):
    __tablename__ = "generated_test_questions"

    id = Column(
        Integer,
        primary_key=True,
        index=True
    )

    category = Column(String)

    difficulty = Column(String)

    question = Column(String)

    created_at = Column(String)


# ============================================================
# CREATE TABLES
# ============================================================

Base.metadata.create_all(
    bind=engine
)


# ============================================================
# DATABASE MIGRATION
# ============================================================
# This makes the new email_verified column available
# even if users.db already existed before this update.
# ============================================================

def migrate_existing_database():

    inspector = inspect(engine)

    tables = inspector.get_table_names()

    # ========================================================
    # USERS TABLE
    # ========================================================

    if "users" in tables:

        user_columns = [
            column["name"]
            for column in inspector.get_columns("users")
        ]

        if "email_verified" not in user_columns:

            _bool_default = "0" if DATABASE_URL.startswith("sqlite") else "FALSE"
            with engine.begin() as connection:

                connection.execute(
                    text(
                        "ALTER TABLE users "
                        f"ADD COLUMN email_verified BOOLEAN DEFAULT {_bool_default}"
                    )
                )

        if "career_goal" not in user_columns:

            with engine.begin() as connection:

                connection.execute(
                    text(
                        "ALTER TABLE users "
                        "ADD COLUMN career_goal VARCHAR DEFAULT 'Not set'"
                    )
                )

        if "interview_level" not in user_columns:

            with engine.begin() as connection:

                connection.execute(
                    text(
                        "ALTER TABLE users "
                        "ADD COLUMN interview_level VARCHAR DEFAULT 'Not set'"
                    )
                )

        if "practice_streak" not in user_columns:

            with engine.begin() as connection:

                connection.execute(
                    text(
                        "ALTER TABLE users "
                        "ADD COLUMN practice_streak INTEGER DEFAULT 0"
                    )
                )

        if "last_practice_date" not in user_columns:

            with engine.begin() as connection:

                connection.execute(
                    text(
                        "ALTER TABLE users "
                        "ADD COLUMN last_practice_date VARCHAR"
                    )
                )

    # ========================================================
    # INTERVIEW HISTORY TABLE
    # ========================================================

    if "history" in tables:

        history_columns = [
            column["name"]
            for column in inspector.get_columns("history")
        ]

        if "user_email" not in history_columns:

            with engine.begin() as connection:

                connection.execute(
                    text(
                        "ALTER TABLE history "
                        "ADD COLUMN user_email VARCHAR"
                    )
                )

    # ========================================================
    # RESUME ANALYSIS HISTORY TABLE
    # ========================================================

    if "resume_analysis_history" in tables:

        resume_columns = [
            column["name"]
            for column in inspector.get_columns(
                "resume_analysis_history"
            )
        ]

        if "user_email" not in resume_columns:

            with engine.begin() as connection:

                connection.execute(
                    text(
                        "ALTER TABLE resume_analysis_history "
                        "ADD COLUMN user_email VARCHAR"
                    )
                )

        if "analysis" not in resume_columns:

            with engine.begin() as connection:

                connection.execute(
                    text(
                        "ALTER TABLE resume_analysis_history "
                        "ADD COLUMN analysis VARCHAR"
                    )
                )


migrate_existing_database()


# ============================================================
# EMAIL CONFIGURATION
# ============================================================

SMTP_HOST = os.getenv(
    "SMTP_HOST",
    "smtp.gmail.com"
)

SMTP_PORT = int(
    os.getenv(
        "SMTP_PORT",
        "587"
    )
)

SMTP_EMAIL = os.getenv(
    "SMTP_EMAIL",
    ""
)

SMTP_PASSWORD = os.getenv(
    "SMTP_PASSWORD",
    ""
)

# ============================================================
# JWT AUTHENTICATION HELPERS
# ============================================================

JWT_SECRET = os.getenv("JWT_SECRET") or os.getenv("SECRET_KEY") or "interviewiq-dev-secret-change-in-production"
JWT_EXPIRE_HOURS = int(os.getenv("JWT_EXPIRE_HOURS", "168"))


def _b64url_encode(data: bytes) -> str:
    return base64.urlsafe_b64encode(data).rstrip(b"=").decode("ascii")


def _b64url_decode(data: str) -> bytes:
    padding = "=" * ((4 - len(data) % 4) % 4)
    return base64.urlsafe_b64decode(data + padding)


def create_access_token(email: str) -> str:
    header = _b64url_encode(json.dumps({"alg": "HS256", "typ": "JWT"}, separators=(",", ":")).encode())
    exp = int((datetime.now(timezone.utc) + timedelta(hours=JWT_EXPIRE_HOURS)).timestamp())
    payload = _b64url_encode(
        json.dumps({"sub": email.strip().lower(), "exp": exp}, separators=(",", ":")).encode()
    )
    signing_input = f"{header}.{payload}".encode("ascii")
    sig = hmac.new(JWT_SECRET.encode("utf-8"), signing_input, hashlib.sha256).digest()
    return f"{header}.{payload}.{_b64url_encode(sig)}"


def decode_access_token(token: str) -> str:
    try:
        parts = token.split(".")
        if len(parts) != 3:
            raise ValueError("Invalid token structure")
        header_b64, payload_b64, sig_b64 = parts
        signing_input = f"{header_b64}.{payload_b64}".encode("ascii")
        expected_sig = hmac.new(JWT_SECRET.encode("utf-8"), signing_input, hashlib.sha256).digest()
        if not hmac.compare_digest(_b64url_decode(sig_b64), expected_sig):
            raise ValueError("Invalid token signature")
        payload = json.loads(_b64url_decode(payload_b64).decode("utf-8"))
        if int(payload.get("exp", 0)) < int(datetime.now(timezone.utc).timestamp()):
            raise ValueError("Token expired")
        sub = str(payload.get("sub", "")).strip().lower()
        if not sub:
            raise ValueError("Missing subject")
        return sub
    except Exception:
        raise HTTPException(status_code=401, detail="Invalid or expired authentication token.")


def get_current_user_email(authorization: str | None = Header(None)) -> str:
    if not authorization or not authorization.lower().startswith("bearer "):
        raise HTTPException(status_code=401, detail="Authentication required.")
    token = authorization.split(" ", 1)[1].strip()
    return decode_access_token(token)


def update_practice_streak(db, email: str) -> int:
    user = db.query(User).filter(User.email == email).first()
    if not user:
        return 0
    today = datetime.utcnow().date()
    today_str = today.isoformat()
    if user.last_practice_date == today_str:
        return user.practice_streak or 1
    if user.last_practice_date == (today - timedelta(days=1)).isoformat():
        user.practice_streak = (user.practice_streak or 0) + 1
    else:
        user.practice_streak = 1
    user.last_practice_date = today_str
    return user.practice_streak


@app.get("/health")
def health_check():
    return {"status": "ok", "service": "InterviewIQ API"}


# ============================================================
# PASSWORD VALIDATION
# ============================================================

def validate_password(password: str):

    if len(password) < 8:
        return False, "Password must contain at least 8 characters."

    if not any(
        character.isupper()
        for character in password
    ):
        return False, (
            "Password must contain at least "
            "one uppercase letter."
        )

    if not any(
        character.islower()
        for character in password
    ):
        return False, (
            "Password must contain at least "
            "one lowercase letter."
        )

    if not any(
        character.isdigit()
        for character in password
    ):
        return False, (
            "Password must contain at least "
            "one number."
        )

    if not any(
        not character.isalnum()
        for character in password
    ):
        return False, (
            "Password must contain at least "
            "one special character."
        )

    return True, "Strong password"


# ============================================================
# OTP HELPERS
# ============================================================

def hash_otp(otp: str):

    return hashlib.sha256(
        otp.encode()
    ).hexdigest()


def generate_otp():

    return str(
        secrets.randbelow(900000) + 100000
    )


# ============================================================
# SEND EMAIL
# ============================================================

def send_otp_email(
    recipient_email: str,
    otp: str,
    purpose: str
):

    if not SMTP_EMAIL or not SMTP_PASSWORD:

        raise Exception(
            "Email service is not configured. "
            "Set SMTP_EMAIL and SMTP_PASSWORD."
        )

    if purpose == "signup":

        subject = "InterviewIQ - Verify Your Email"

        title = "Welcome to InterviewIQ!"

        message = f"""
Your InterviewIQ verification code is:

{otp}

This OTP will expire in 10 minutes.

If you did not create an InterviewIQ account,
you can safely ignore this email.
"""

    else:

        subject = "InterviewIQ - Password Reset OTP"

        title = "Password Reset"

        message = f"""
Your InterviewIQ password reset code is:

{otp}

This OTP will expire in 10 minutes.

If you did not request a password reset,
you can safely ignore this email.
"""

    email = EmailMessage()

    email["Subject"] = subject

    email["From"] = SMTP_EMAIL

    email["To"] = recipient_email

    email.set_content(
        f"""
{title}

{message}

Regards,
InterviewIQ Team
"""
    )

    with smtplib.SMTP(
        SMTP_HOST,
        SMTP_PORT
    ) as server:

        server.starttls()

        server.login(
            SMTP_EMAIL,
            SMTP_PASSWORD
        )

        server.send_message(
            email
        )


# ============================================================
# CREATE OTP
# ============================================================

def create_and_send_otp(
    db,
    email: str,
    purpose: str
):

    # Remove previous OTPs
    db.query(
        EmailOTP
    ).filter(
        EmailOTP.email == email,
        EmailOTP.purpose == purpose
    ).delete()

    otp = generate_otp()

    otp_hash = hash_otp(
        otp
    )

    expiry = (
        datetime.utcnow()
        + timedelta(minutes=10)
    )

    record = EmailOTP(
        email=email,
        otp_hash=otp_hash,
        expires_at=expiry.isoformat(),
        purpose=purpose,
        attempts=0
    )

    db.add(record)

    db.commit()

    try:

        send_otp_email(
            email,
            otp,
            purpose
        )

    except Exception:

        db.delete(record)

        db.commit()

        raise


# ============================================================
# VERIFY OTP
# ============================================================

def verify_otp_code(
    db,
    email: str,
    otp: str,
    purpose: str
):

    record = db.query(
        EmailOTP
    ).filter(
        EmailOTP.email == email,
        EmailOTP.purpose == purpose
    ).order_by(
        EmailOTP.id.desc()
    ).first()

    if not record:

        raise HTTPException(
            status_code=400,
            detail="OTP not found. Please request a new OTP."
        )

    if record.attempts >= 5:

        raise HTTPException(
            status_code=400,
            detail="Too many incorrect OTP attempts. Please request a new OTP."
        )

    expiry = datetime.fromisoformat(
        record.expires_at
    )

    if datetime.utcnow() > expiry:

        db.delete(record)

        db.commit()

        raise HTTPException(
            status_code=400,
            detail="OTP expired. Please request a new OTP."
        )

    record.attempts += 1

    if hash_otp(otp) != record.otp_hash:

        db.commit()

        raise HTTPException(
            status_code=400,
            detail="Invalid OTP."
        )

    db.delete(record)

    db.commit()

    return True


# ============================================================
# REQUEST MODELS
# ============================================================

class SignupRequest(BaseModel):

    name: str

    email: str

    password: str


class VerifyEmailRequest(BaseModel):

    email: str

    otp: str


class ResendOTPRequest(BaseModel):

    email: str


class LoginRequest(BaseModel):

    email: str

    password: str


class InterviewRequest(BaseModel):

    company: str

    role: str

    type: str

    count: int


class HistoryRequest(BaseModel):

    user_email: str | None = None

    company: str

    role: str

    confidence: int

    fillers: int

    hireability: int

    date: str


class ForgotPasswordRequest(BaseModel):

    email: str


class ResetPasswordRequest(BaseModel):

    email: str
    otp: str
    new_password: str


class ChangePasswordRequest(BaseModel):

    email: str
    current_password: str
    new_password: str


class UpdateProfileRequest(BaseModel):

    name: str | None = None
    career_goal: str | None = None
    interview_level: str | None = None


# ============================================================
# SIGNUP
# ============================================================

@app.post("/signup")
def signup(
    req: SignupRequest
):

    # Normalize email
    email = req.email.strip().lower()

    # Basic validation
    if not req.name.strip():

        raise HTTPException(
            status_code=400,
            detail="Name is required."
        )

    if "@" not in email:

        raise HTTPException(
            status_code=400,
            detail="Please enter a valid email address."
        )

    # Password validation
    valid, message = validate_password(
        req.password
    )

    if not valid:

        raise HTTPException(
            status_code=400,
            detail=message
        )

    db = SessionLocal()

    try:

        existing = db.query(
            User
        ).filter(
            User.email == email
        ).first()

        # Existing verified account
        if existing and existing.email_verified:

            raise HTTPException(
                status_code=400,
                detail="An account with this email already exists."
            )

        # Existing but not verified
        if existing:

            existing.name = req.name.strip()

            existing.password = pwd_context.hash(
                req.password
            )

            existing.email_verified = False

            db.commit()

            create_and_send_otp(
                db,
                email,
                "signup"
            )

            return {
                "message": "Verification OTP sent.",
                "email": email,
                "requires_verification": True
            }

        # New user
        hashed = pwd_context.hash(
            req.password
        )

        user = User(
            name=req.name.strip(),
            email=email,
            password=hashed,
            email_verified=False
        )

        db.add(user)

        db.commit()

        create_and_send_otp(
            db,
            email,
            "signup"
        )

        return {
            "message": "Verification OTP sent.",
            "email": email,
            "requires_verification": True
        }

    except HTTPException:

        raise

    except Exception as e:

        db.rollback()

        raise HTTPException(
            status_code=500,
            detail=f"Signup error: {str(e)}"
        )

    finally:

        db.close()


# ============================================================
# FORGOT PASSWORD
# ============================================================

@app.post("/forgot-password")
def forgot_password(
    req: ForgotPasswordRequest
):

    email = req.email.strip().lower()

    db = SessionLocal()

    try:

        user = db.query(
            User
        ).filter(
            User.email == email
        ).first()

        # Don't reveal whether the email exists.
        if not user:

            return {
                "message":
                "If an account exists with this email, a password reset OTP has been sent."
            }

        if not user.email_verified:

            raise HTTPException(
                status_code=403,
                detail="Please verify your email before resetting your password."
            )

        create_and_send_otp(
            db,
            email,
            "password_reset"
        )

        return {
            "message":
            "Password reset OTP sent.",
            "email":
            email
        }

    except HTTPException:

        raise

    except Exception as e:

        db.rollback()

        raise HTTPException(
            status_code=500,
            detail=f"Could not send password reset OTP: {str(e)}"
        )

    finally:

        db.close()


# ============================================================
# RESET PASSWORD
# ============================================================

@app.post("/reset-password")
def reset_password(
    req: ResetPasswordRequest
):

    email = req.email.strip().lower()

    # Validate new password
    valid, message = validate_password(
        req.new_password
    )

    if not valid:

        raise HTTPException(
            status_code=400,
            detail=message
        )

    db = SessionLocal()

    try:

        user = db.query(
            User
        ).filter(
            User.email == email
        ).first()

        if not user:

            raise HTTPException(
                status_code=400,
                detail="Unable to reset password."
            )

        if not user.email_verified:

            raise HTTPException(
                status_code=403,
                detail="Please verify your email first."
            )

        # Verify password-reset OTP
        verify_otp_code(
            db,
            email,
            req.otp,
            "password_reset"
        )

        # Hash new password
        user.password = pwd_context.hash(
            req.new_password
        )

        db.commit()

        return {
            "message":
            "Password reset successfully."
        }

    except HTTPException:

        raise

    except Exception as e:

        db.rollback()

        raise HTTPException(
            status_code=500,
            detail=f"Could not reset password: {str(e)}"
        )

    finally:

        db.close()


# ============================================================
# CHANGE PASSWORD
# ============================================================

@app.post("/change-password")
def change_password(
    req: ChangePasswordRequest,
    current_email: str = Depends(get_current_user_email),
):

    email = req.email.strip().lower()

    if email != current_email:

        raise HTTPException(
            status_code=403,
            detail="You can only change your own password."
        )

    if req.current_password == req.new_password:

        raise HTTPException(
            status_code=400,
            detail="New password must be different from your current password."
        )

    valid, message = validate_password(
        req.new_password
    )

    if not valid:

        raise HTTPException(
            status_code=400,
            detail=message
        )

    db = SessionLocal()

    try:

        user = db.query(
            User
        ).filter(
            User.email == email
        ).first()

        if not user:

            raise HTTPException(
                status_code=404,
                detail="Account not found."
            )

        if not user.email_verified:

            raise HTTPException(
                status_code=403,
                detail="Please verify your email first."
            )

        # Verify current password
        if not pwd_context.verify(
            req.current_password,
            user.password
        ):

            raise HTTPException(
                status_code=401,
                detail="Current password is incorrect."
            )

        # Store new hashed password
        user.password = pwd_context.hash(
            req.new_password
        )

        db.commit()

        return {
            "message":
            "Password changed successfully."
        }

    except HTTPException:

        raise

    except Exception as e:

        db.rollback()

        raise HTTPException(
            status_code=500,
            detail=f"Could not change password: {str(e)}"
        )

    finally:

        db.close()


# ============================================================
# VERIFY EMAIL
# ============================================================

@app.post("/verify-email")
def verify_email(
    req: VerifyEmailRequest
):

    email = req.email.strip().lower()

    db = SessionLocal()

    try:

        user = db.query(
            User
        ).filter(
            User.email == email
        ).first()

        if not user:

            raise HTTPException(
                status_code=404,
                detail="Account not found."
            )

        verify_otp_code(
            db,
            email,
            req.otp,
            "signup"
        )

        user.email_verified = True

        db.commit()

        return {
            "message": "Email verified successfully.",
            "verified": True
        }

    except HTTPException:

        raise

    except Exception as e:

        db.rollback()

        raise HTTPException(
            status_code=500,
            detail=f"Verification error: {str(e)}"
        )

    finally:

        db.close()


# ============================================================
# RESEND OTP
# ============================================================

@app.post("/resend-otp")
def resend_otp(
    req: ResendOTPRequest
):

    email = req.email.strip().lower()

    db = SessionLocal()

    try:

        user = db.query(
            User
        ).filter(
            User.email == email
        ).first()

        if not user:

            # Don't reveal whether an email exists
            return {
                "message":
                "If the account exists, a new OTP has been sent."
            }

        if user.email_verified:

            raise HTTPException(
                status_code=400,
                detail="Email is already verified."
            )

        create_and_send_otp(
            db,
            email,
            "signup"
        )

        return {
            "message":
            "A new OTP has been sent."
        }

    except HTTPException:

        raise

    except Exception as e:

        db.rollback()

        raise HTTPException(
            status_code=500,
            detail=f"Could not resend OTP: {str(e)}"
        )

    finally:

        db.close()


# ============================================================
# LOGIN
# ============================================================

@app.post("/login")
def login(
    req: LoginRequest
):

    email = req.email.strip().lower()

    db = SessionLocal()

    try:

        user = db.query(
            User
        ).filter(
            User.email == email
        ).first()

        if not user:

            raise HTTPException(
                status_code=401,
                detail="Invalid email or password."
            )

        if not pwd_context.verify(
            req.password,
            user.password
        ):

            raise HTTPException(
                status_code=401,
                detail="Invalid email or password."
            )

        # IMPORTANT:
        # Don't allow unverified users to login.

        if not user.email_verified:

            raise HTTPException(
                status_code=403,
                detail="Please verify your email before logging in."
            )

        access_token = create_access_token(user.email)

        return {
            "message": "Login successful",
            "name": user.name,
            "email": user.email,
            "email_verified": True,
            "access_token": access_token,
            "token_type": "bearer",
            "career_goal": user.career_goal or "Not set",
            "interview_level": user.interview_level or "Not set",
            "practice_streak": user.practice_streak or 0,
        }

    finally:

        db.close()


@app.post("/demo-login")
def demo_login():
    """Instant verified demo account login (no OTP required)."""
    demo_email = "demo@interviewiq.com"
    db = SessionLocal()
    try:
        user = db.query(User).filter(User.email == demo_email).first()
        if not user:
            user = User(
                name="Demo Candidate",
                email=demo_email,
                password=pwd_context.hash("DemoUser@123"),
                email_verified=True,
                career_goal="Software Engineer",
                interview_level="Intermediate",
                practice_streak=5,
            )
            db.add(user)
            db.commit()
            db.refresh(user)
        elif not user.email_verified:
            user.email_verified = True
            db.commit()

        access_token = create_access_token(user.email)
        return {
            "message": "Demo login successful",
            "name": user.name or "Demo Candidate",
            "email": user.email,
            "email_verified": True,
            "access_token": access_token,
            "token_type": "bearer",
            "career_goal": user.career_goal or "Software Engineer",
            "interview_level": user.interview_level or "Intermediate",
            "practice_streak": user.practice_streak or 0,
        }
    finally:
        db.close()


# ============================================================
# USER PROFILE
# ============================================================

@app.get("/profile")
def get_profile(current_email: str = Depends(get_current_user_email)):
    db = SessionLocal()
    try:
        user = db.query(User).filter(User.email == current_email).first()
        if not user:
            raise HTTPException(status_code=404, detail="Account not found.")
        return {
            "name": user.name,
            "email": user.email,
            "career_goal": user.career_goal or "Not set",
            "interview_level": user.interview_level or "Not set",
            "practice_streak": user.practice_streak or 0,
        }
    finally:
        db.close()


@app.put("/profile")
def update_profile(
    req: UpdateProfileRequest,
    current_email: str = Depends(get_current_user_email),
):
    db = SessionLocal()
    try:
        user = db.query(User).filter(User.email == current_email).first()
        if not user:
            raise HTTPException(status_code=404, detail="Account not found.")
        if req.name is not None and req.name.strip():
            user.name = req.name.strip()
        if req.career_goal is not None:
            user.career_goal = req.career_goal.strip() or "Not set"
        if req.interview_level is not None:
            user.interview_level = req.interview_level.strip() or "Not set"
        db.commit()
        return {
            "message": "Profile updated successfully.",
            "name": user.name,
            "email": user.email,
            "career_goal": user.career_goal or "Not set",
            "interview_level": user.interview_level or "Not set",
            "practice_streak": user.practice_streak or 0,
        }
    finally:
        db.close()


# ============================================================
# MODELS (LAZY-LOADED SINGLETONS)
# ============================================================

_whisper_model = None
_ocr_reader = None


def get_whisper_model():
    global _whisper_model
    if _whisper_model is None:
        _whisper_model = WhisperModel(
            "base",
            device="cpu",
            compute_type="int8"
        )
    return _whisper_model


def get_ocr_reader():
    global _ocr_reader
    if _ocr_reader is None:
        _ocr_reader = easyocr.Reader(
            ['en'],
            gpu=False
        )
    return _ocr_reader


# ============================================================
# QUESTION GENERATOR
# ============================================================

@app.post("/generate")
def generate_questions(
    req: InterviewRequest,
    _current_email: str = Depends(get_current_user_email),
):

    prompt = f"""
Generate {req.count} unique interview questions.

Company:
{req.company}

Role:
{req.role}

Interview Type:
{req.type}

Rules:
- No repeated questions
- Mix HR technical behavioral
- Professional
- Return numbered list only
"""

    response = ollama.chat(
        model="mistral",
        messages=[
            {
                "role": "user",
                "content": prompt
            }
        ],
        stream=False
    )

    text = response[
        "message"
    ]["content"]

    questions = []

    for line in text.split("\n"):

        line = line.strip()

        if line and len(line) > 5:

            questions.append(
                line
            )

    return {
        "questions": questions
    }


# ============================================================
# DYNAMIC MCQ TEST GENERATOR
# ============================================================

class TestGenerationRequest(BaseModel):

    category: str

    difficulty: str

    count: int


def clean_generated_json(text: str):

    """
    Clean common Ollama/Mistral JSON formatting issues.
    """

    text = text.strip()

    # Remove markdown code fences
    if text.startswith("```"):
        lines = text.splitlines()

        if lines:
            lines = lines[1:]

        if lines and lines[-1].strip().startswith("```"):
            lines = lines[:-1]

        text = "\n".join(lines).strip()

    # Sometimes model adds text before/after JSON.
    start = text.find("[")

    end = text.rfind("]")

    if start != -1 and end != -1 and end > start:

        text = text[start:end + 1]

    return text


# ============================================================
# GENERATE TEST QUESTIONS
# ============================================================

@app.post("/generate-test")
def generate_test_questions(
    req: TestGenerationRequest,
    _current_email: str = Depends(get_current_user_email),
):

    # --------------------------------------------------------
    # VALIDATION
    # --------------------------------------------------------

    if req.count < 1:

        raise HTTPException(
            status_code=400,
            detail="Question count must be at least 1."
        )

    if req.count > 50:

        raise HTTPException(
            status_code=400,
            detail="Question count cannot exceed 50."
        )

    category = req.category.strip()

    difficulty = req.difficulty.strip()

    # --------------------------------------------------------
    # GET RECENT QUESTIONS
    #
    # These are sent to Mistral so it can avoid repeating them.
    # --------------------------------------------------------

    db = SessionLocal()

    try:

        previous_rows = db.query(
            GeneratedTestQuestion
        ).filter(
            GeneratedTestQuestion.category == category
        ).order_by(
            GeneratedTestQuestion.id.desc()
        ).limit(100).all()

        previous_questions = [
            row.question
            for row in previous_rows
            if row.question
        ]

    finally:

        db.close()

    # --------------------------------------------------------
    # PREPARE EXCLUSION LIST
    # --------------------------------------------------------

    previous_text = ""

    if previous_questions:

        previous_text = "\n".join(
            [
                f"- {question}"
                for question in previous_questions
            ]
        )

    else:

        previous_text = "None"

    # --------------------------------------------------------
    # PROMPT
    # --------------------------------------------------------

    prompt = f"""
You are an expert placement-test question generator.

Generate EXACTLY {req.count} UNIQUE multiple-choice questions.

CATEGORY:
{category}

DIFFICULTY:
{difficulty}

IMPORTANT RULES:

1. Generate completely fresh questions.
2. Do NOT repeat any question from the previous-question list.
3. Questions must match the requested category.
4. Questions must match the requested difficulty.
5. Every question must have exactly 4 options.
6. Only ONE option can be correct.
7. correct_answer must be the zero-based option index:
   0, 1, 2, or 3.
8. Provide a short explanation for every answer.
9. Do not generate duplicate questions.
10. Do not generate duplicate options.
11. Do not use trick questions.
12. Questions should be suitable for college placement preparation.
13. Questions should test actual understanding.
14. Return ONLY valid JSON.
15. Do NOT return markdown.
16. Do NOT add any text before or after the JSON.

JSON FORMAT:

[
  {{
    "category": "{category}",
    "question": "Question text",
    "options": [
      "Option A",
      "Option B",
      "Option C",
      "Option D"
    ],
    "correct_answer": 0,
    "explanation": "Short explanation"
  }}
]

PREVIOUS QUESTIONS THAT MUST NOT BE REPEATED:

{previous_text}
"""

    # --------------------------------------------------------
    # ASK MISTRAL
    # --------------------------------------------------------

    try:

        response = ollama.chat(
            model="mistral",
            messages=[
                {
                    "role": "user",
                    "content": prompt
                }
            ],
            stream=False
        )

        raw_text = response[
            "message"
        ]["content"]

        cleaned = clean_generated_json(
            raw_text
        )

        generated = json.loads(
            cleaned
        )

    except Exception as e:

        raise HTTPException(
            status_code=500,
            detail=f"Could not generate test questions: {str(e)}"
        )

    # --------------------------------------------------------
    # VALIDATE GENERATED QUESTIONS
    # --------------------------------------------------------

    if not isinstance(generated, list):

        raise HTTPException(
            status_code=500,
            detail="AI returned an invalid question format."
        )

    valid_questions = []

    seen_questions = set()

    for item in generated:

        if not isinstance(item, dict):
            continue

        question = str(
            item.get("question", "")
        ).strip()

        options = item.get(
            "options",
            []
        )

        explanation = str(
            item.get("explanation", "")
        ).strip()

        correct_answer = item.get(
            "correct_answer",
            -1
        )

        if not question:
            continue

        if not isinstance(options, list):
            continue

        if len(options) != 4:
            continue

        options = [
            str(option).strip()
            for option in options
        ]

        if any(
            not option
            for option in options
        ):
            continue

        try:

            correct_answer = int(
                correct_answer
            )

        except:

            continue

        if correct_answer not in [0, 1, 2, 3]:
            continue

        question_key = re.sub(
            r'\s+',
            ' ',
            question.lower()
        ).strip()

        if question_key in seen_questions:
            continue

        seen_questions.add(
            question_key
        )

        valid_questions.append({
            "category": category,
            "question": question,
            "options": options,
            "correct_answer": correct_answer,
            "explanation": explanation
        })

    # --------------------------------------------------------
    # CHECK QUESTION COUNT
    # --------------------------------------------------------

    if len(valid_questions) < req.count:

        raise HTTPException(
            status_code=500,
            detail=(
                f"AI generated only "
                f"{len(valid_questions)} valid questions "
                f"out of {req.count}. Please try again."
            )
        )

    valid_questions = valid_questions[
        :req.count
    ]

    # --------------------------------------------------------
    # SAVE GENERATED QUESTIONS
    # --------------------------------------------------------

    db = SessionLocal()

    try:

        for item in valid_questions:

            history_item = GeneratedTestQuestion(
                category=category,
                difficulty=difficulty,
                question=item["question"],
                created_at=datetime.now().strftime(
                    "%Y-%m-%d %H:%M:%S"
                )
            )

            db.add(
                history_item
            )

        db.commit()

    except Exception:

        db.rollback()

    finally:

        db.close()

    # --------------------------------------------------------
    # FINAL RESPONSE
    # --------------------------------------------------------

    return {
        "questions": valid_questions,
        "category": category,
        "difficulty": difficulty,
        "count": len(valid_questions)
    }

# ============================================================
# AUDIO ANALYSIS
# ============================================================

def _transcribe_and_analyze_audio_sync(
    temp_path: str,
    client_transcript: str = "",
    client_duration: float = 0.0,
    question_text: str = "",
):
    transcript = ""
    try:
        whisper_model = get_whisper_model()
        segments, _info = whisper_model.transcribe(
            temp_path,
            beam_size=5
        )
        raw_segments = [str(getattr(s, "text", "") or "") for s in segments]
        transcript = " ".join(
            [s for s in raw_segments if s and not s.startswith("<MagicMock")]
        ).strip()
    except Exception:
        transcript = ""

    if not transcript and client_transcript and client_transcript.strip():
        transcript = client_transcript.strip()

    try:
        y, sr = librosa.load(
            temp_path,
            sr=None
        )
        duration = float(librosa.get_duration(y=y, sr=sr))
        energy = float(np.mean(librosa.feature.rms(y=y)))
    except Exception:
        duration = max(0.0, float(client_duration or 0.0))
        if duration <= 0.0 and transcript:
            duration = max(3.0, len(transcript.split()) * 0.45)
        energy = 0.25 if transcript else 0.08

    fillers = [
        "um",
        "uh",
        "like",
        "you know",
        "so",
        "actually",
        "basically"
    ]
    lower_transcript = transcript.lower()
    filler_count = sum(
        len(re.findall(r'\b' + re.escape(f) + r'\b', lower_transcript))
        for f in fillers
    )

    raw_score = (energy * 200) + (duration * 3) - (filler_count * 5)
    score = max(0, min(100, int(raw_score)))

    question_block = f"Interview Question: {question_text.strip()}\n\n" if question_text.strip() else ""
    feedback_prompt = f"""
{question_block}Candidate Answer:

{transcript or "(Audio recorded without speech transcript)"}

Give:

Strengths
Weaknesses
Suggestions

Confidence:
{score}/100
"""

    ai = ollama.chat(
        model="mistral",
        messages=[
            {
                "role": "user",
                "content": feedback_prompt
            }
        ],
        stream=False
    )

    return {
        "transcript": transcript,
        "confidence_score": score,
        "filler_words": filler_count,
        "ai_feedback": ai["message"]["content"]
    }


@app.post("/analyze-audio")
async def analyze_audio(
    file: UploadFile = File(...),
    transcript: str = Form(""),
    duration_seconds: float = Form(0.0),
    question: str = Form(""),
    _current_email: str = Depends(get_current_user_email),
):
    temp_path = None
    try:
        suffix = os.path.splitext(file.filename or "")[1] or ".wav"
        with tempfile.NamedTemporaryFile(
            delete=False,
            suffix=suffix
        ) as tmp:
            content = await file.read()
            tmp.write(content)
            temp_path = tmp.name

        return await asyncio.to_thread(
            _transcribe_and_analyze_audio_sync,
            temp_path,
            transcript,
            duration_seconds,
            question,
        )

    except Exception as e:

        return {
            "error": str(e)
        }

    finally:
        if temp_path and os.path.exists(temp_path):
            try:
                os.unlink(temp_path)
            except OSError:
                pass


# ============================================================
# ATS SCORE CALCULATOR
# ============================================================

def calculate_ats_score(resume_text: str):
    """
    Deterministic ATS resume quality score.

    This score is calculated by Python and does NOT depend
    on the AI model generating the number.
    """

    text = resume_text.strip()
    lower_text = text.lower()

    score = 0
    breakdown = {}

    # --------------------------------------------------------
    # 1. CONTACT INFORMATION - 10 points
    # --------------------------------------------------------

    contact_score = 0

    if re.search(
        r'[\w\.-]+@[\w\.-]+\.\w+',
        text
    ):
        contact_score += 4

    if re.search(
        r'(\+?\d[\d\s\-\(\)]{8,}\d)',
        text
    ):
        contact_score += 3

    linkedin_present = (
        "linkedin.com" in lower_text
    )

    github_present = (
        "github.com" in lower_text
    )

    if linkedin_present:
        contact_score += 2

    if github_present:
        contact_score += 1

    breakdown["Contact Information"] = contact_score
    score += contact_score

    # --------------------------------------------------------
    # 2. IMPORTANT RESUME SECTIONS - 20 points
    # --------------------------------------------------------

    section_score = 0

    sections = {
        "summary": [
            "summary",
            "professional summary",
            "profile",
            "objective"
        ],
        "skills": [
            "skills",
            "technical skills",
            "core skills",
            "skills & technologies"
        ],
        "experience": [
            "experience",
            "work experience",
            "professional experience",
            "employment"
        ],
        "education": [
            "education",
            "academic background",
            "qualifications"
        ],
        "projects": [
            "projects",
            "academic projects",
            "personal projects"
        ],
        "certifications": [
            "certifications",
            "certificates"
        ]
    }

    detected_sections = {}

    for section, keywords in sections.items():

        found = any(
            keyword in lower_text
            for keyword in keywords
        )

        detected_sections[section] = found

        if found:
            if section in [
                "skills",
                "experience",
                "education",
                "projects"
            ]:
                section_score += 4
            else:
                section_score += 2

    section_score = min(
        section_score,
        20
    )

    breakdown["Resume Sections"] = section_score
    score += section_score

    # --------------------------------------------------------
    # 3. SKILLS / KEYWORDS - 15 points
    # --------------------------------------------------------

    skill_score = 0

    common_technical_skills = [
        "python",
        "java",
        "javascript",
        "typescript",
        "c++",
        "c#",
        "sql",
        "html",
        "css",
        "react",
        "flutter",
        "dart",
        "node.js",
        "nodejs",
        "fastapi",
        "django",
        "flask",
        "tensorflow",
        "pytorch",
        "machine learning",
        "deep learning",
        "artificial intelligence",
        "nlp",
        "computer vision",
        "opencv",
        "git",
        "github",
        "docker",
        "aws",
        "azure",
        "firebase",
        "mongodb",
        "mysql",
        "postgresql",
        "rest api",
        "api",
        "linux"
    ]

    detected_skills = []

    for skill in common_technical_skills:

        if skill in lower_text:

            detected_skills.append(
                skill
            )

    skill_count = len(
        set(detected_skills)
    )

    if skill_count >= 15:
        skill_score = 15
    elif skill_count >= 10:
        skill_score = 12
    elif skill_count >= 6:
        skill_score = 9
    elif skill_count >= 3:
        skill_score = 6
    elif skill_count >= 1:
        skill_score = 3

    breakdown["Skills & Keywords"] = skill_score
    score += skill_score

    # --------------------------------------------------------
    # 4. ACTION VERBS - 10 points
    # --------------------------------------------------------

    action_verbs = [
        "developed",
        "built",
        "created",
        "implemented",
        "designed",
        "engineered",
        "optimized",
        "automated",
        "integrated",
        "deployed",
        "develop",
        "build",
        "create",
        "implement",
        "design",
        "engineer",
        "optimize",
        "automate",
        "integrate",
        "deploy",
        "managed",
        "led",
        "analyzed",
        "tested",
        "improved"
    ]

    detected_action_verbs = [
        verb
        for verb in action_verbs
        if re.search(
            r'\b' + re.escape(verb) + r'\b',
            lower_text
        )
    ]

    action_count = len(
        set(detected_action_verbs)
    )

    if action_count >= 10:
        action_score = 10
    elif action_count >= 7:
        action_score = 8
    elif action_count >= 4:
        action_score = 6
    elif action_count >= 2:
        action_score = 4
    elif action_count >= 1:
        action_score = 2
    else:
        action_score = 0

    breakdown["Action Verbs"] = action_score
    score += action_score

    # --------------------------------------------------------
    # 5. QUANTIFIED ACHIEVEMENTS - 10 points
    # --------------------------------------------------------

    numbers = re.findall(
        r'\b\d+(?:\.\d+)?%?\b',
        text
    )

    meaningful_numbers = [
        n for n in numbers
        if n not in [
            "2020",
            "2021",
            "2022",
            "2023",
            "2024",
            "2025",
            "2026"
        ]
    ]

    number_count = len(
        meaningful_numbers
    )

    if number_count >= 8:
        quant_score = 10
    elif number_count >= 5:
        quant_score = 8
    elif number_count >= 3:
        quant_score = 6
    elif number_count >= 1:
        quant_score = 3
    else:
        quant_score = 0

    breakdown["Quantified Achievements"] = quant_score
    score += quant_score

    # --------------------------------------------------------
    # 6. EXPERIENCE / PROJECT CONTENT - 10 points
    # --------------------------------------------------------

    content_score = 0

    project_words = [
        "project",
        "application",
        "app",
        "system",
        "platform"
    ]

    experience_words = [
        "intern",
        "internship",
        "experience",
        "developer",
        "engineer"
    ]

    project_found = any(
        word in lower_text
        for word in project_words
    )

    experience_found = any(
        word in lower_text
        for word in experience_words
    )

    if project_found:
        content_score += 5

    if experience_found:
        content_score += 5

    breakdown["Experience & Projects"] = content_score
    score += content_score

    # --------------------------------------------------------
    # 7. EDUCATION - 5 points
    # --------------------------------------------------------

    education_score = 0

    education_keywords = [
        "b.tech",
        "btech",
        "b.e",
        "bachelor",
        "degree",
        "university",
        "college",
        "cgpa",
        "gpa",
        "education"
    ]

    if any(
        keyword in lower_text
        for keyword in education_keywords
    ):
        education_score = 5

    breakdown["Education"] = education_score
    score += education_score

    # --------------------------------------------------------
    # 8. ATS-FRIENDLY TEXT STRUCTURE - 10 points
    # --------------------------------------------------------

    formatting_score = 10

    # Too many unusual characters can indicate
    # ATS-unfriendly formatting.
    unusual_characters = re.findall(
        r'[^\x00-\x7F]',
        text
    )

    unusual_ratio = (
        len(unusual_characters)
        / max(len(text), 1)
    )

    if unusual_ratio > 0.03:
        formatting_score -= 3

    if text.count("|||") > 0:
        formatting_score -= 2

    if text.count(">>>") > 0:
        formatting_score -= 1

    formatting_score = max(
        0,
        formatting_score
    )

    breakdown["ATS-Friendly Structure"] = formatting_score
    score += formatting_score

    # --------------------------------------------------------
    # FINAL SCORE
    # --------------------------------------------------------

    final_score = max(
        0,
        min(
            100,
            int(score)
        )
    )

    # --------------------------------------------------------
    # RECOMMENDATIONS
    # --------------------------------------------------------

    recommendations = []

    if not linkedin_present:
        recommendations.append(
            "Consider adding a LinkedIn profile."
        )

    if not github_present:
        recommendations.append(
            "Consider adding a GitHub profile if relevant to your role."
        )

    if not detected_sections["skills"]:
        recommendations.append(
            "Add a clearly labelled Skills section."
        )

    if not detected_sections["experience"]:
        recommendations.append(
            "Add a clearly labelled Experience section."
        )

    if not detected_sections["projects"]:
        recommendations.append(
            "Add a Projects section with measurable contributions."
        )

    if action_count < 4:
        recommendations.append(
            "Use more strong action verbs such as developed, implemented, optimized and deployed."
        )

    if number_count < 3:
        recommendations.append(
            "Add measurable results using numbers, percentages or metrics."
        )

    if skill_count < 6:
        recommendations.append(
            "Add relevant technical skills and industry keywords."
        )

    return {
        "ats_score": final_score,
        "breakdown": breakdown,
        "detected_skills": sorted(
            set(detected_skills)
        ),
        "recommendations": recommendations
    }


# ============================================================
# RESUME ANALYZER
# ============================================================

def _decode_text_bytes(raw: bytes) -> str:
    if raw.startswith((b"\xff\xfe", b"\xfe\xff")):
        try:
            return raw.decode("utf-16")
        except UnicodeDecodeError:
            pass
    for enc in ("utf-8", "latin-1"):
        try:
            return raw.decode(enc)
        except UnicodeDecodeError:
            continue
    return raw.decode("utf-8", errors="ignore")


def _extract_rtf_text(rtf_str: str) -> str:
    cleaned = re.sub(
        r"\{\\(?:fonttbl|colortbl|stylesheet|info|\*)[^{}]*\}",
        " ",
        rtf_str,
    )
    cleaned = re.sub(r"\\par[d]?|\\line", "\n", cleaned)
    cleaned = re.sub(r"\\[a-zA-Z]+-?\d* ?", "", cleaned)
    cleaned = cleaned.replace("{", "").replace("}", "")
    return re.sub(r"[ \t]+", " ", cleaned).strip()


def _extract_odt_text(path: str) -> str:
    with zipfile.ZipFile(path, "r") as zf:
        xml_bytes = zf.read("content.xml")
    root = ET.fromstring(xml_bytes)
    parts = [elem.text for elem in root.iter() if elem.text and elem.text.strip()]
    return "\n".join(parts)


@app.post("/analyze-resume")
async def analyze_resume(
    file: UploadFile = File(...),
    user_email: str | None = Form(None),
    current_email: str = Depends(get_current_user_email),
):

    path = None

    try:

        ext = os.path.splitext(
            file.filename or ""
        )[1].lower()

        with tempfile.NamedTemporaryFile(
            delete=False,
            suffix=ext
        ) as tmp:

            content = await file.read()

            tmp.write(content)

            path = tmp.name

        text = ""

        # ----------------------------------------------------
        # PDF
        # ----------------------------------------------------

        if ext == ".pdf":

            with open(
                path,
                "rb"
            ) as f:

                pdf = PyPDF2.PdfReader(
                    f
                )

                for page in pdf.pages:

                    page_text = page.extract_text()

                    if page_text:

                        text += (
                            page_text
                            + "\n"
                        )

        # ----------------------------------------------------
        # DOCX
        # ----------------------------------------------------

        elif ext == ".docx":

            doc = Document(
                path
            )

            for para in doc.paragraphs:

                text += (
                    para.text
                    + "\n"
                )

        # ----------------------------------------------------
        # TXT
        # ----------------------------------------------------

        elif ext == ".txt":

            text = _decode_text_bytes(content)

        # ----------------------------------------------------
        # JSON
        # ----------------------------------------------------

        elif ext == ".json":

            raw_json = _decode_text_bytes(content)
            try:
                parsed = json.loads(raw_json)
                text = json.dumps(parsed, indent=2)
            except Exception:
                text = raw_json

        # ----------------------------------------------------
        # RTF
        # ----------------------------------------------------

        elif ext == ".rtf":

            text = _extract_rtf_text(_decode_text_bytes(content))

        # ----------------------------------------------------
        # ODT
        # ----------------------------------------------------

        elif ext == ".odt":

            text = _extract_odt_text(path)

        # ----------------------------------------------------
        # IMAGE
        # ----------------------------------------------------

        elif ext in [
            ".jpg",
            ".jpeg",
            ".png"
        ]:

            ocr_reader = get_ocr_reader()
            result = await asyncio.to_thread(
                ocr_reader.readtext,
                path
            )

            text = "\n".join(
                [
                    r[1]
                    for r in result
                ]
            )

        else:

            return {
                "error":
                "Unsupported format"
            }

        # ----------------------------------------------------
        # BASIC TEXT VALIDATION
        # ----------------------------------------------------

        if len(
            text.strip()
        ) < 20:

            return {
                "error":
                "Could not extract text from resume"
            }

        # ----------------------------------------------------
        # CALCULATE ATS SCORE
        # ----------------------------------------------------

        ats_result = calculate_ats_score(
            text
        )

        ats_score = ats_result[
            "ats_score"
        ]

        # ----------------------------------------------------
        # AI ANALYSIS
        #
        # IMPORTANT:
        # Mistral does NOT calculate the ATS score anymore.
        # Python has already calculated it.
        # ----------------------------------------------------

        prompt = f"""
You are an expert resume reviewer.

Analyze the following resume.

Resume:

{text[:6000]}

The ATS quality score has already been calculated
by a deterministic scoring system.

ATS SCORE:
{ats_score}/100

ATS SCORE BREAKDOWN:
{ats_result["breakdown"]}

Detected technical skills:
{ats_result["detected_skills"]}

Provide:

1. Strengths
2. Weaknesses
3. Improvements
4. Missing Skills
5. ATS Compatibility Explanation

IMPORTANT:
Do NOT generate another ATS score.
Do NOT change the provided ATS score.

Explain why the resume received the calculated score
and give practical improvements.
"""

        response = await asyncio.to_thread(
            ollama.chat,
            model="mistral",
            messages=[
                {
                    "role": "user",
                    "content": prompt
                }
            ],
            stream=False
        )

        ai_analysis = response[
            "message"
        ]["content"]

        # ----------------------------------------------------
        # SAVE RESUME ANALYSIS HISTORY
        # ----------------------------------------------------

        db = SessionLocal()

        try:

            history_item = ResumeAnalysisHistory(
                user_email=current_email,
                filename=file.filename,
                ats_score=ats_score,
                detected_skills=",".join(
                    ats_result["detected_skills"]
                ),
                recommendations="|||".join(
                    ats_result["recommendations"]
                ),
                analysis=ai_analysis,
                date=datetime.now().strftime(
                    "%Y-%m-%d %H:%M:%S"
                )
            )

            db.add(history_item)
            update_practice_streak(db, current_email)
            db.commit()

        finally:

            db.close()

        # ----------------------------------------------------
        # FINAL RESPONSE
        # ----------------------------------------------------

        return {
            "ats_score": ats_score,
            "ats_breakdown": ats_result["breakdown"],
            "detected_skills": ats_result["detected_skills"],
            "recommendations": ats_result["recommendations"],
            "analysis": ai_analysis,
            "resume_text": text
        }

    except Exception as e:

        return {
            "error":
            str(e)
        }

    finally:

        try:

            if path:

                os.unlink(path)

        except:

            pass


# ============================================================
# SAVE HISTORY
# ============================================================

@app.post("/save-history")
def save_history(
    req: HistoryRequest,
    current_email: str = Depends(get_current_user_email),
):

    db = SessionLocal()

    try:

        item = InterviewHistory(
            user_email=current_email,
            company=req.company,
            role=req.role,
            confidence=req.confidence,
            fillers=req.fillers,
            hireability=req.hireability,
            date=req.date
        )

        db.add(item)
        update_practice_streak(db, current_email)
        db.commit()

        return {
            "message": "saved"
        }

    finally:

        db.close()


# ============================================================
# GET HISTORY
# ============================================================

@app.get("/history")
def get_history(
    user_email: str | None = None,
    limit: int = Query(50, ge=1, le=200),
    offset: int = Query(0, ge=0),
    current_email: str = Depends(get_current_user_email),
):

    db = SessionLocal()

    try:

        result = []

        # Enforce strict user isolation using authenticated token identity
        normalized_email = current_email

        # ====================================================
        # INTERVIEW HISTORY
        # ====================================================

        interview_rows = (
            db.query(InterviewHistory)
            .filter(InterviewHistory.user_email == normalized_email)
            .order_by(InterviewHistory.id.desc())
            .offset(offset)
            .limit(limit)
            .all()
        )

        for r in interview_rows:

            company = r.company or ""
            role = r.role or ""

            if company == "Aptitude & Skills Test":

                history_type = "test"

            elif company == "Mock Interview":

                history_type = "mock_interview"

            else:

                history_type = "company_interview"

            result.append({
                "id": r.id,
                "type": history_type,
                "company": company,
                "role": role,
                "confidence": r.confidence,
                "fillers": r.fillers,
                "hireability": r.hireability,
                "date": r.date
            })

        # ====================================================
        # RESUME HISTORY
        # ====================================================

        resume_rows = (
            db.query(ResumeAnalysisHistory)
            .filter(ResumeAnalysisHistory.user_email == normalized_email)
            .order_by(ResumeAnalysisHistory.id.desc())
            .offset(offset)
            .limit(limit)
            .all()
        )

        for r in resume_rows:

            result.append({
                "id": r.id,
                "type": "resume_analysis",
                "filename": r.filename,
                "ats_score": r.ats_score,
                "detected_skills": (
                    r.detected_skills.split(",")
                    if r.detected_skills
                    else []
                ),
                "recommendations": (
                    r.recommendations.split("|||")
                    if r.recommendations
                    else []
                ),
                "analysis": r.analysis or "",
                "date": r.date
            })

        # ====================================================
        # SORT BY DATE
        # ====================================================

        result.sort(
            key=lambda x: x.get("date", ""),
            reverse=True
        )

        return result[:limit]

    finally:

        db.close()
# ============================================================
# GET RESUME ANALYSIS HISTORY
# ============================================================

@app.get("/resume-history")
def get_resume_history(
    limit: int = Query(50, ge=1, le=200),
    offset: int = Query(0, ge=0),
    current_email: str = Depends(get_current_user_email),
):

    db = SessionLocal()

    try:

        rows = (
            db.query(ResumeAnalysisHistory)
            .filter(ResumeAnalysisHistory.user_email == current_email)
            .order_by(ResumeAnalysisHistory.id.desc())
            .offset(offset)
            .limit(limit)
            .all()
        )

        result = []

        for r in rows:

            result.append({
                "id": r.id,
                "filename": r.filename,
                "ats_score": r.ats_score,
                "detected_skills": (
                    r.detected_skills.split(",")
                    if r.detected_skills
                    else []
                ),
                "recommendations": (
                    r.recommendations.split("|||")
                    if r.recommendations
                    else []
                ),
                "analysis": r.analysis or "",
                "date": r.date
            })

        return result

    finally:

        db.close()

# ============================================================
# JOB MATCH
# ============================================================

class JobMatchRequest(BaseModel):
    resume_text: str
    job_description: str


def calculate_job_match(
    resume_text: str,
    job_description: str
):

    resume_lower = resume_text.lower()
    job_lower = job_description.lower()

    # --------------------------------------------------------
    # Common technical skills / keywords
    # --------------------------------------------------------

    common_skills = [
        "python",
        "java",
        "javascript",
        "typescript",
        "c++",
        "c#",
        "sql",
        "html",
        "css",
        "react",
        "flutter",
        "dart",
        "node.js",
        "nodejs",
        "fastapi",
        "django",
        "flask",
        "tensorflow",
        "pytorch",
        "machine learning",
        "deep learning",
        "artificial intelligence",
        "nlp",
        "computer vision",
        "opencv",
        "git",
        "github",
        "docker",
        "aws",
        "azure",
        "gcp",
        "firebase",
        "mongodb",
        "mysql",
        "postgresql",
        "sql/nosql",
        "rest api",
        "api",
        "linux",
        "agile",
        "scrum",
        "communication",
        "problem solving",
    ]

    # --------------------------------------------------------
    # Detect skills required by job description
    # --------------------------------------------------------

    job_required_skills = []

    for skill in common_skills:

        if skill in job_lower:

            job_required_skills.append(skill)

    job_required_skills = sorted(
        set(job_required_skills)
    )

    # --------------------------------------------------------
    # Detect matching skills in resume
    # --------------------------------------------------------

    matched_skills = []

    for skill in job_required_skills:

        if skill in resume_lower:

            matched_skills.append(skill)

    matched_skills = sorted(
        set(matched_skills)
    )

    # --------------------------------------------------------
    # Missing skills
    # --------------------------------------------------------

    missing_skills = [
        skill
        for skill in job_required_skills
        if skill not in matched_skills
    ]

    # --------------------------------------------------------
    # Skill match percentage
    # --------------------------------------------------------

    if job_required_skills:

        skill_match_percentage = int(
            (
                len(matched_skills)
                /
                len(job_required_skills)
            ) * 100
        )

    else:

        skill_match_percentage = 0

    # --------------------------------------------------------
    # Keyword matching
    # --------------------------------------------------------

    job_words = set(
        re.findall(
            r'\b[a-zA-Z][a-zA-Z0-9+#.-]{2,}\b',
            job_lower
        )
    )

    resume_words = set(
        re.findall(
            r'\b[a-zA-Z][a-zA-Z0-9+#.-]{2,}\b',
            resume_lower
        )
    )

    # Remove common English words
    stop_words = {
        "the",
        "and",
        "for",
        "with",
        "from",
        "this",
        "that",
        "are",
        "you",
        "your",
        "our",
        "will",
        "have",
        "has",
        "been",
        "was",
        "were",
        "they",
        "their",
        "into",
        "about",
        "using",
        "work",
        "working",
        "looking",
        "strong",
        "skills",
        "experience",
        "years",
        "required",
        "requirements",
        "knowledge",
        "ability",
        "good",
        "excellent",
        "role",
        "developer",
    }

    job_keywords = {
        word
        for word in job_words
        if word not in stop_words
    }

    matched_keywords = (
        job_keywords
        & resume_words
    )

    if job_keywords:

        keyword_match_percentage = int(
            (
                len(matched_keywords)
                /
                len(job_keywords)
            ) * 100
        )

    else:

        keyword_match_percentage = 0

    # --------------------------------------------------------
    # Overall Job Match Score
    #
    # Skills = 70%
    # Keywords = 30%
    # --------------------------------------------------------

    job_match_score = int(
        (
            skill_match_percentage * 0.70
        )
        +
        (
            keyword_match_percentage * 0.30
        )
    )

    # --------------------------------------------------------
    # Recommendations
    # --------------------------------------------------------

    recommendations = []

    if missing_skills:

        recommendations.append(
            "Consider adding these relevant skills "
            "if you genuinely possess them: "
            + ", ".join(missing_skills)
        )

    if skill_match_percentage < 60:

        recommendations.append(
            "Your resume is missing several skills "
            "mentioned in the job description."
        )

    if keyword_match_percentage < 60:

        recommendations.append(
            "Add relevant keywords from the job description "
            "to your resume where they accurately reflect "
            "your experience."
        )

    if not recommendations:

        recommendations.append(
            "Your resume matches the job description well. "
            "Keep the skills and keywords relevant and "
            "accurate."
        )

    return {
        "job_match_score": job_match_score,

        "skill_match_percentage":
            skill_match_percentage,

        "keyword_match_percentage":
            keyword_match_percentage,

        "job_required_skills":
            job_required_skills,

        "matched_skills":
            matched_skills,

        "missing_skills":
            missing_skills,

        "recommendations":
            recommendations,
    }


# ============================================================
# CALCULATE JOB MATCH ENDPOINT
# ============================================================

@app.post("/calculate-job-match")
def calculate_job_match_endpoint(
    req: JobMatchRequest,
    _current_email: str = Depends(get_current_user_email),
):

    if not req.resume_text.strip():

        raise HTTPException(
            status_code=400,
            detail="Resume text is required."
        )

    if not req.job_description.strip():

        raise HTTPException(
            status_code=400,
            detail="Job description is required."
        )

    try:

        result = calculate_job_match(
            req.resume_text,
            req.job_description
        )

        return result

    except Exception as e:

        raise HTTPException(
            status_code=500,
            detail=f"Job match analysis failed: {str(e)}"
        )