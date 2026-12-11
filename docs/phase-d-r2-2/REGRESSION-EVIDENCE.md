# Regression evidence (Phase D-R2.2)

All commands ran on 2026-11-30 at the branch head. Numbers are as printed; exit codes are those of the commands themselves.

## 1. Suites

| Command | Result | Exit |
|---|---|---|
| `uv run ruff check services contracts` | all checks passed | 0 |
| `uv run ruff format --check services contracts` | all formatted | 0 |
| `uv lock --check` | lockfile consistent | 0 |
| `uv run pytest -q` (local test database) | **596 passed** (554 before) | 0 |
| Backend rights matrix: `test_rights_remediation`, `test_migration_safety`, `test_attribution_rights`, `test_rights_conditions`, `test_explicit_excerpt_terms`, `test_practice_authorization` | **98 passed** | 0 |
| Migration tests: `test_migration_safety.py` (scratch databases, dropped) | **8 passed** (5 before) | 0 |
| `dart format --set-exit-if-changed lib test integration_test` | no changes | 0 |
| `flutter analyze` | no issues | 0 |
| `flutter pub get --enforce-lockfile --offline` | lockfile honoured | 0 |
| `flutter test` | **442 passed, 4 skipped** (398 and 3 before) | 0 |
| App rights matrix: `test/security`, `open_session_test`, `answer_authorization_test` | **130 passed** | 0 |
| Live, opt-in: `flutter test test/live --dart-define=ADHYAY_LIVE=true …` against a local API (port 8010), the Firebase Auth Emulator and a disposable copy of the live database | **4 passed**: the 3 previously skipped isolation tests and the new rights test | 0 |
| `flutter build apk --debug` | built; merged manifest carries both backup attributes | 0 |
| `flutter build ios --simulator --debug` | built | 0 |
| iOS Simulator run (iPhone 17 Pro) | `offline/` carries `com.apple.metadata:com_apple_backup_excludeItem: com.apple.MobileBackup` | — |
| Secret scan of the diff (API keys, private keys, passwords) | 0 matches | — |

**The 4 skipped tests** are the opt-in live tests (`test/live`). They need a running API and the auth emulator, and they ran separately (row above).

**Live-test setup:**
- Port 8000 was already in use by a server started earlier from another checkout. It was left running; the live tests used port 8010 through `ADHYAY_API_BASE_URL`.
- The database copy was made with `pg_dump`, because the original was in use. It was upgraded to 0012 and dropped afterwards.

## 2. The probes from the second-pass review

| Probe | Test | Before (D-R2.1) | Now |
|---|---|---|---|
| A: refusal after `activeBook`, production wiring | `withdrawal_integrity_test.dart`: "HTTP 404/403: every file is deleted and the deletion is true"; "a deletion that fails stays pending" | copy left on disk, marked deleted, listed again after a display re-grant | files gone or pending; nothing readable offline after a display-only re-grant |
| B: stale `allowed` after withdrawal | `publication_race_test.dart`: "probe B" | file published; listed after restore | refused; the record matches the files; stays unavailable |
| C: lost record next to a stuck copy | `withdrawal_integrity_test.dart`: "probe C" | trusted, listed | lost trust; refused offline; reconciliation deletes it |
| D: external answer while unreachable | `answer_authorization_test.dart` and `open_session_test.dart`: "probe D" | kept indefinitely | taken down within the interval |

## 3. Mutation checks (disposable copies only)

Each protection was disabled in a `git archive` copy of the head (backend tests on a separate scratch database). The relevant tests were then run; a check passes when they fail.

**Backend:**

| Finding | Mutation | Result |
|---|---|---|
| F1 | incomplete grants served (`display_complete` removed from `student_visible`) | 1 failed |
| F1 | `record()` accepts incomplete terms | 12 failed |
| F1 | default allowance restored in `excerpt_allowance` | 1 failed (after adding `test_the_allowance_is_never_defaulted_even_if_reached`; it went undetected before, the only gap found here) |
| F6 | original `query.limit(3)` lookup restored | 1 failed |
| F8 | practice always shown | 5 failed |
| F8 | stored citations without today's attribution | 1 failed |
| S2 | allowance counted per revision again | 1 failed |
| S2 | 0011 issued-citations downgrade guard removed | 1 failed |
| 0012 | downgrade guard removed | 1 failed |
| S3 | server visible-character check removed | 4 failed |

**App:**

| Finding | Mutation | Result |
|---|---|---|
| F2 | refusal no longer withdraws through the library | 3 failed |
| F2 | deletion recorded without checking disk | 6 failed |
| F2 | files found only through listings | 6 failed |
| F2 | a display re-grant restores (the old rule) | 3 failed |
| F3 | offline keeps protected answers | 3 failed |
| F3 | a stale reply is applied | 2 failed |
| F3 | no re-check on the access epoch | 4 failed |
| F4 | publication ignores the generation | 5 failed |
| F4 | no lock around publication | 5 failed |
| F4 | deletion recorded while a download runs | 3 failed |
| F4 | PDF not kept with the tombstone | 1 failed (after adding "withdrawn while the PDF downloads"; it went undetected before) |
| F5 | missing ledger trusted | 1 failed |
| F5 | sign-out swallows a failed deletion | 1 failed |
| S3 | app visible-character check removed | 1 failed |
| S4 | iOS exclusion skipped | 1 failed |

## 4. Defects found while fixing (beyond the review)

| Found by | Defect | Fixed in |
|---|---|---|
| Stage B tests | A completed download never wrote the rights record, so the new missing-record rule would have taken every download for lost trust | `58aa36c` |
| Stage B tests | `entries()` skipped sweeping stale temporary files while trust was lost | `58aa36c` |
| Stage D tests | A withdrawal that arrived before the download wrote anything left the download's PDF behind, while the record said it was deleted | `7b2d2ce` |
| Stage D tests | A PDF whose naming record was deleted first was forgotten by a retried purge | `7b2d2ce` |
| Stage E | Stored practice results replayed from the submit cache bypassed the check | `b2a854d` |
| Mutation pass | Two protections had no failing test (rows marked above) | `8b87013` |
