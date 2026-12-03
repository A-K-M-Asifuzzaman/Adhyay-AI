# Database safety verification (L03)

## Entry points inspected

Every backend test that migrates, downgrades, seeds, deletes or drops gets its URL from `URL = disposable_url()`:
- `test_slice.py`, which supplies `URL` to `test_practice`, `test_phase0e`, `test_real_books`, `test_migration_safety`, `test_production_capability`, `test_request_limit`, `test_citation_limits` and others;
- `test_live.py`, which runs `alembic downgrade base` / `upgrade head`;
- `test_db_safety.py`.

Bypass candidates checked:

| Candidate | Finding |
|---|---|
| `alembic env.py` falls back to `Settings.from_env().database_url` (`ADHYAY_DATABASE_URL`) | Every test passes `config.attributes["url"]=URL`. No test calls Alembic without it. |
| `test_contract.py` builds `create_app()` without settings | It is `services.api.mock.create_app`, an in-memory mock with no database. |
| `test_migration_safety` creates and drops scratch databases | It creates `adhyay_mig_<random>` through the guarded admin URL and drops only the database it created. |
| Demo scripts (`demo-service.sh`, `start-demo.sh`) | `createdb` and seeding only when a database is absent or empty. They never drop, truncate or downgrade. |
| Flutter live tests (`test/live`) | `requireDisposableDatabase()` in `setUpAll`: the name must match `adhyay_*(test\|_live)*` outside the deny-list, **and** the marker must be present on that same database. psql writes only to `ADHYAY_LIVE_DB`. A conninfo string such as `dbname=…` cannot pass the `[a-z0-9_]` name rule. |

**Validation order:** `check_target`, with no connection, then `_claim`, which reads the marker and table count. Only after both pass does any fixture create an engine for destructive work. Every refusal below raised `UnsafeTestDatabase` during collection, before any test body ran.

## Adversarial runs with sentinel databases

**Script:** `evidence/db_guard_attack.sh`. **Output:** `evidence/db-guard-attack-output.txt`.

- **Sentinels:** fresh databases named `adhyay_r2_*`, `adhyay_instructor_r2_test`, `adhyay_dev_r2_test` and `adhyay_test_instructor`. Each held an `alembic_version` row and 50 sentinel rows.
- **Target:** the real destructive entry point, `pytest services/api/tests/test_live.py -k migrations_upgrade_downgrade`, which runs `downgrade base`.
- **Check:** a sentinel's data digest, table count and comment were compared before and after each run.

**The real instructor and developer databases were never used as targets.**

| Scenario | Expected | Result | Sentinel |
|---|---|---|---|
| No URL | refused | refused | n/a |
| Data, no marker | refused | refused (marker step) | unchanged |
| Data, near-miss marker (trailing space) | refused | refused | unchanged |
| Instructor-like name `adhyay_instructor_r2_test` | refused | refused (deny-list, no connection) | unchanged |
| Development-like name `adhyay_dev_r2_test` | refused | refused (deny-list) | unchanged |
| Misleading name `adhyay_test_instructor` (passes the name rule) | refused | refused (marker step) | unchanged |
| Percent-encoded deny-listed name | refused | refused (name rule) | unchanged |
| Valid name with `?dbname=` pointing at a victim **with data** | refused | refused | unchanged |
| `ADHYAY_ENV=production` | refused | refused | n/a |
| Remote host | refused | refused before connecting | n/a |
| `ADHYAY_TEST_DATABASE_ALLOW_REMOTE` naming a different host | refused | refused | n/a |
| sqlite URL | refused | refused | n/a |
| URL with no database name | refused | refused | n/a |
| Nameless URL plus `PGDATABASE` pointing at a victim | refused | refused (empty name) | unchanged |
| Empty, correctly named database | accepted and claimed | accepted; marker set | n/a |
| Marked disposable database (re-run) | accepted | accepted | n/a |

**16/16 as expected. No sentinel changed.**

## New finding R2-01 (Low): connection-string query parameters bypass the name and host rules

`check_target` validates `url.database` and `url.host`, but libpq honours `dbname`, `host` (and `service`) in the query string, and these override them. Demonstrated:

| URL | Guard checked | Connection actually reached |
|---|---|---|
| `postgresql+psycopg:///adhyay_r2_marked_test?dbname=adhyay_r2_emptyvictim` | `adhyay_r2_marked_test` | **`adhyay_r2_emptyvictim`** (`disposable_url` accepted it) |
| `postgresql+psycopg://localhost/adhyay_r2_test?host=192.0.2.1&connect_timeout=2` | host `localhost` | a connection attempt to 192.0.2.1: it timed out, whereas `localhost` connects in 0.08 s |

**Impact is limited by step 5.** The marker and table count are read from the database actually connected, so a redirect to a database holding data is still refused (shown above). What gets through is:
- a redirect to an **empty** database of any name or on any host, which is then migrated and downgraded;
- the marker being written to the **named** database, not the connected one.

It needs a deliberately crafted URL.

**Required fix (separate approval):** in `_claim`, compare `current_database()` with `url.database` and `inet_server_addr()` with the local rule, or reject URLs whose query string contains `dbname`, `host`, `hostaddr`, `service` or `port`.

## Retained databases

| Database | Marker | Backend name rule | Use |
|---|---|---|---|
| `adhyay_qa01r1_test`, `adhyay_qa01r1_mut_test` | yes | accepted | disposable |
| `adhyay_qa01r1_live` | yes | **refused** (no `test`). The Flutter rule accepts `_live`. | Flutter live tests only |
| `adhyay_qa01r1_demo` | no | refused | rehearsal demo stack |
| Older phase databases `adhyay_phase0*_test`, `adhyay_test`, `adhyay_r1_test`, `adhyay_r21_test`, `adhyay_r2_test` | no | accepted by name; **refused if they hold data** (no marker) | must be marked deliberately before reuse |
| `adhyay_instructor_ui06r3`, `adhyay_dev`, `adhyay_demo`, `adhyay_books_local` | no | refused | real data; never touched |

**Inconsistency (nit):** the backend and Flutter name patterns differ (`test` against `test|_live`). It does no harm, because each guard protects only its own entry point.

## Closure

**L03: closed** for the finding as raised: destructive fixtures are fail-closed, and validation happens before any destructive statement.

**R2-01:** a residual hardening gap, Low severity, recorded for a separate remediation decision.
