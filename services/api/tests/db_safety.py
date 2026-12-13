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
   names that exact host. In GitHub Actions the loopback port is the job's own PostgreSQL
   service container, which reports a Docker bridge address; see `_ci_service`. Nothing may
   redirect the connection away from the URL's own name and host: connection options in the
   query string (`dbname`, `host`, `port`, `service`, …) and non-local libpq environment
   variables (`PGHOST`, `PGHOSTADDR`, `PGSERVICE`, …) are refused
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

import ipaddress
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
LOOPBACK_HOSTS = {"localhost", "127.0.0.1", "::1"}
# Container bridge networks: RFC 1918 and IPv6 unique-local only. `ipaddress.is_private` is wider
# (documentation, benchmarking and other reserved ranges), so it is not used.
BRIDGE_NETWORKS = tuple(
    ipaddress.ip_network(n) for n in ("10.0.0.0/8", "172.16.0.0/12", "192.168.0.0/16", "fc00::/7")
)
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


def _same_destination(c, url: URL, environ: Mapping[str, str] = os.environ) -> None:
    """The connection must have reached the database and server the URL names (R2-01)."""
    reached, address = c.execute(text("SELECT current_database(), host(inet_server_addr())")).one()
    if reached != url.database:
        raise UnsafeTestDatabase(
            f"the connection reached {reached!r}, not the named database {url.database!r}; "
            "something in the URL or environment redirected it"
        )
    # A remote server is reachable only through the explicit ALLOW_REMOTE opt-in, which names
    # the URL's own remote host (the checked name, not this address). It never covers a local
    # URL: a loopback port that leads elsewhere is a tunnel, not a named remote host.
    host = _host(url)
    remote_allowed = not _local(host) and environ.get("ADHYAY_TEST_DATABASE_ALLOW_REMOTE") == host
    if address is not None and address not in ("127.0.0.1", "::1") and not remote_allowed:
        if not _ci_service(c, url, address, environ):
            raise UnsafeTestDatabase(f"the connection reached a non-local server ({address})")


def ci_database_name(environ: Mapping[str, str] = os.environ) -> str | None:
    """This GitHub Actions run attempt's own database, or None outside a well-formed run."""
    run, attempt = environ.get("GITHUB_RUN_ID", ""), environ.get("GITHUB_RUN_ATTEMPT", "")
    numeric = all(v.isascii() and v.isdigit() for v in (run, attempt))
    if environ.get("GITHUB_ACTIONS") != "true" or not numeric:
        return None
    return f"adhyay_ci_{run}_{attempt}_test"


def _ci_service(c, url: URL, address: str, environ: Mapping[str, str]) -> bool:
    """GitHub Actions publishes the job's PostgreSQL service container on the runner's loopback
    port, so the server reports its own Docker bridge address, not 127.0.0.1. That server is
    accepted only when the URL names loopback, the address is on a private bridge network, and
    the server itself holds the database created for this exact run attempt
    (`ci_database_name`): a long-lived server reached through a stray tunnel or port forward
    has no such database. Every other check (name, production, marker or empty) still applies
    to the database being claimed."""
    expected = ci_database_name(environ)
    if expected is None or _host(url) not in LOOPBACK_HOSTS:
        return False
    try:
        ip = ipaddress.ip_address(address)
    except ValueError:
        return False
    if not any(ip in net for net in BRIDGE_NETWORKS if net.version == ip.version):
        return False
    found = c.scalar(text("SELECT count(*) FROM pg_database WHERE datname = :n"), {"n": expected})
    return bool(found)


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
