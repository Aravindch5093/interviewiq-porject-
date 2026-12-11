"""Locust baseline load test script for InterviewIQ (100 users, 1 minute).

Run:
    locust -f locustfile.py --host=http://127.0.0.1:8000 --users 100 --spawn-rate 20 --run-time 1m --headless
"""

import os
from datetime import datetime
from locust import HttpUser, between, task


class InterviewIQUser(HttpUser):
    wait_time = between(0.1, 0.5)
    test_email = os.getenv("TEST_EMAIL", "loadtest@example.com")
    test_password = os.getenv("TEST_PASSWORD", "StrongPass1!")
    headers = {}

    def on_start(self):
        resp = self.client.post(
            "/login",
            json={"email": self.test_email, "password": self.test_password},
        )
        if resp.status_code == 200:
            token = resp.json().get("access_token", "")
            if token:
                self.headers = {"Authorization": f"Bearer {token}"}

    @task(4)
    def job_match(self):
        self.client.post(
            "/calculate-job-match",
            headers=self.headers,
            json={
                "resume_text": (
                    "Jane Doe | Python FastAPI Flutter Dart SQL Docker AWS Git REST API "
                    "Developed backend services improving latency by 40%."
                ),
                "job_description": (
                    "Seeking Python FastAPI engineer with SQL, Docker, AWS, and Git."
                ),
            },
        )

    @task(3)
    def get_history(self):
        self.client.get(
            f"/history?user_email={self.test_email}",
            headers=self.headers,
            name="/history",
        )

    @task(2)
    def get_resume_history(self):
        self.client.get("/resume-history", headers=self.headers)

    @task(1)
    def save_history(self):
        self.client.post(
            "/save-history",
            headers=self.headers,
            json={
                "user_email": self.test_email,
                "company": "LoadTest Corp",
                "role": "Backend Engineer",
                "confidence": 85,
                "fillers": 1,
                "hireability": 90,
                "date": datetime.now().strftime("%Y-%m-%d %H:%M:%S"),
            },
        )
