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


# QA-01-R2 finding R2-01: libpq honours connection options in the query string and in PG*
# environment variables, and these override the URL's path and host. The guard must judge the
# database actually reached, not the one the URL appears to name.
@pytest.mark.parametrize(
    "query",
    [
        "dbname=adhyay_instructor_ui06r3",
        "database=adhyay_dev",
        "host=192.0.2.1",
        "hostaddr=192.0.2.1",
        "port=6543",
        "service=adhyay",
        "servicefile=/tmp/pg_service.conf",
        "host=localhost&host=192.0.2.1",  # repeated parameter
        "db%6Eame=adhyay_dev",  # percent-encoded key
    ],
)
def test_query_options_that_redirect_the_connection_are_refused(query):
    raw = f"postgresql+psycopg://nobody@localhost/adhyay_guard_test?{query}"
    with pytest.raises(UnsafeTestDatabase, match="connection option"):
        check_target(raw, {})


@pytest.mark.parametrize(
    "variable",
    [
        {"PGHOST": "192.0.2.1"},
        {"PGHOSTADDR": "192.0.2.1"},
        {"PGSERVICE": "adhyay"},
        {"PGSERVICEFILE": "/tmp/pg_service.conf"},
    ],
)
def test_libpq_environment_redirects_are_refused(variable):
    with pytest.raises(UnsafeTestDatabase, match="environment"):
        check_target("postgresql+psycopg:///adhyay_guard_test", variable)


def test_local_libpq_environment_is_allowed():
    assert check_target("postgresql+psycopg:///adhyay_guard_test", {"PGHOST": "/tmp"})
    assert check_target("postgresql+psycopg:///adhyay_guard_test", {"PGHOST": "localhost"})


def test_the_database_actually_reached_must_be_the_one_named():
    """R2-01 reproduction: `?dbname=` used to send the claim to an empty, wrongly named
    database. Even if a redirect slipped past the URL checks, the effective destination is
    compared after connecting, and nothing is written."""
    from db_safety import _claim

    victim = f"adhyay_victim_{uuid.uuid4().hex[:8]}"  # not a test name
    sentinel(victim, data=False)
    fresh = f"adhyay_named_test_{uuid.uuid4().hex[:8]}"
    named = sentinel(fresh, data=False)
    redirected = make_url(named).update_query_dict({"dbname": victim})
    with pytest.raises(UnsafeTestDatabase, match="reached"):
        _claim(redirected)
    with pytest.raises(UnsafeTestDatabase):
        disposable_url(env(redirected.render_as_string(hide_password=False)))
    for name in (victim, fresh):  # neither database was marked or written
        e = create_engine(url_for(name))
        with e.connect() as c:
            assert (
                c.scalar(
                    text(
                        "SELECT shobj_description(oid, 'pg_database') FROM pg_database "
                        "WHERE datname = current_database()"
                    )
                )
                is None
            )
        e.dispose()


@pytest.mark.parametrize("comment", [f"{MARKER} ", f"{MARKER}-not", f" {MARKER}", MARKER.upper()])
def test_only_the_exact_marker_counts(comment):
    """QA-01-R2 mutant R2-05 (prefix match) survived: a near-miss comment must not mark a
    database that holds data as disposable."""
    name = f"adhyay_nearmiss_test_{uuid.uuid4().hex[:8]}"
    url = sentinel(name, data=True)
    with ADMIN.connect() as c:
        c.execute(text(f"COMMENT ON DATABASE \"{name}\" IS '{comment}'"))
    before = contents(url)
    with pytest.raises(UnsafeTestDatabase, match="no disposable-test marker"):
        disposable_url(env(url))
    assert contents(url) == before


# CI-01: GitHub Actions publishes its PostgreSQL service container on the runner's loopback port,
# so the server reports its Docker bridge address. Only that run's own server is accepted.
CI = {"GITHUB_ACTIONS": "true", "GITHUB_RUN_ID": "4242", "GITHUB_RUN_ATTEMPT": "1"}
CI_DB = "adhyay_ci_4242_1_test"


class Reached:
    """A connection as the server reports it: the database reached, the server's own address
    and the databases the server holds. Nothing here touches a real server."""

    def __init__(self, database: str, address: str | None, holds=(CI_DB,)):
        self.database, self.address, self.holds = database, address, set(holds)

    def execute(self, statement, params=None):
        return type("Row", (), {"one": lambda _: (self.database, self.address)})()

    def scalar(self, statement, params=None):
        return int(params["n"] in self.holds)


def ci_url(database: str = CI_DB, host: str = "localhost") -> str:
    return f"postgresql+psycopg://adhyay:adhyay-ci-only@{host}:5432/{database}"


def reach(database: str, address: str | None, environ, *, holds=(CI_DB,), host="localhost"):
    from db_safety import _same_destination

    url = check_target(ci_url(database, host), environ)
    _same_destination(Reached(database, address, holds), url, environ)


@pytest.mark.parametrize("database", [CI_DB, "adhyay_fresh_test_ab12cd34"])
def test_the_runs_own_ci_service_is_accepted(database):
    """The run database, and sentinel test databases on the same per-run server."""
    reach(database, "172.18.0.2", CI)
    reach(database, "172.17.0.3", CI)  # any bridge subnet: the address is not hard-coded


def test_ci_mode_does_not_bypass_production_or_name_checks():
    with pytest.raises(UnsafeTestDatabase, match="production"):
        check_target(ci_url(), {**CI, "ADHYAY_ENV": "production"})


@pytest.mark.parametrize(
    "database",
    ["adhyay_ci_4242_1", "adhyay_prod_test", "adhyay_instructor_test", "adhyay_dev", "postgres"],
)
def test_ci_mode_refuses_incorrect_names(database):
    with pytest.raises(UnsafeTestDatabase, match="refusing database"):
        reach(database, "172.18.0.2", CI)


@pytest.mark.parametrize("address", ["10.0.0.5", "192.168.1.20", "172.18.0.2", "fd00::5"])
def test_unapproved_private_servers_are_refused(address):
    with pytest.raises(UnsafeTestDatabase, match="non-local server"):
        reach(CI_DB, address, {})  # not a CI run
    with pytest.raises(UnsafeTestDatabase, match="non-local server"):
        reach(CI_DB, address, CI, holds=())  # a CI run, but not this run's server


@pytest.mark.parametrize("address", ["8.8.8.8", "203.0.113.7", "100.64.0.1", "169.254.1.1", "::"])
def test_a_non_bridge_server_is_refused_even_holding_the_run_database(address):
    with pytest.raises(UnsafeTestDatabase, match="non-local server"):
        reach(CI_DB, address, CI)


def test_a_non_loopback_host_never_uses_the_ci_rule():
    with pytest.raises(UnsafeTestDatabase, match="remote host"):
        reach(CI_DB, "172.18.0.2", CI, host="postgres")
    # A host-less URL (libpq default or PGHOST) passes check_target but is not loopback.
    from db_safety import _same_destination

    url = make_url(f"postgresql+psycopg:///{CI_DB}")
    with pytest.raises(UnsafeTestDatabase, match="non-local server"):
        _same_destination(Reached(CI_DB, "172.18.0.2"), url, CI)


def test_allow_remote_never_covers_a_loopback_url():
    """ALLOW_REMOTE names a remote host; it must not wave through a local URL whose loopback
    port leads to another server (a tunnel), with or without a CI environment."""
    for name in ("localhost", "172.18.0.2", "anything"):
        with pytest.raises(UnsafeTestDatabase, match="non-local server"):
            reach(CI_DB, "10.1.2.3", {"ADHYAY_TEST_DATABASE_ALLOW_REMOTE": name})
    # A named remote host keeps its explicit opt-in.
    from db_safety import _same_destination

    remote = {"ADHYAY_TEST_DATABASE_ALLOW_REMOTE": "db.example.net"}
    url = check_target("postgresql+psycopg://ci@db.example.net/adhyay_test", remote)
    _same_destination(Reached("adhyay_test", "10.1.2.3"), url, remote)


def test_the_ci_rule_asks_the_real_server_for_the_run_database():
    """Against the real test server: the lookup finds a database that exists and nothing else
    (the fake connection above cannot see the SQL)."""
    from db_safety import _ci_service

    run = str(uuid.uuid4().int % 10**9)
    sentinel(f"adhyay_ci_{run}_1_test", data=False)
    url = make_url(ci_url())
    environ = {**CI, "GITHUB_RUN_ID": run}
    with ADMIN.connect() as c:
        assert _ci_service(c, url, "172.18.0.2", environ)
        assert not _ci_service(c, url, "172.18.0.2", {**environ, "GITHUB_RUN_ATTEMPT": "2"})
        assert not _ci_service(c, url, "172.18.0.2", {**environ, "GITHUB_RUN_ID": run + "0"})


def test_run_identifiers_must_be_ascii_digits():
    from db_safety import ci_database_name

    assert ci_database_name({**CI, "GITHUB_RUN_ID": "\u0664\u0662"}) is None


@pytest.mark.parametrize(
    "environ",
    [
        {"GITHUB_ACTIONS": "true"},  # no run identity
        {**CI, "GITHUB_ACTIONS": "false"},
        {**CI, "GITHUB_RUN_ID": "42x"},
        {**CI, "GITHUB_RUN_ID": ""},
        {**CI, "GITHUB_RUN_ATTEMPT": "2"},  # a rerun pointed at the first attempt's server
    ],
)
def test_missing_or_inconsistent_ci_configuration_fails_safely(environ):
    with pytest.raises(UnsafeTestDatabase, match="non-local server"):
        reach(CI_DB, "172.18.0.2", environ)


def test_local_servers_are_unaffected_by_the_ci_rule():
    reach(CI_DB, "127.0.0.1", {})
    reach(CI_DB, None, {})  # Unix socket: the server reports no address


def test_the_workflow_creates_and_uses_the_run_database():
    """The service container's database and the tests' URL are the same per-run name that
    db_safety expects; a drift between them would fail every backend test closed."""
    from db_safety import ci_database_name

    workflow = (Path(__file__).parents[3] / ".github/workflows/ci.yml").read_text()
    name = "adhyay_ci_${{ github.run_id }}_${{ github.run_attempt }}_test"
    assert f"POSTGRES_DB: {name}" in workflow
    assert f"@localhost:5432/{name}\n" in workflow
    assert ci_database_name(CI) == CI_DB
