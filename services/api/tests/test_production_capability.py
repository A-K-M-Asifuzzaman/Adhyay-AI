"""The learning API outside demo mode (QA-01-R1, finding M01).

Production must stay default-deny: learning routes need real authentication, content still
needs rights grants, and the AI Teacher answers only when a provider is configured."""

import json

import pytest
from fastapi.testclient import TestClient
from pydantic import ValidationError
from sqlalchemy.orm import Session

from contracts.build import OPERATIONS
from services.api import rights
from services.api.app import create_app
from services.api.db import get_db
from services.api.seed_demo import REVISION
from services.api.settings import Settings
from services.api.sources import RevisionRow
from test_slice import URL, connection, engine, headers, verifier  # noqa: F401

LEARNING = {
    "listSubjects", "listBooks", "listChapters", "listSections", "getSourcePage", "getCitation",
    "getRevisionAvailability", "getCapabilities", "getOfflinePack", "createSession",
    "createTurn", "readTurnEvents", "createAssessment", "getAssessment", "createAttempt",
    "getAttempt", "submitAttempt", "getResult", "listAttempts", "recordLearningEvent",
    "getProgress",
}  # fmt: skip
PROD = dict(
    env="production",
    database_url=URL,
    auth_mode="firebase",
    firebase_project_id="adhyay-prod-check",
)


def served(app):
    return {
        r.name
        for r in app.routes
        if getattr(r, "endpoint", None) and r.endpoint.__name__ != "disabled"
    }


def test_production_without_learning_routes_is_unchanged():
    app = create_app(Settings(env="production", database_url=URL))
    assert served(app) & LEARNING == set()


def test_production_learning_routes_register_every_learning_operation():
    app = create_app(Settings(**PROD, learning_routes=True))
    assert LEARNING <= served(app)
    assert "getSourcePdf" in served(app)
    assert app.state.tutor_provider is None and app.state.demo_enabled is False
    app.state.firebase_verifier.close()


@pytest.mark.parametrize(
    "bad",
    [
        dict(env="production", database_url=URL, learning_routes=True),  # no identity at all
        dict(env="production", database_url=URL, learning_routes=True, auth_mode="firebase_emulator",
             firebase_project_id="demo-x", auth_emulator_host="127.0.0.1:9099"),
        dict(**PROD, learning_routes=True, demo_enabled=True),
    ],
)  # fmt: skip
def test_production_refuses_unsafe_learning_configurations(bad):
    with pytest.raises(ValidationError):
        Settings(**bad)


def test_production_bounds_request_bodies_before_authentication():
    app = create_app(Settings(**PROD, learning_routes=True))
    body = json.dumps({"question": "Why?", "language": "en"})[:-1] + " " * 20000 + "}"
    with TestClient(app, raise_server_exceptions=False) as c:
        r = c.post(
            "/v1/tutor/sessions/s/turns", content=body, headers={"Content-Type": "application/json"}
        )
    assert r.status_code == 422 and "16 KiB" in r.json()["error"]["message"]
    assert "x-data-status" not in r.headers  # never labelled as demonstration data


@pytest.fixture
def learning(connection):  # noqa: F811
    app = create_app(Settings(env="test", database_url=URL, learning_routes=True), verifier)

    def db():
        with Session(connection, join_transaction_mode="create_savepoint") as s, s.begin():
            yield s

    app.dependency_overrides[get_db] = db
    with TestClient(app, raise_server_exceptions=False) as c:
        yield c


SCOPE = dict(revision_id=REVISION, grade=6, medium="english", track="general_secondary",
             edition_id="demo-original-2026", book_id="demo-water", chapter_ids=["demo-r1-changes"])  # fmt: skip


def test_learning_routes_serve_only_rights_visible_content_without_demo(learning, connection):  # noqa: F811
    r = learning.get(f"/v1/catalog/revisions/{REVISION}/availability", headers=headers())
    assert r.status_code == 200 and r.json()["data"]["available"] is True
    assert "x-data-status" not in r.headers and r.json()["status"] == "live"
    caps = learning.get("/v1/capabilities", headers=headers()).json()["data"]
    assert caps["tutor"] is False and caps["curriculum_status"] == "verified_subset"
    with Session(connection, join_transaction_mode="create_savepoint") as db, db.begin():
        g = rights.grant_of(db.get(RevisionRow, REVISION), "student_display")
        rights.revoke(db, g.id, "test owner", "M01 default-deny check")
    r = learning.get(f"/v1/catalog/revisions/{REVISION}/availability", headers=headers())
    assert r.json()["data"]["available"] is False
    assert (
        learning.get("/v1/capabilities", headers=headers()).json()["data"]["curriculum_status"]
        == "empty"
    )


def test_learning_routes_keep_the_tutor_disabled_without_a_provider(learning):
    s = learning.post(
        "/v1/tutor/sessions",
        json={"scope": SCOPE, "mode": "explain"},
        headers=headers(key="m01-s-0001"),
    )
    assert s.status_code == 201
    t = learning.post(
        f"/v1/tutor/sessions/{s.json()['data']['id']}/turns",
        json={"question": "Why?", "language": "en"},
        headers=headers(key="m01-t-0001"),
    )
    assert t.status_code == 503 and t.json()["error"]["code"] == "capability_disabled"


def test_learning_routes_still_require_authentication(learning):
    assert learning.get("/v1/attempts").status_code == 401
    assert (
        learning.get(
            "/v1/learning/progress", headers={"Authorization": "Bearer nobody"}
        ).status_code
        == 401
    )


def test_every_learning_operation_is_in_the_contract():
    assert LEARNING <= {op.name for op in OPERATIONS}


def test_development_learning_routes_need_identity_outside_tests():
    with pytest.raises(ValidationError):
        Settings(env="development", database_url=URL, learning_routes=True)


@pytest.mark.parametrize(
    ("token", "status"),
    [
        ("forged", 401),  # not a JWT at all: refused locally, before the Firebase SDK
        ("a.b", 401),
        ("aaaa.bbbb.cccc", 503),  # JWT-shaped, but identity cannot be checked without credentials
    ],
)
def test_production_without_firebase_credentials_fails_closed_without_500(
    monkeypatch, token, status
):
    """QA-01-R2: with no Google credentials available, a forged token produced HTTP 500
    (DefaultCredentialsError escaped the verifier). It must be a controlled 401 or 503."""
    monkeypatch.delenv("GOOGLE_APPLICATION_CREDENTIALS", raising=False)
    monkeypatch.setenv("NO_GCE_CHECK", "True")  # no metadata-server probe from the test
    app = create_app(Settings(**PROD, learning_routes=True))
    with TestClient(app, raise_server_exceptions=False) as c:  # the lifespan closes Firebase
        r = c.get("/v1/learning/progress", headers={"Authorization": f"Bearer {token}"})
    assert r.status_code == status, r.text
    assert r.json()["error"]["code"] in {"unauthenticated", "dependency_unavailable"}
