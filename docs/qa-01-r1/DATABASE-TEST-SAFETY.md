# Database test safety (L03, raised to immediate priority)

## Entry points audited

| Entry point | Destructive operation | Before | After |
|---|---|---|---|
| `services/api/tests/test_live.py` | `alembic downgrade base` / upgrade, row writes | URL from `ADHYAY_TEST_DATABASE_URL`, **defaulting silently to `adhyay_test`**; no checks | `URL = disposable_url()` at import: unsafe targets fail collection before any fixture runs |
| `services/api/tests/test_slice.py` (imported by 17 modules for `URL`, `engine`, `connection`) | Upgrade to head, seed, row deletes, downgrade to `0001` | Same default, no checks | Same guard |
| `services/api/tests/test_migration_safety.py` | Creates and drops `adhyay_mig_<uuid>` scratch databases through an admin connection | Admin connection on the unvalidated URL | URL comes from `test_slice` (guarded). Drops only the name it created in the same fixture. |
| `apps/mobile/test/live/*.dart` (opt-in) | `psql` writes to `ADHYAY_LIVE_DB` (grant revocation, reads) | Any database name, default `adhyay_phase0e_live` | `setUpAll(requireDisposableDatabase)`: name pattern, deny-list and marker required before any statement |
| `scripts/demo/*.sh` | `createdb` only when the database is absent; never drops or truncates | — | Unchanged; the demo manager never re-imports into an existing database |
| CI (`.github/workflows/ci.yml`) | Same as the tests, on a service container `adhyay_test` | — | Compatible: an empty container database is claimed automatically |

There are no other `drop_all`, `TRUNCATE`, `DROP DATABASE`, `dropdb` or direct `ADHYAY_TEST_DATABASE_URL` reads in `services/` or `scripts/`. A test now fails if any test module reads the variable directly.

## Policy (`services/api/tests/db_safety.py`)

Steps 1–4 run **before any connection is opened**:

1. `ADHYAY_TEST_DATABASE_URL` must be set; there is no default database.
2. `ADHYAY_ENV=production` is refused.
3. The URL must be PostgreSQL. The name must match `adhyay_*test*` and must not be deny-listed: `adhyay_instructor*`, `adhyay_demo*`, `adhyay_dev*`, `adhyay_prod*`, `adhyay_books*`, `postgres`, `template*`. The name alone is never sufficient.
4. The host must be local (Unix socket or loopback), unless `ADHYAY_TEST_DATABASE_ALLOW_REMOTE` names that exact host.
5. **Ownership marker:** the database comment must equal `adhyay-disposable-test-database`.
   - An **empty** database (no tables outside the system schemas) is claimed by setting the comment.
   - A database **with data and no marker is refused**. An operator must run `python -m services.api.tests.db_safety mark --erase-everything-in <url>` deliberately.

Nothing is written before step 5 has established that the database is already marked or empty.

The live Flutter tests apply the same name rules (also allowing `adhyay_*_live` for live stacks) and require the marker.

**Developer impact:** an existing local `adhyay_test` that already holds tables is refused until marked. CI is unaffected, because its container database starts empty.

## Negative controls (`services/api/tests/test_db_safety.py`)

Sentinel databases are created and dropped by the test module itself, and their contents are checked after every refusal.

| Control | Result |
|---|---|
| Missing configuration | Refused ("not set") |
| `ADHYAY_ENV=production` | Refused |
| Names: `adhyay_instructor_ui06r3`, `adhyay_instructor_test`, `adhyay_demo`, `adhyay_demo_test`, `adhyay_dev`, `adhyay_books_local`, `postgres`, `template1`, `my_test_db`, `adhyay_phase0e_live` | Each refused **without connecting**: the host is `no-such-host.invalid`, so any connection attempt would have failed with a different error |
| Remote host | Refused unless named in `ADHYAY_TEST_DATABASE_ALLOW_REMOTE` |
| Sentinel `adhyay_sentinel_test_*` holding a row, unmarked | Refused; row and comment unchanged |
| Fresh empty `adhyay_fresh_test_*` | Claimed (marker set), then accepted |
| Static check | No test module reads the variable except through `db_safety`. The check itself was confirmed to catch a direct read and ignore a docstring mention. |

**Additional evidence:**
- **No URL set:** `pytest services/api/tests/test_live.py` stops at collection with `UnsafeTestDatabase: ADHYAY_TEST_DATABASE_URL is not set`, before any fixture runs.
- **The real instructor database was never used as a test target.** An attempt to demonstrate the refusal against it was blocked by the session's safety controls and not retried. The name-level refusal is covered without any connection.
- **Full backend suite** on a fresh disposable database (`adhyay_qa01r1_test`, claimed automatically): see the verification report.
