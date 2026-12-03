"""Fail-closed guard for every test that writes to PostgreSQL (QA-01 finding L03).

The backend tests migrate, seed, delete rows and downgrade to base on the database named by
`ADHYAY_TEST_DATABASE_URL`. That database must be positively identified as disposable
before anything touches it, because the instructor demonstration and developer databases
live on the same local server.

A URL is accepted only when ALL of these hold, checked in this order:

1. `ADHYAY_TEST_DATABASE_URL` is set explicitly (there is no default database).
2. `ADHYAY_ENV` is not `production`.
3. It is PostgreSQL, and its database name matches `adhyay_*test*` and is not deny-listed
   (instructor, demo, development and system databases). The name alone is never enough.
4. The host is local (Unix socket or loopback), unless `ADHYAY_TEST_DATABASE_ALLOW_REMOTE`
   names that exact host. Nothing may redirect the connection away from the URL's own name and
   host: connection options in the query string (`dbname`, `host`, `port`, `service`, …) and
   non-local libpq environment variables (`PGHOST`, `PGHOSTADDR`, `PGSERVICE`, …) are refused
   (QA-01-R2 finding R2-01).
5. The database carries the disposable-test marker (a database comment). An EMPTY database
   (no tables outside the system schemas) is claimed by setting the marker. A database that
   already holds data and has no marker is refused: an operator must mark it deliberately
   (`python -m services.api.tests.db_safety mark --erase-everything-in <url>`).

Steps 1–4 run before any connection is opened. Step 5 then checks the database actually
reached (`current_database()` and the server address) against the URL before reading or writing
anything, and nothing is written before it has established that the database is either already
marked or empty.
"""

import os
import re
import sys
from collections.abc import Mapping

from sqlalchemy import create_engine, text
from sqlalchemy.engine import URL, make_url

MARKER = "adhyay-disposable-test-database"
NAME = re.compile(r"^adhyay_[a-z0-9_]*test[a-z0-9_]*$")
DENY = re.compile(
    r"^(postgres|template[0-9]|adhyay_(instructor|demo|dev|prod|production|books)([_a-z0-9]*)?)$"
)
LOCAL_HOSTS = {"", "localhost", "127.0.0.1", "::1"}
# libpq connection options that choose where a connection goes. Any of them in the query string
# could send the connection somewhere other than the name and host checked here.
REDIRECTING_OPTIONS = {"dbname", "database", "host", "hostaddr", "port", "service", "servicefile"}
REDIRECTING_ENV = ("PGHOST", "PGHOSTADDR", "PGSERVICE", "PGSERVICEFILE")


class UnsafeTestDatabase(RuntimeError):
    """Raised before any destructive test work when the target is not provably disposable."""


def _local(host: str) -> bool:
    return host in LOCAL_HOSTS or host.startswith("/")


def _host(url: URL) -> str:
    host = url.host or url.query.get("host") or ""
    return host if isinstance(host, str) else host[0]


def check_target(raw: str | None, environ: Mapping[str, str] = os.environ) -> URL:
    """Steps 1–4: pure checks on the URL and environment. Opens no connection."""
    if not raw:
        raise UnsafeTestDatabase(
            "ADHYAY_TEST_DATABASE_URL is not set. Point it at a disposable PostgreSQL database "
            "whose name matches adhyay_*test* (for example postgresql+psycopg:///adhyay_test)."
        )
    if environ.get("ADHYAY_ENV", "").lower() == "production":
        raise UnsafeTestDatabase("refusing to run destructive tests with ADHYAY_ENV=production")
    url = make_url(raw)
    options = {key.lower() for key in url.query}
    if options & REDIRECTING_OPTIONS:
        raise UnsafeTestDatabase(
            f"refusing connection option(s) {sorted(options & REDIRECTING_OPTIONS)} in the URL "
            "query: name the test database and host in the URL itself"
        )
    if not url.drivername.startswith("postgresql"):
        raise UnsafeTestDatabase(f"refusing a non-PostgreSQL test database ({url.drivername})")
    name = url.database or ""
    if DENY.match(name) or not NAME.match(name):
        raise UnsafeTestDatabase(
            f"refusing database {name!r}: test databases must be named adhyay_*test* and must "
            "not be an instructor, demo, development or system database"
        )
    for var in REDIRECTING_ENV:
        value = environ.get(var, "")
        if var in ("PGSERVICE", "PGSERVICEFILE") and value:
            raise UnsafeTestDatabase(
                f"refusing a {var} environment setting: it can redirect the "
                "connection to a service's database"
            )
        if var in ("PGHOST", "PGHOSTADDR") and value and not _local(value):
            raise UnsafeTestDatabase(
                f"refusing {var}={value!r} from the environment: it would "
                "send a host-less URL to a non-local server"
            )
    host = _host(url)
    if not _local(host):
        if environ.get("ADHYAY_TEST_DATABASE_ALLOW_REMOTE") != host:
            raise UnsafeTestDatabase(
                f"refusing remote host {host!r}; set ADHYAY_TEST_DATABASE_ALLOW_REMOTE={host} "
                "only for a disposable CI database"
            )
    return url


def _claim(url: URL) -> None:
    """Step 5: require the marker; set it only on an empty database."""
    engine = create_engine(url, isolation_level="AUTOCOMMIT")
    try:
        with engine.connect() as c:
            _same_destination(c, url)
            comment = c.scalar(
                text(
                    "SELECT shobj_description(oid, 'pg_database') FROM pg_database "
                    "WHERE datname = current_database()"
                )
            )
            if comment == MARKER:
                return
            tables = c.scalar(
                text(
                    "SELECT count(*) FROM information_schema.tables WHERE table_schema "
                    "NOT IN ('pg_catalog', 'information_schema')"
                )
            )
            if tables:
                raise UnsafeTestDatabase(
                    f"database {url.database!r} holds {tables} tables and has no disposable-test "
                    "marker; it may be someone's data. If it really is disposable, run: "
                    "python -m services.api.tests.db_safety mark --erase-everything-in <url>"
                )
            c.execute(text(_comment_sql(url.database)))
    finally:
        engine.dispose()


def _same_destination(c, url: URL) -> None:
    """The connection must have reached the database and server the URL names (R2-01)."""
    reached, address = c.execute(text("SELECT current_database(), host(inet_server_addr())")).one()
    if reached != url.database:
        raise UnsafeTestDatabase(
            f"the connection reached {reached!r}, not the named database {url.database!r}; "
            "something in the URL or environment redirected it"
        )
    # A remote server is reachable only through the explicit ALLOW_REMOTE opt-in, which names
    # the host (the checked name, not this address).
    remote_allowed = bool(os.environ.get("ADHYAY_TEST_DATABASE_ALLOW_REMOTE"))
    if address is not None and address not in ("127.0.0.1", "::1") and not remote_allowed:
        raise UnsafeTestDatabase(f"the connection reached a non-local server ({address})")


def _comment_sql(name: str) -> str:
    # COMMENT is a utility statement (no bind parameters). The name already matched NAME
    # ([a-z0-9_] only) and MARKER is a constant, so both are safe as literals.
    assert NAME.match(name) and "'" not in MARKER
    return f"COMMENT ON DATABASE \"{name}\" IS '{MARKER}'"


_accepted: dict[str, str] = {}


def disposable_url(environ: Mapping[str, str] = os.environ) -> str:
    """The test database URL, after every check has passed. Call before any engine exists."""
    raw = environ.get("ADHYAY_TEST_DATABASE_URL")
    if raw in _accepted:
        return _accepted[raw]
    url = check_target(raw, environ)
    _claim(url)
    _accepted[raw] = raw
    return raw


def mark(raw: str) -> None:
    """Operator action: declare an existing database disposable (its contents will be erased)."""
    url = check_target(raw)
    engine = create_engine(url, isolation_level="AUTOCOMMIT")
    with engine.connect() as c:
        _same_destination(c, url)
        c.execute(text(_comment_sql(url.database)))
    engine.dispose()


if __name__ == "__main__":  # python -m services.api.tests.db_safety mark --erase-everything-in URL
    if len(sys.argv) == 4 and sys.argv[1:3] == ["mark", "--erase-everything-in"]:
        mark(sys.argv[3])
        print("marked as a disposable test database")
    else:
        sys.exit("usage: python -m services.api.tests.db_safety mark --erase-everything-in <url>")
