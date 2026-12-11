# Database safety closure (R2-01)

**Fix:** commit `ab096ee`, `services/api/tests/db_safety.py`.
**Evidence:** `services/api/tests/test_db_safety.py`; `docs/qa-01-r2/evidence/db_guard_attack.sh`.

## The defect

`check_target` validated `url.database` and `url.host`. libpq also honours connection options in the query string (`dbname`, `host`, `hostaddr`, `port`, `service`, `servicefile`) and the environment variables `PGHOST`, `PGHOSTADDR`, `PGSERVICE` and `PGSERVICEFILE`, and these override the URL. QA-01-R2 showed two consequences:
- `…/adhyay_r2_marked_test?dbname=adhyay_r2_emptyvictim` was accepted, and the connection reached the victim database;
- `…localhost/…?host=192.0.2.1` attempted a remote connection.

The marker check limited the damage to **empty** databases, and the marker was written to the named database instead of the one reached.

## The correction

| Layer | Rule |
|---|---|
| Before connecting | Any redirecting query option is refused, whatever its case, percent-encoding or repetition (`refusing connection option(s) …`). `PGHOST`/`PGHOSTADDR` set to a non-local host, or `PGSERVICE`/`PGSERVICEFILE` set at all, is refused. A local `PGHOST` (a socket path, `localhost`) is still allowed. |
| After connecting, before any read or write | `current_database()` must equal the database the URL names. `inet_server_addr()` must be a Unix socket or loopback, unless the explicit `ADHYAY_TEST_DATABASE_ALLOW_REMOTE` opt-in is set. The operator `mark` command applies the same check. |

## Verification

**Reproduction before the fix** (test-first): the 14 new tests **failed** on the unfixed guard. That covered 9 query-option forms, 4 environment variables, and an end-to-end redirect to a sentinel database.

**After the fix:**

| Check | Result |
|---|---|
| `test_db_safety.py` | **31 passed**: 17 existing and 14 new |
| QA-01-R2 sentinel attack script against the fixed guard | 16/16 as expected; every sentinel unchanged |
| The two original bypass URLs | Both refused before connecting |
| End-to-end redirect test | Refused. Neither the named nor the victim database was marked or written. |
| Full backend suite on the final commit | see `FINAL-CLOSURE-REPORT.md` |

**Sentinel databases only.** The instructor and developer databases were never targets.

**Residual:** a deliberate operator can still mark a wrong database by hand. Marking is an explicit, named command (`mark --erase-everything-in`).

**Closure:** implemented and verified by Claude. This has **not** been independently reviewed.
