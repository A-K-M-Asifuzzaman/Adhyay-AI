"""Phase 0E regression tests. SDK I/O mocked; PostgreSQL is real and isolated."""

# Imported pytest fixtures are intentionally named by test function parameters.
# ruff: noqa: F811

import asyncio
import copy
import json
import time
from uuid import uuid4

import httpx
import pytest
from fastapi import Request
from fastapi.testclient import TestClient
from pydantic import ValidationError
from sqlalchemy import func, select
from sqlalchemy.orm import Session

from contracts.build import ROOT
from services.api.app import create_app
from services.api.firebase_identity import FirebaseVerifier, auth
from services.api.grounding import DeterministicTutor
from services.api.identity import InvalidToken, Principal
from services.api.responses import ApiError
from services.api.settings import Settings
from services.api.sources import TutorSessionRow, TutorTurnRow
from services.api.tests.test_slice import (  # noqa: F401
    ASSET,
    BOOKS,
    SCOPE,
    URL,
    client,
    connection,
    create_session,
    create_turn,
    edit,
    engine,
    events,
    headers,
)


def test_contract_requests_match_runtime(client):
    for spec in json.loads((ROOT / "contracts/http/requests.json").read_text())["requests"][:8]:
        response = client.get(spec["path"], headers=headers())
        assert response.status_code == 200, response.text
    assert client.get(BOOKS, headers=headers()).json()["data"]["items"][0]["medium"] == "english"
    assert len(json.loads((ROOT / "contracts/http/audit-requirements.json").read_text())) == 19


@pytest.mark.parametrize("path", [ASSET, "/v1/tutor/turns/missing/events"])
def test_error_envelopes_on_binary_and_stream_routes(client, path):
    response = client.get(path)
    assert response.status_code == 401
    assert response.headers["www-authenticate"] == "Bearer"
    assert response.headers["content-type"].startswith("application/json")
    assert response.json()["error"]["code"] == "unauthenticated"


def test_missing_session_and_turn_keys(client):
    assert (
        client.post(
            "/v1/tutor/sessions", json={"scope": SCOPE}, headers={"Authorization": "Bearer test-a"}
        ).status_code
        == 422
    )
    sid = create_session(client).json()["data"]["id"]
    assert (
        client.post(
            f"/v1/tutor/sessions/{sid}/turns",
            json={"question": "q", "language": "en"},
            headers={"Authorization": "Bearer test-a"},
        ).status_code
        == 422
    )


@pytest.mark.parametrize(
    "change,code",
    [
        ({"chapter_ids": []}, 422),
        ({"chapter_ids": ["foreign-chapter"]}, 404),
        ({"revision_id": "stale"}, 404),
        ({"edition_id": "unavailable"}, 404),
        ({"medium": "bangla"}, 404),
    ],
)
def test_scope_errors_remain_closed(client, change, code):
    result = client.post(
        "/v1/tutor/sessions", json={"scope": {**SCOPE, **change}}, headers=headers()
    )
    assert result.status_code == code


def test_body_cannot_supply_identity(client):
    r = client.post(
        "/v1/tutor/sessions", json={"scope": SCOPE, "user_id": "victim"}, headers=headers()
    )
    assert r.status_code == 422
    r = client.post("/v1/tutor/sessions", json={"scope": SCOPE, "uid": "victim"})
    assert r.status_code == 401


@pytest.mark.parametrize(
    "changes",
    [
        {"env": "production"},
        {"env": "development", "firebase_project_id": "real-project"},
        {"auth_emulator_host": "0.0.0.0:9099"},
        {"auth_emulator_host": "localhost:9099"},
        {"auth_emulator_host": "127.0.0.1:99999"},
        {"auth_emulator_host": None},
        {"auth_mode": "firebase"},
        {"auth_mode": "disabled"},
    ],
)
def test_emulator_settings_cannot_escape_environment(changes):
    base = dict(
        env="test",
        database_url=URL,
        auth_mode="firebase_emulator",
        firebase_project_id="demo-adhyay-local",
        auth_emulator_host="127.0.0.1:9099",
    )
    with pytest.raises(ValidationError):
        Settings(**{**base, **changes})


def test_emulator_requires_explicit_environment():
    with pytest.raises(ValidationError):
        Settings(
            database_url=URL,
            auth_mode="firebase_emulator",
            firebase_project_id="demo-adhyay-local",
            auth_emulator_host="127.0.0.1:9099",
        )


def test_production_rejects_ambient_emulator_and_injected_verifiers(monkeypatch):
    monkeypatch.setenv("FIREBASE_AUTH_EMULATOR_HOST", "127.0.0.1:9099")
    with pytest.raises(ValueError):
        create_app(
            Settings(
                env="production",
                database_url=URL,
                auth_mode="firebase",
                firebase_project_id="adhyay-production",
            )
        )
    with pytest.raises(ValidationError):
        Settings.from_env(
            {
                "ADHYAY_ENV": "production",
                "ADHYAY_DATABASE_URL": URL,
                "FIREBASE_AUTH_EMULATOR_HOST": "127.0.0.1:9099",
            }
        )
    monkeypatch.delenv("FIREBASE_AUTH_EMULATOR_HOST")
    for env in ("development", "production"):
        with pytest.raises(ValueError, match="automated tests"):
            create_app(Settings(env=env, database_url=URL), lambda _: Principal("forged"))


@pytest.fixture
def sdk_verifier(monkeypatch):
    monkeypatch.setenv("FIREBASE_AUTH_EMULATOR_HOST", "127.0.0.1:9099")
    value = FirebaseVerifier(
        Settings(
            env="test",
            database_url=URL,
            auth_mode="firebase_emulator",
            firebase_project_id="demo-adhyay-local",
            auth_emulator_host="127.0.0.1:9099",
        )
    )
    yield value
    value.close()


def claims():
    now = int(time.time())
    return {"uid": "stable-user", "exp": now + 3600, "iat": now, "auth_time": now}


def test_official_sdk_verification_enables_revocation_check(sdk_verifier, monkeypatch):
    seen = {}

    def verify(token, **kwargs):
        seen.update(kwargs)
        return claims()

    monkeypatch.setattr(auth, "verify_id_token", verify)
    assert sdk_verifier("runtime.token.jwt").uid == "stable-user"  # JWT-shaped (three parts)
    assert seen == {"app": sdk_verifier.app, "check_revoked": True}


@pytest.mark.parametrize(
    "change",
    [
        {"exp": 1},
        {"exp": None},
        {"exp": "future"},
        {"exp": True},
        {"iat": 9999999999},
        {"auth_time": None},
        {"auth_time": -1},
    ],
)
def test_emulator_temporal_claims_are_checked(sdk_verifier, monkeypatch, change):
    monkeypatch.setattr(auth, "verify_id_token", lambda *a, **k: {**claims(), **change})
    with pytest.raises(InvalidToken):
        sdk_verifier("runtime.token.jwt")


def test_sdk_invalid_token_and_outage_are_not_logged(sdk_verifier, monkeypatch):
    def invalid(*a, **k):
        raise auth.InvalidIdTokenError("secret must not escape")

    monkeypatch.setattr(auth, "verify_id_token", invalid)
    with pytest.raises(InvalidToken) as exc:
        sdk_verifier("secret.secret.secret")
    assert "secret" not in str(exc.value)
    monkeypatch.setenv("FIREBASE_AUTH_EMULATOR_HOST", "127.0.0.1:9999")
    with pytest.raises(ApiError) as exc:
        sdk_verifier("secret.secret.secret")
    assert exc.value.status == 503 and "secret" not in str(exc.value)


@pytest.mark.parametrize("host", ["192.0.2.4", "10.0.2.2"])
def test_emulator_backend_rejects_nonloopback_even_with_forwarded_headers(monkeypatch, host):
    monkeypatch.setenv("FIREBASE_AUTH_EMULATOR_HOST", "127.0.0.1:9099")
    settings = Settings(
        env="test",
        database_url=URL,
        auth_mode="firebase_emulator",
        firebase_project_id="demo-adhyay-local",
        auth_emulator_host="127.0.0.1:9099",
    )
    with TestClient(create_app(settings), client=(host, 123)) as remote:
        response = remote.get("/health", headers={"X-Forwarded-For": "127.0.0.1"})
        assert response.status_code == 403 and response.json()["error"]["code"] == "forbidden"


@pytest.mark.parametrize(
    "mutation",
    ["quote", "sequence", "turn_id", "request_id", "terminal", "citation_event", "delta", "status"],
)
def test_corrupt_saved_stream_never_emits_verified_content(client, connection, mutation):
    sid = create_session(client).json()["data"]["id"]
    turn = create_turn(client, sid).json()["data"]
    with edit(connection) as db:
        row = db.get(TutorTurnRow, turn["id"])
        values = copy.deepcopy(row.events)
        if mutation == "quote":
            values[-1]["data"]["citations"][0]["quote"] = "forged"
        elif mutation == "status":
            values[0]["status"] = "live"
        elif mutation == "citation_event":
            next(e for e in values if e["event"] == "citation")["data"]["book_id"] = "wrong-book"
        elif mutation == "delta":
            next(e for e in values if e["event"] == "delta")["data"]["text"] = "false content"
        elif mutation == "terminal":
            values = []
        else:
            values[0][mutation] = 99 if mutation == "sequence" else "bad"
        row.events = values
    response = client.get(turn["events_path"], headers=headers())
    assert response.status_code == 503 and response.headers["content-type"].startswith(
        "application/json"
    )
    assert "verified_excerpt" not in response.text


def test_concurrent_duplicate_turns_and_cross_session_key_scope(engine):
    uid = f"phase0e-{uuid4()}"

    class Slow(DeterministicTutor):
        async def generate(self, *args):
            await asyncio.sleep(0.05)
            return await super().generate(*args)

    settings = Settings(env="test", database_url=URL, demo_enabled=True)
    app = create_app(settings, lambda _: Principal(uid), Slow())
    try:
        with TestClient(app) as c:
            sid = create_session(c).json()["data"]["id"]

            async def concurrent():
                async with httpx.AsyncClient(
                    transport=httpx.ASGITransport(app=app), base_url="http://test"
                ) as ac:

                    async def post():
                        return await ac.post(
                            f"/v1/tutor/sessions/{sid}/turns",
                            json={"question": "What does evaporation do?", "language": "en"},
                            headers=headers(),
                        )

                    return await asyncio.gather(post(), post())

            one, two = asyncio.run(concurrent())
            assert one.status_code == two.status_code == 202, (one.text, two.text)
            assert one.json() == two.json()
            assert create_turn(c, sid, key="slice-key-0001").json() == one.json()
            assert create_turn(c, sid, key="slice-key-0001", question="conflict").status_code == 409
            sid2 = create_session(c, key="other-session-0001").json()["data"]["id"]
            assert create_turn(c, sid2, key="slice-key-0001").status_code == 202
            with Session(engine) as db:
                assert (
                    db.scalar(
                        select(func.count())
                        .select_from(TutorTurnRow)
                        .where(TutorTurnRow.session_id.in_([sid, sid2]))
                    )
                    == 2
                )
    finally:
        with engine.begin() as db:
            sessions = select(TutorSessionRow.id).where(TutorSessionRow.owner_uid == uid)
            db.execute(TutorTurnRow.__table__.delete().where(TutorTurnRow.session_id.in_(sessions)))
            db.execute(TutorSessionRow.__table__.delete().where(TutorSessionRow.owner_uid == uid))


def test_stream_disconnect_resume(client, connection, monkeypatch):
    sid = create_session(client).json()["data"]["id"]
    accepted = create_turn(client, sid)
    path = accepted.json()["data"]["events_path"]
    original = events(client, path)
    calls = 0

    async def disconnect(self):
        nonlocal calls
        calls += 1
        return calls > 2

    with monkeypatch.context() as m:
        m.setattr(Request, "is_disconnected", disconnect)
        partial = events(client, path)
    assert len(partial) == 2
    assert partial + events(client, path, **{"Last-Event-ID": "2"}) == original
    assert create_turn(client, sid).json() == accepted.json()
    with edit(connection) as db:
        assert db.scalar(select(func.count()).select_from(TutorTurnRow)) == 1


@pytest.fixture
def signed_sdk(monkeypatch):
    """Real SDK/RS256 validation; only certificate/user transport is mocked offline."""
    from datetime import datetime, timedelta, timezone
    from cryptography import x509
    from cryptography.hazmat.primitives import hashes, serialization
    from cryptography.hazmat.primitives.asymmetric import rsa
    from cryptography.x509.oid import NameOID
    from firebase_admin import credentials, _auth_client, _token_gen
    from google.auth.credentials import AnonymousCredentials
    from types import SimpleNamespace

    monkeypatch.delenv("FIREBASE_AUTH_EMULATOR_HOST", raising=False)
    monkeypatch.setattr(
        credentials.ApplicationDefault, "get_credential", lambda self: AnonymousCredentials()
    )
    key = rsa.generate_private_key(public_exponent=65537, key_size=2048)
    subject = x509.Name([x509.NameAttribute(NameOID.COMMON_NAME, "local-test-only")])
    now = datetime.now(timezone.utc)
    certificate = (
        x509.CertificateBuilder()
        .subject_name(subject)
        .issuer_name(subject)
        .public_key(key.public_key())
        .serial_number(x509.random_serial_number())
        .not_valid_before(now - timedelta(minutes=1))
        .not_valid_after(now + timedelta(days=1))
        .sign(key, hashes.SHA256())
        .public_bytes(serialization.Encoding.PEM)
        .decode()
    )
    monkeypatch.setattr(
        _token_gen.CertificateFetchRequest,
        "__call__",
        lambda *a, **k: SimpleNamespace(
            status=200, data=json.dumps({"local-kid": certificate}).encode()
        ),
    )
    monkeypatch.setattr(
        _auth_client.Client,
        "get_user",
        lambda *a, **k: SimpleNamespace(disabled=False, tokens_valid_after_timestamp=0),
    )
    verifier = FirebaseVerifier(
        Settings(
            env="production",
            database_url=URL,
            auth_mode="firebase",
            firebase_project_id="adhyay-test-project",
        )
    )
    yield verifier, key
    verifier.close()


@pytest.mark.parametrize(
    "mutation",
    [
        "valid",
        "expired",
        "issuer",
        "audience",
        "signature",
        "unsigned",
        "subject",
        "future",
        "no-expiry",
    ],
)
def test_signed_production_token_verification(signed_sdk, mutation):
    import jwt
    from cryptography.hazmat.primitives.asymmetric import rsa

    verifier, key = signed_sdk
    now = int(time.time())
    payload = {
        "sub": "signed-user",
        "aud": "adhyay-test-project",
        "iss": "https://securetoken.google.com/adhyay-test-project",
        "exp": now + 3600,
        "iat": now,
        "auth_time": now,
    }
    if mutation == "expired":
        payload["exp"] = now - 100
    if mutation == "issuer":
        payload["iss"] = "https://attacker.invalid"
    if mutation == "audience":
        payload["aud"] = "other-project"
    if mutation == "subject":
        payload["sub"] = ""
    if mutation == "future":
        payload["iat"] = now + 100
    if mutation == "no-expiry":
        payload.pop("exp")
    if mutation == "signature":
        key = rsa.generate_private_key(public_exponent=65537, key_size=2048)
    token = jwt.encode(
        payload,
        None if mutation == "unsigned" else key,
        algorithm="none" if mutation == "unsigned" else "RS256",
        headers={"kid": "local-kid"},
    )
    if mutation == "valid":
        assert verifier(token).uid == "signed-user"
    else:
        with pytest.raises(InvalidToken):
            verifier(token)


def test_commit_failure_cannot_publish_turn_acceptance(engine):
    from services.api.db import get_db
    from services.api.schemas import ErrorCode

    uid = f"commit-boundary-{uuid4()}"
    app = create_app(
        Settings(env="test", database_url=URL, demo_enabled=True), lambda _: Principal(uid)
    )
    try:
        with TestClient(app) as c:
            sid = create_session(c).json()["data"]["id"]

            def fail_commit():
                with Session(engine) as db, db.begin():
                    yield db
                    raise ApiError(503, ErrorCode.dependency_unavailable, "Commit interrupted.")

            app.dependency_overrides[get_db] = fail_commit
            response = create_turn(c, sid)
            assert response.status_code == 503 and "events_path" not in response.text
            app.dependency_overrides.clear()
            assert create_turn(c, sid).status_code == 202
            with Session(engine) as db:
                assert (
                    db.scalar(
                        select(func.count())
                        .select_from(TutorTurnRow)
                        .where(TutorTurnRow.session_id == sid)
                    )
                    == 1
                )
    finally:
        with engine.begin() as db:
            sessions = select(TutorSessionRow.id).where(TutorSessionRow.owner_uid == uid)
            db.execute(TutorTurnRow.__table__.delete().where(TutorTurnRow.session_id.in_(sessions)))
            db.execute(TutorSessionRow.__table__.delete().where(TutorSessionRow.owner_uid == uid))
