# QA-01 test inventory verification

Every suite below was re-run independently in the isolated audit worktree (`Adhyay-AI-qa01`, detached from the instructor demo) at `f362a8c`. The audit used its own disposable PostgreSQL database (`adhyay_qa01_test`). Results come from machine-readable runner output (Flutter `--machine` JSON, pytest JUnit XML), not from console summaries.

## Reported vs reproduced

| Claim (UI-07) | Reproduced | Evidence |
|---|---|---|
| 669 Flutter passes | **669 passed, 4 skipped, 0 failed**, exit 0 | `flutter test --machine`: 673 test results, parsed per test |
| 189 golden comparisons | **189 passed** (`flutter test --tags golden`) | 8 files tagged `@Tags(['golden'])`; every file that calls `matchesGoldenFile` carries the tag |
| Goldens inside the 669, not added to it | **Confirmed**: 480 non-golden passes (`--exclude-tags golden`, plus 4 skips) + 189 golden = 669 | Both runs in this audit |
| 615 backend passes | **615 passed, 0 skipped, 0 failed**, 4 warnings, exit 0, 216 s | JUnit XML: 615 test cases, `skipped=0` |
| Four isolated live checks | See [ADVERSARIAL-TEST-RESULTS.md](ADVERSARIAL-TEST-RESULTS.md) (run against an audit-only stack) | — |

## The four skips

All four are the opt-in live tests, skipped unless `--dart-define=ADHYAY_LIVE=true`:
- `live_rights_test.dart`: S5 (server revocation refused everywhere);
- `live_isolation_test.dart`: F01 (disabled account cannot write through another's token), F03 (concurrent PDF downloads), F04 (Stop semantics).

No other `skip:` exists in `apps/mobile/test`. Backend conditional skips (`test_ocr_quality` real-Tesseract round trips, `test_pilot_rehearsal`) ran here because Tesseract and Poppler are installed (0 skips). **In CI they skip silently** (QA01-L05).

## Inventory continuity since the security baseline

Per-test names were compared between `1f13365` (D-R2.3: 469 passed, 4 skipped, of which 66 goldens) and `f362a8c`:

- **Added:** a net 200 tests (UI-01 to UI-07): 473 → 673 results, or 206 new names, of which six replace renamed tests.
- **Missing by name: six,** all renames with assertions preserved:
  - the four `contrast_test.dart` groups, renamed from "Jamdani Day/Night" to "Forest Day/Night" with identical contrast assertions over the new palette;
  - "marigold is too light for body text on Jamdani Day surfaces", replaced by "gold is too light for body text on Forest Day surfaces" (the same design rule for the new accent);
  - "production never routes to the showcase or the concept designs", replaced by "production never imports the developer showcase", which now checks every production file rather than three.

  All six changed in `16c2664` (UI-02). The UI-02 report states "no baseline test missing" without mentioning the renames (**QA01-I02**, disclosure only).
- **Silently dropped tests: none.**

| Area | Flutter tests |
|---|---|
| `test/features` | 203 |
| `test/security` | 134 |
| `test/visual` (goldens) | 117 |
| `test/design` (72 golden + 28 others) | 100 |
| `test/core` | 77 |
| `test/app` | 19 |
| `test/shared`, `theme`, `l10n`, `architecture` | 19 |
| `test/live` (opt-in) | 4 |

## Test quality

Counting tests says little about protection, so the security-critical guards were **mutated one at a time** in the audit worktree. Each mutant was applied, the suite run, and the file restored with `git checkout`; the worktree was verified clean after every run. Results and the failing test that detected each mutant are in [ADVERSARIAL-TEST-RESULTS.md](ADVERSARIAL-TEST-RESULTS.md#mutation-testing).

Other quality checks:

| Check | Result |
|---|---|
| Goldens auto-updated inside tests (`autoUpdateGoldenFiles`, custom comparator) | None |
| Trivial assertions (`expect(true, …)`) | None |
| Backend tests with no assertion | One (`test_legacy_fixtures_remain_valid_without_new_fields`). It is legitimate: Pydantic `model_validate` raises on failure. |
| Golden images tracked | 438 PNGs tracked in the repository |
| Live tests hard-coded to `127.0.0.1:8000` / `:9099` | The demo's ports (8016/9199) are never used. The isolation therefore depends on those defaults, which is safe as written. |

## Coverage gaps (not failures)

- **QA01-L05, CI:**
  - Goldens (189) never run in CI, by design: macOS renders.
  - The OCR and pilot-rehearsal tests skip silently on the Ubuntu runner, which has no Tesseract or Poppler.
  - Flutter CI does not enforce the lockfile.
  - CI last ran on 28 November 2026, because no branch after `dev@2150c28` was pushed. All of the D-R2 and UI work has only local test evidence.
- **Startup retry with real plugins:** see hypothesis H1 in ARCHITECTURE-REVIEW.
- **Production Firebase mode:** `auth_mode=firebase` against a real project has no test (no project exists). Unit tests cover the emulator and injected-verifier paths.
