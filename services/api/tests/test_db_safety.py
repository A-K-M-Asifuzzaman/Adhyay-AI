"""Negative controls for the destructive-test guard (QA-01 L03).

Sentinel databases are created by this module on the test server and dropped by it; their
contents are checked to be untouched after every refusal. No real database is used."""

import re
import uuid
from pathlib import Path

import pytest
from sqlalchemy import create_engine, text
from sqlalchemy.engine import make_url

from db_safety import MARKER, UnsafeTestDatabase, check_target, disposable_url

BASE = disposable_url()  # the run's own (validated) test database
ADMIN = create_engine(BASE, isolation_level="AUTOCOMMIT")
CREATED: list[str] = []


def url_for(name: str) -> str:
    return make_url(BASE).set(database=name).render_as_string(hide_password=False)


def sentinel(name: str, *, data: bool) -> str:
    """A database this module owns, optionally holding a row that must never change."""
    with ADMIN.connect() as c:
        c.execute(text(f'CREATE DATABASE "{name}"'))
    CREATED.append(name)
    if data:
        e = create_engine(url_for(name))
        with e.begin() as c:
            c.execute(text("CREATE TABLE precious (v text)"))
            c.execute(text("INSERT INTO precious VALUES ('instructor data')"))
        e.dispose()
    return url_for(name)


def contents(url: str):
    e = create_engine(url)
    with e.connect() as c:
        rows = c.execute(text("SELECT v FROM precious")).all()
        comment = c.scalar(
            text(
                "SELECT shobj_description(oid, 'pg_database') FROM pg_database "
                "WHERE datname = current_database()"
            )
        )
    e.dispose()
    return rows, comment


@pytest.fixture(scope="module", autouse=True)
def cleanup():
    yield
    with ADMIN.connect() as c:
        for name in CREATED:  # only databases this module created
            c.execute(text(f'DROP DATABASE IF EXISTS "{name}" WITH (FORCE)'))
    ADMIN.dispose()


def env(url):
    return {"ADHYAY_TEST_DATABASE_URL": url}


def test_missing_configuration_is_refused():
    with pytest.raises(UnsafeTestDatabase, match="not set"):
        disposable_url({})


def test_production_environment_is_refused():
    with pytest.raises(UnsafeTestDatabase, match="production"):
        check_target(BASE, {"ADHYAY_ENV": "production"})


@pytest.mark.parametrize(
    "name",
    [
        "adhyay_instructor_ui06r3",
        "adhyay_instructor_test",  # contains "test" but is an instructor database
        "adhyay_demo",
        "adhyay_demo_test",
        "adhyay_dev",
        "adhyay_books_local",
        "postgres",
        "template1",
        "my_test_db",  # not an adhyay_ database
        "adhyay_phase0e_live",  # no "test" in the name
    ],
)
def test_unsafe_names_are_refused_without_connecting(name):
    # The host does not exist: any connection attempt would fail differently.
    raw = f"postgresql+psycopg://nobody@no-such-host.invalid/{name}"
    with pytest.raises(UnsafeTestDatabase, match="refusing database"):
        check_target(raw, {})


def test_remote_host_is_refused_unless_named():
    raw = "postgresql+psycopg://ci@db.example.net/adhyay_test"
    with pytest.raises(UnsafeTestDatabase, match="remote host"):
        check_target(raw, {})
    assert check_target(raw, {"ADHYAY_TEST_DATABASE_ALLOW_REMOTE": "db.example.net"})


def test_a_database_with_data_and_no_marker_is_refused_and_untouched():
    name = f"adhyay_sentinel_test_{uuid.uuid4().hex[:8]}"
    url = sentinel(name, data=True)
    before = contents(url)
    with pytest.raises(UnsafeTestDatabase, match="no disposable-test marker"):
        disposable_url(env(url))
    assert contents(url) == before == ([("instructor data",)], None)


def test_an_empty_database_is_claimed_and_then_accepted():
    name = f"adhyay_fresh_test_{uuid.uuid4().hex[:8]}"
    url = sentinel(name, data=False)
    assert disposable_url(env(url)) == url
    e = create_engine(url)
    with e.connect() as c:
        assert (
            c.scalar(
                text(
                    "SELECT shobj_description(oid, 'pg_database') FROM pg_database "
                    "WHERE datname = current_database()"
                )
            )
            == MARKER
        )
    e.dispose()


def test_every_database_entry_point_goes_through_the_guard():
    """No test module may read the database URL except through db_safety."""
    here = Path(__file__).parent
    reads = re.compile(r"(environ|getenv)[^\n]*ADHYAY_TEST_DATABASE_URL")
    readers = [
        p.name
        for p in here.glob("*.py")
        if p.name not in {"db_safety.py", Path(__file__).name} and reads.search(p.read_text())
    ]
    assert readers == []
    for module in ("test_slice.py", "test_live.py"):
        assert "URL = disposable_url()" in (here / module).read_text()
