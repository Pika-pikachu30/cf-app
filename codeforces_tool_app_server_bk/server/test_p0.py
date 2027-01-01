import os
import tempfile
from datetime import datetime, timedelta, timezone
from unittest.mock import patch

import jwt
import pytest
from fastapi.testclient import TestClient

# Point DB to an isolated temp SQLite file before importing app/database
_tmp_db = tempfile.NamedTemporaryFile(suffix=".db", delete=False)
_tmp_db.close()
os.environ["DATABASE_URL"] = f"sqlite:///{_tmp_db.name}"
os.environ["SECRET_KEY"] = "test-secret-key-for-p0-suite-32bytes!"
os.environ["GEMINI_API_KEY"] = ""

import ai_service  # noqa: E402
import auth  # noqa: E402
from main import app  # noqa: E402

client = TestClient(app)


def test_health():
    res = client.get("/health")
    assert res.status_code == 200
    assert res.json() == {"status": "ok"}


def test_register_validation_and_duplicate():
    # Invalid email
    r1 = client.post("/register", json={"email": "not-an-email", "password": "password123"})
    assert r1.status_code == 422

    # Short password
    r2 = client.post("/register", json={"email": "user@example.com", "password": "123"})
    assert r2.status_code == 422

    # Valid registration
    r3 = client.post("/register", json={"email": "Alice@Example.com", "password": "password123"})
    assert r3.status_code == 201

    # Duplicate email (case-insensitive)
    r4 = client.post("/register", json={"email": "alice@example.com", "password": "password123"})
    assert r4.status_code == 400
    assert r4.json()["detail"] == "User already exists"


def test_login_jwt_and_authenticated_save_handle():
    # Wrong password
    bad = client.post("/login", json={"email": "alice@example.com", "password": "wrong"})
    assert bad.status_code == 401

    # Valid login
    res = client.post("/login", json={"email": "alice@example.com", "password": "password123"})
    assert res.status_code == 200
    body = res.json()
    token = body["token"]
    assert token
    assert body["email"] == "alice@example.com"
    assert body["handle"] is None

    # Verify JWT claims include exp & iat
    payload = jwt.decode(token, auth.SECRET_KEY, algorithms=[auth.ALGORITHM])
    assert payload["sub"] == "alice@example.com"
    assert "exp" in payload and "iat" in payload

    # Unauthenticated /save_handle MUST fail with 401
    unauth = client.post("/save_handle", json={"handle": "tourist"})
    assert unauth.status_code == 401

    # Tampered token MUST fail with 401
    tampered = client.post(
        "/save_handle",
        json={"handle": "tourist"},
        headers={"Authorization": "Bearer invalid.jwt.token"},
    )
    assert tampered.status_code == 401

    # Expired token MUST fail with 401
    expired_token = jwt.encode(
        {
            "sub": "alice@example.com",
            "exp": datetime.now(timezone.utc) - timedelta(minutes=5),
        },
        auth.SECRET_KEY,
        algorithm=auth.ALGORITHM,
    )
    exp_res = client.get("/me", headers={"Authorization": f"Bearer {expired_token}"})
    assert exp_res.status_code == 401

    # Authenticated /save_handle succeeds and persists
    headers = {"Authorization": f"Bearer {token}"}
    save = client.post("/save_handle", json={"handle": "  tourist  "}, headers=headers)
    assert save.status_code == 200
    assert save.json()["handle"] == "tourist"

    # /me returns persisted handle
    me = client.get("/me", headers=headers)
    assert me.status_code == 200
    assert me.json() == {"email": "alice@example.com", "handle": "tourist"}


def test_ai_routes_require_auth_and_handle_missing_key():
    # No token -> 401
    r = client.post("/ai/problem-summary", json={"name": "Watermelon", "contestId": 4, "index": "A"})
    assert r.status_code == 401

    # With token but missing GEMINI_API_KEY -> clean 503
    login = client.post("/login", json={"email": "alice@example.com", "password": "password123"})
    token = login.json()["token"]
    headers = {"Authorization": f"Bearer {token}"}

    r2 = client.post(
        "/ai/problem-summary",
        json={"name": "Watermelon", "contestId": 4, "index": "A"},
        headers=headers,
    )
    assert r2.status_code == 503
    assert "GEMINI_API_KEY" in r2.json()["detail"]


def test_gemini_history_roles_and_no_duplicate_user_turn():
    history = [
        {"role": "model", "text": "Hello! What have you tried?"},
        {"role": "user", "text": "I tried greedy"},
        {"role": "model", "text": "Think about a counterexample."},
    ]
    contents = ai_service.build_gemini_contents(history, "Maybe DP instead?")
    # Leading model greeting dropped, roles alternate strictly user -> model -> user
    assert [c["role"] for c in contents] == ["user", "model", "user"]
    assert contents[-1]["parts"][0]["text"] == "Maybe DP instead?"

    # Even if caller accidentally included the final user prompt in history, do not duplicate
    dup_history = history + [{"role": "user", "text": "Maybe DP instead?"}]
    contents_dedup = ai_service.build_gemini_contents(dup_history, "Maybe DP instead?")
    assert [c["role"] for c in contents_dedup] == ["user", "model", "user"]
    assert contents_dedup[-1]["parts"][0]["text"] == "Maybe DP instead?"


def test_ai_hint_and_contest_strategy_with_mocked_gemini():
    login = client.post("/login", json={"email": "alice@example.com", "password": "password123"})
    headers = {"Authorization": f"Bearer {login.json()['token']}"}

    captured = {}

    def fake_call_gemini(*, system_instruction, user_message, history=None, timeout=30):
        captured["system_instruction"] = system_instruction
        captured["user_message"] = user_message
        captured["history"] = history
        return "[Source: Internal Knowledge] Try sorting the array first."

    with patch("ai_service.call_gemini", side_effect=fake_call_gemini):
        res = client.post(
            "/ai/hint",
            json={
                "problemName": "Two Buttons",
                "contestId": 520,
                "index": "B",
                "tags": ["bfs", "greedy"],
                "rating": 1400,
                "userQuery": "I am stuck on BFS",
                "history": [
                    {"role": "model", "text": "What have you tried?"},
                    {"role": "user", "text": "Forward simulation"},
                    {"role": "model", "text": "What if you work backwards?"},
                ],
            },
            headers=headers,
        )
        assert res.status_code == 200
        assert "Try sorting" in res.json()["reply"]
        assert len(captured["history"]) == 3
        assert captured["user_message"] == "I am stuck on BFS"

        strat = client.post(
            "/ai/contest-strategy",
            json={
                "handle": "tourist",
                "contestId": 1900,
                "analysis": {
                    "solved_first": {"problem": "A", "minutes": 5},
                    "failed_difficulties": {"1600": 2},
                    "mistakes": {"WRONG_ANSWER": 2},
                    "contest_info": {"rank": 42, "rating_change": 55, "new_rating": 1700},
                },
            },
            headers=headers,
        )
        assert strat.status_code == 200
        # Ensure contest_info was passed (NOT null!)
        assert "'rank': 42" in captured["user_message"]


def test_recommendations_bounds_check():
    candidates = [
        {"contestId": 1900, "index": "A", "name": "Cover in Water", "rating": 800, "tags": ["greedy"]},
        {"contestId": 1900, "index": "B", "name": "Laura and Operations", "rating": 900, "tags": ["dp"]},
    ]
    # Include out-of-bounds and duplicate indices from LLM
    fake_json = '[{"index": 1, "reason": "Good DP"}, {"index": 99, "reason": "Hallucinated"}, {"index": 1, "reason": "Dup"}]'
    with patch("ai_service.call_gemini", return_value=fake_json):
        selected = ai_service.generate_recommendations(candidates, ["dp"], 900)
    assert len(selected) == 1
    assert selected[0]["name"] == "Laura and Operations"
    assert selected[0]["aiReason"] == "Good DP"


def test_fft_calculator_carrot_performance_and_icpc_penalty():
    import predictor

    # Build an ICPC-style pool where 40 users tie on 3 points, ordered strictly by penalty
    standings = []
    for i in range(50):
        pts = 4.0 if i < 10 else 3.0
        pen = 10 + i * 5
        rating = 1900 - i * 15
        standings.append((f"u{i}", pts, pen, rating))

    # Fast 3-problem solver (penalty=12) vs slow 3-problem solver (penalty=400), same rating 1400
    standings.append(("fast_solver", 3.0, 12, 1400))
    standings.append(("slow_solver", 3.0, 400, 1400))

    calc = predictor.CodeforcesRatingCalculator(standings)
    by_party = {c.party: c for c in calc.contestants}

    fast = by_party["fast_solver"]
    slow = by_party["slow_solver"]

    # ICPC penalty tie-breaking: fast_solver must rank far better & gain more than slow_solver
    assert fast.rank < slow.rank
    assert fast.delta > slow.delta

    # True Carrot Performance Rating must be MUCH higher than newRating when gaining strongly
    fast_perf = calc.calc_performance(fast)
    assert fast_perf > fast.rating + fast.delta
    # And for slow_solver who underperformed, performance < newRating
    slow_perf = calc.calc_performance(slow)
    assert slow_perf < slow.rating + slow.delta


def test_predict_contest_rating_endpoint_with_mocked_standings():
    import predictor

    fake_bundle = {
        "contestName": "Codeforces Round 999 (Div. 3)",
        "rows": [
            {"rank": i + 1, "points": float(5 - i // 10), "penalty": i * 3, "party": {"members": [{"handle": f"user{i}"}]}}
            for i in range(40)
        ],
        "ratingsByHandle": {f"user{i}": 1600 - i * 15 for i in range(40)},
    }

    with patch.object(predictor, "_fetch_contest_standings_bundle", return_value=fake_bundle):
        # Auto-lookup handle user2
        res = client.post(
            "/predict-contest-rating",
            json={"contestId": 1999, "currentRating": 1200, "handle": "user2"},
        )
        assert res.status_code == 200
        body = res.json()
        assert body["exact"] is True
        assert body["resolvedRank"] == 3
        assert body["delta"] > 0
        # Performance must exceed newRating for a big overperformance
        assert body["performance"] > body["newRating"]


def test_gemini_503_triggers_automatic_model_fallback():
    ai_service.reset_model_cooldowns()

    class FakeResp:
        def __init__(self, status_code, body):
            self.status_code = status_code
            self._body = body
            self.text = str(body)

        def json(self):
            return self._body

    called_urls = []

    def fake_post(url, params=None, json=None, timeout=None):
        called_urls.append((url, timeout))
        if "gemini-helium" in url:
            return FakeResp(
                503,
                {"error": {"message": "This model is currently experiencing high demand."}},
            )
        return FakeResp(
            200,
            {
                "candidates": [
                    {
                        "content": {
                            "parts": [
                                {"text": "internal thought", "thought": True},
                                {"text": "Fallback answer worked!"},
                            ]
                        }
                    }
                ]
            },
        )

    old_key = os.environ.get("GEMINI_API_KEY")
    old_model = os.environ.get("GEMINI_MODEL")
    try:
        os.environ["GEMINI_API_KEY"] = "test-live-key"
        os.environ["GEMINI_MODEL"] = "gemini-helium"
        with patch("ai_service.requests.post", side_effect=fake_post):
            # Call 1: tries helium (12s fast timeout), gets 503 -> cools down helium -> falls back to hydrogen
            reply1 = ai_service.call_gemini(
                system_instruction="Coach",
                user_message="How am I doing?",
            )
            assert reply1 == "Fallback answer worked!"
            assert len(called_urls) == 2
            assert "gemini-helium" in called_urls[0][0]
            assert called_urls[0][1] == (5.0, 12.0)
            assert "gemini-4-hydrogen" in called_urls[1][0]

            # Call 2 (within 60s cooldown): skips helium completely and hits hydrogen directly!
            called_urls.clear()
            reply2 = ai_service.call_gemini(
                system_instruction="Coach",
                user_message="Next question?",
            )
            assert reply2 == "Fallback answer worked!"
            assert len(called_urls) == 1
            assert "gemini-4-hydrogen" in called_urls[0][0]
    finally:
        ai_service.reset_model_cooldowns()
        if old_key is None:
            os.environ.pop("GEMINI_API_KEY", None)
        else:
            os.environ["GEMINI_API_KEY"] = old_key
        if old_model is None:
            os.environ.pop("GEMINI_MODEL", None)
        else:
            os.environ["GEMINI_MODEL"] = old_model


def test_ai_contest_strategy_sse_stream_endpoint():
    login = client.post("/login", json={"email": "alice@example.com", "password": "password123"})
    headers = {"Authorization": f"Bearer {login.json()['token']}"}

    def fake_stream(*args, **kwargs):
        yield "- Start fast on A and B\n"
        yield "- Practice greedy edge cases"

    with patch("ai_service.stream_contest_strategy", side_effect=fake_stream):
        res = client.post(
            "/ai/contest-strategy/stream",
            json={
                "handle": "tourist",
                "contestId": 1950,
                "analysis": {"contest_info": {"rank": 10}},
            },
            headers=headers,
        )
        assert res.status_code == 200
        assert "text/event-stream" in res.headers["content-type"]
        body = res.text
        assert '"chunk": "- Start fast on A and B\\n"' in body
        assert '"chunk": "- Practice greedy edge cases"' in body
        assert '"done": true' in body


def test_stream_gemini_failover_and_cooldown_on_503():
    ai_service.reset_model_cooldowns()

    class FakeStreamResp:
        def __init__(self, status_code, lines=None, body=None):
            self.status_code = status_code
            self._lines = lines or []
            self._body = body or {}
            self.text = str(self._body)

        def json(self):
            return self._body

        def iter_lines(self, decode_unicode=True):
            for line in self._lines:
                yield line

        def close(self):
            pass

    called_models = []

    def fake_post(url, params=None, json=None, timeout=None, stream=False):
        called_models.append(url)
        if "gemini-helium" in url:
            return FakeStreamResp(
                503,
                body={"error": {"message": "High demand"}},
            )
        return FakeStreamResp(
            200,
            lines=[
                'data: {"candidates":[{"content":{"parts":[{"text":"internal","thought":true}]}}]}',
                'data: {"candidates":[{"content":{"parts":[{"text":"Hello "}]}}]}',
                'data: {"candidates":[{"content":{"parts":[{"text":"world!"}]}}]}',
            ],
        )

    old_key = os.environ.get("GEMINI_API_KEY")
    old_model = os.environ.get("GEMINI_MODEL")
    try:
        os.environ["GEMINI_API_KEY"] = "test-live-key"
        os.environ["GEMINI_MODEL"] = "gemini-helium"
        with patch("ai_service.requests.post", side_effect=fake_post):
            chunks = list(
                ai_service.stream_gemini(
                    system_instruction="Coach",
                    user_message="Hi",
                )
            )
            assert chunks == ["Hello ", "world!"]
            assert len(called_models) == 2
            assert "gemini-helium" in called_models[0]
            assert "gemini-4-hydrogen" in called_models[1]
    finally:
        ai_service.reset_model_cooldowns()
        if old_key is None:
            os.environ.pop("GEMINI_API_KEY", None)
        else:
            os.environ["GEMINI_API_KEY"] = old_key
        if old_model is None:
            os.environ.pop("GEMINI_MODEL", None)
        else:
            os.environ["GEMINI_MODEL"] = old_model




