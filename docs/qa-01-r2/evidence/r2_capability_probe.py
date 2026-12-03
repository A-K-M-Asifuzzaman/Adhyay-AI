"""QA-01-R2 independent M01 probe (audit evidence; not part of the product suite).

Builds the API in each configuration, lists the /v1 operations actually served, and calls every
one without a token, with a bad token and (where an identity double is allowed) with a valid
one. Prints a matrix; asserts only the security invariants."""

import json
import os

import pytest
from fastapi.testclient import TestClient
from pydantic import ValidationError
from sqlalchemy.orm import Session

from services.api import rights
from services.api.app import create_app
from services.api.db import get_db
from services.api.seed_demo import BOOK, CHAPTER, EDITION, REVISION
from services.api.settings import Settings
from services.api.sources import RevisionRow
from test_slice import URL, connection, engine, verifier  # noqa: F401

OUT = os.environ.get("R2_MATRIX_OUT", "/dev/null")
SCOPE = dict(revision_id=REVISION, grade=6, medium="english", track="general_secondary",
             edition_id=EDITION, book_id=BOOK, chapter_ids=[CHAPTER])  # fmt: skip


def ops(app):
    out = []
    for r in app.routes:
        path = getattr(r, "path", "")
        if path.startswith("/v1") and getattr(r, "endpoint", None):
            for m in sorted(getattr(r, "methods", []) - {"HEAD"}):
                out.append((m, path, r.name, r.endpoint.__name__ == "disabled"))
    return sorted(out, key=lambda x: (x[1], x[0]))


def fill(path):
    return (path.replace("{book_id}", BOOK).replace("{revision_id}", REVISION)
            .replace("{chapter_id}", CHAPTER).replace("{session_id}", "s").replace("{turn_id}", "t")
            .replace("{attempt_id}", "a").replace("{assessment_id}", "x").replace("{citation_id}", "c")
            .replace("{page}", "1").replace("{section_id}", "s1"))  # fmt: skip


def call(c, method, path, token):
    h = {"Idempotency-Key": "r2-probe-0001"}
    if token:
        h["Authorization"] = f"Bearer {token}"
    q = f"?grade=6&medium=english&edition_id={EDITION}&revision_id={REVISION}"
    body = {"scope": SCOPE, "mode": "explain"} if path.endswith("/sessions") else {}
    r = c.request(method, fill(path) + q, headers=h, json=body if method != "GET" else None)
    return r.status_code


def matrix(label, app, tokens):
    rows = []
    with TestClient(app, raise_server_exceptions=False) as c:
        for m, p, name, disabled in ops(app):
            rows.append({"config": label, "op": name, "method": m, "path": p,
                         "registered_as_disabled": disabled,
                         **{k: call(c, m, p, t) for k, t in tokens.items()}})  # fmt: skip
    with open(OUT, "a") as f:
        for r in rows:
            f.write(json.dumps(r) + "\n")
    return rows


PROD = dict(env="production", database_url=URL, auth_mode="firebase",
            firebase_project_id="adhyay-r2-probe")  # fmt: skip


def test_config2_backend_demo_without_identity_rejects_everything(monkeypatch):
    monkeypatch.setenv("FIREBASE_AUTH_EMULATOR_HOST", "127.0.0.1:9")
    # Backend demo as the instructor runs it, but called without an emulator identity.
    s = Settings(env="development", database_url=URL, demo_enabled=True, auth_mode="firebase_emulator",
                 firebase_project_id="demo-adhyay-r2", auth_emulator_host="127.0.0.1:9")  # fmt: skip
    rows = matrix("2-backend-demo", create_app(s), {"no_token": None, "bad_token": "forged"})
    learning = [r for r in rows if r["op"] != "listGrades"]
    assert learning and all(r["no_token"] in (401, 403) for r in learning)


def test_config3_production_without_credentials():
    plain = create_app(Settings(env="production", database_url=URL))
    rows = matrix("3a-production-default", plain, {"no_token": None})
    assert {r["op"] for r in rows if not r["registered_as_disabled"]} <= {"listGrades"}
    app = create_app(Settings(**PROD, learning_routes=True))
    rows = matrix("3b-production-learning-routes", app, {"no_token": None, "bad_token": "forged"})
    app.state.firebase_verifier.close()
    learning = [r for r in rows if r["op"] != "listGrades"]
    assert all(r["no_token"] in (401, 403, 422) for r in learning)
    assert all(r["bad_token"] in (401, 403, 422, 503) for r in learning)


@pytest.mark.parametrize("bad", [
    dict(env="production", database_url=URL, learning_routes=True),
    dict(env="development", database_url=URL, learning_routes=True),
    dict(env="production", database_url=URL, learning_routes=True, auth_mode="firebase_emulator",
         firebase_project_id="demo-x", auth_emulator_host="127.0.0.1:9099"),
    dict(**PROD, learning_routes=True, demo_enabled=True),
    dict(**PROD, learning_routes=True, tutor="openai", retrieval="hybrid"),
])  # fmt: skip
def test_unsafe_configurations_are_refused(bad):
    with pytest.raises((ValidationError, ValueError)):
        create_app(Settings(**bad))


def test_test_env_with_auth_disabled_and_no_verifier_serves_nothing_anonymously():
    # ADHYAY_ENV=test is the one place learning routes run without auth_mode; an operator setting
    # it by mistake must not get an open API.
    app = create_app(Settings(env="test", database_url=URL, learning_routes=True))
    rows = matrix("x-test-env-no-verifier", app, {"no_token": None, "any_token": "anything"})
    learning = [r for r in rows if r["op"] != "listGrades"]
    assert all(r["no_token"] >= 400 and r["any_token"] >= 400 for r in learning)


@pytest.fixture
def config4(connection):  # noqa: F811
    app = create_app(Settings(env="test", database_url=URL, learning_routes=True), verifier)

    def db():
        with Session(connection, join_transaction_mode="create_savepoint") as s, s.begin():
            yield s

    app.dependency_overrides[get_db] = db
    return app


def test_config4_simulated_identity_with_and_without_grants(config4, connection):  # noqa: F811
    tokens = {"no_token": None, "bad_token": "forged", "valid": "test-a"}
    granted = matrix("4a-simulated-identity-granted", config4, tokens)
    with Session(connection, join_transaction_mode="create_savepoint") as db, db.begin():
        for use in ("student_display", "redistribution"):
            g = rights.grant_of(db.get(RevisionRow, REVISION), use)
            if g:
                rights.revoke(db, g.id, "r2 auditor", "default-deny probe")
    revoked = matrix("4b-simulated-identity-revoked", config4, tokens)
    with TestClient(config4) as c:
        books = c.get(f"/v1/catalog/books?grade=6&medium=english&edition_id={EDITION}",
                      headers={"Authorization": "Bearer test-a"}).json()["data"]
    with open(OUT, "a") as f:
        f.write(json.dumps({"config": "4b-listBooks-body-after-revocation", "books": books}) + "\n")
    assert all(b.get("id") != BOOK for b in books["items"])
    assert all(r["no_token"] == 401 and r["bad_token"] == 401 for r in granted if r["op"] != "listGrades")
    assert all(r["no_token"] == 401 for r in revoked if r["op"] != "listGrades")
    # Content decisions are read from the printed matrix (granted vs revoked), not asserted here.
