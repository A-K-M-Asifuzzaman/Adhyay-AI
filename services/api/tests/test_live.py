"""Live app tests against a real PostgreSQL database (ADHYAY_TEST_DATABASE_URL)."""

import io
import json

import pytest
from alembic import command
from alembic.autogenerate import compare_metadata
from alembic.config import Config
from alembic.migration import MigrationContext
from fastapi.testclient import TestClient
from pydantic import ValidationError
from sqlalchemy import create_engine, inspect, text
from sqlalchemy.exc import IntegrityError

from contracts.build import OPERATIONS, ROOT, document
from db_safety import disposable_url
from services.api.app import create_app, log
from services.api.db import Base
from services.api.identity import InvalidToken, Principal
from services.api.schemas import ErrorResponse
from services.api.settings import Settings

# Fail-closed (QA-01 L03): only a positively identified disposable database is used.
URL = disposable_url()
TOKENS = {"test-token-a": Principal("uid-a"), "test-token-b": Principal("uid-b")}
OPS = {op.name: op for op in OPERATIONS}


def fake_verifier(token):
    """Test double for the S2 Firebase verifier. Never used outside tests."""
    try:
        return TOKENS[token]
    except KeyError:
        raise InvalidToken from None


def alembic(action, revision):
    config = Config(str(ROOT / "alembic.ini"))
    config.attributes.update(url=URL, configure_logger=False)
    getattr(command, action)(config, revision)


@pytest.fixture(scope="module", autouse=True)
def migrated():
    alembic("downgrade", "base")
    alembic("upgrade", "head")


def make_client(url=URL, verifier=fake_verifier, env="test"):
    settings = Settings(env=env, database_url=url)
    return TestClient(
        create_app(settings, verifier if env == "test" else None), raise_server_exceptions=False
    )


@pytest.fixture
def client():
    with make_client() as value:
        yield value


def auth(token="test-token-a"):
    return {"Authorization": f"Bearer {token}"}


def assert_error(response, status, code):
    assert response.status_code == status, response.text
    body = ErrorResponse.model_validate(response.json())
    assert body.status == "live" and body.error.code == code
    assert body.error.retryable == (status in {429, 503, 504})
    assert response.headers["x-request-id"] == str(body.request_id)
    assert response.headers["x-content-type-options"] == "nosniff"


def test_migrations_upgrade_downgrade_and_reupgrade():
    engine = create_engine(URL)
    alembic("downgrade", "base")
    assert "grades" not in inspect(engine).get_table_names()
    alembic("upgrade", "head")
    with engine.connect() as db:
        grades = db.execute(text("SELECT numeric_grade FROM grades ORDER BY 1")).scalars().all()
    assert grades == [6, 7, 8, 9, 10]
    engine.dispose()


@pytest.mark.parametrize("bad", [5, 11, None])
def test_database_rejects_invalid_grade_rows(bad):
    engine = create_engine(URL)
    with pytest.raises(IntegrityError), engine.begin() as db:
        db.execute(text("INSERT INTO grades VALUES ('grade-x', :n)"), {"n": bad})
    with pytest.raises(IntegrityError), engine.begin() as db:
        db.execute(text("INSERT INTO grades VALUES ('grade-dup', 6)"))
    engine.dispose()


def test_health_and_readiness(client):
    assert client.get("/health").json()["status"] == "ok"
    ready = client.get("/ready")
    assert ready.status_code == 200
    assert ready.json() == {"status": "ready", "database": "ok", "migrations": "current"}


def test_readiness_reports_pending_migrations(client):
    alembic("downgrade", "base")
    try:
        response = client.get("/ready")
        assert response.status_code == 503 and response.json()["migrations"] == "pending"
    finally:
        alembic("upgrade", "head")


def test_unreachable_database_fails_closed():
    with make_client("postgresql+psycopg://127.0.0.1:1/none?connect_timeout=1") as down:
        assert down.get("/ready").json()["database"] == "unreachable"
        assert_error(down.get("/v1/catalog/grades", headers=auth()), 503, "dependency_unavailable")


def test_grades_come_from_postgres_and_match_the_contract(client):
    response = client.get("/v1/catalog/grades", headers=auth())
    assert response.status_code == 200
    body = OPS["listGrades"].response.model_validate(response.json())
    assert body.status == "live"
    assert [(g.id, g.grade) for g in body.data.items] == [(f"grade-{n}", n) for n in range(6, 11)]
    assert response.headers["cache-control"] == "no-store"


def test_grade_pagination(client):
    first = client.get("/v1/catalog/grades?limit=2", headers=auth()).json()["data"]
    second = client.get(
        f"/v1/catalog/grades?limit=2&cursor={first['next_cursor']}", headers=auth()
    ).json()["data"]
    last = client.get("/v1/catalog/grades?limit=2&cursor=4", headers=auth()).json()["data"]
    assert [x["grade"] for x in first["items"] + second["items"]] == [6, 7, 8, 9]
    assert last == {"items": [{"id": "grade-10", "grade": 10}], "next_cursor": None}
    for query in ["limit=0", "limit=101", "cursor=invalid", "cursor=-1"]:
        assert_error(
            client.get(f"/v1/catalog/grades?{query}", headers=auth()), 422, "validation_error"
        )


@pytest.mark.parametrize(
    "headers", [{}, {"Authorization": "test-token-a"}, auth("forged"), {"Authorization": "Bearer"}]
)
def test_missing_or_invalid_tokens_are_401_without_echo(client, headers):
    response = client.get("/v1/catalog/grades", headers=headers)
    assert_error(response, 401, "unauthenticated")
    assert response.headers["www-authenticate"] == "Bearer"
    assert "forged" not in response.text


def test_unconfigured_identity_fails_closed():
    with make_client(verifier=None) as no_identity:
        assert_error(
            no_identity.get("/v1/catalog/grades", headers=auth()), 503, "dependency_unavailable"
        )


@pytest.mark.parametrize("op", [o for o in OPERATIONS if o.name != "listGrades"], ids=str)
def test_unimplemented_operations_are_explicitly_disabled(client, op):
    path = op.path.replace("{", "").replace("}", "")
    response = client.request(op.method.upper(), path, headers=auth(), json={})
    assert_error(response, 503, "capability_disabled")
    assert_error(client.request(op.method.upper(), path), 401, "unauthenticated")


def test_unknown_routes_and_crashes_use_the_error_envelope(client):
    assert_error(client.get("/v1/does-not-exist"), 404, "not_found")

    def boom():
        raise RuntimeError("secret detail")

    client.app.add_api_route("/boom", boom)
    response = client.get("/boom")
    assert_error(response, 500, "internal_error")
    assert "secret detail" not in response.text


def test_live_openapi_is_the_committed_contract(client):
    served = client.get("/openapi.json").json()
    assert served == document() == json.loads((ROOT / "contracts/openapi.yaml").read_text())


def test_production_hides_interactive_docs():
    with make_client(env="production") as prod:
        assert prod.get("/docs").status_code == 404
        assert prod.get("/openapi.json").status_code == 404


def test_request_log_is_allowlisted_json(client):
    stream = io.StringIO()
    log.handlers[0].setStream(stream)
    client.get("/v1/catalog/grades?limit=3", headers=auth("forged"))
    record = json.loads(stream.getvalue().splitlines()[-1])
    assert record["route"] == "/v1/catalog/grades" and record["status"] == 401
    assert set(record) == {
        "level",
        "event",
        "request_id",
        "method",
        "route",
        "status",
        "duration_ms",
    }
    assert "forged" not in stream.getvalue() and "limit" not in stream.getvalue()


def test_settings_are_typed_and_keep_the_url_secret():
    settings = Settings.from_env(
        {"ADHYAY_DATABASE_URL": "postgresql://u:hunter2@h/db", "ADHYAY_ENV": "test", "HOME": "/x"}
    )
    assert settings.env == "test" and "hunter2" not in repr(settings)
    with pytest.raises(ValidationError):
        Settings.from_env({"ADHYAY_ENV": "test"})
    with pytest.raises(ValidationError):
        Settings.from_env({"ADHYAY_DATABASE_URL": "x", "ADHYAY_ENV": "staging"})


def test_models_and_migrations_do_not_drift():
    engine = create_engine(URL)
    with engine.connect() as db:
        diff = compare_metadata(MigrationContext.configure(db), Base.metadata)
    engine.dispose()
    assert diff == []
