# Test evidence (Phase B4, 2026-11-28)

All results below are from runs in this phase, with their actual exit codes. Nothing is cached or reported from an earlier phase unless marked as such.

## Automated suites

| Suite | Command | Result | Exit |
|---|---|---|---|
| Backend (pytest, isolated PostgreSQL database `adhyay_b4_regression`) | `ADHYAY_TEST_DATABASE_URL=… pytest -q` | **460 passed**, 3 pre-existing deprecation warnings | 0 |
| Ruff lint and format | `ruff check` / `ruff format --check` on `services/` and `contracts/` | clean | 0 |
| Flutter static analysis | `flutter analyze` | No issues found | 0 |
| Flutter unit, widget and golden tests | `flutter test` | **335 passed, 3 skipped** (opt-in live tests) | 0 |

**Golden baselines were not regenerated.** All goldens compared equal against the committed images.

An earlier `flutter test` attempt in this phase failed with `No space left on device`, because the Mac's internal disk was full. After the owner freed space, the suite was rerun with the result above.

## Required checks and where they are covered

| Check | Backend tests | Flutter tests / device |
|---|---|---|
| Authentication | 28 tests matching token/auth (for example invalid and expired tokens, emulator rules) | `password_reset_test`, `redirect_test`; device journey steps 01 and 12 |
| Citation verification | 14 citation tests, plus `test_grounding.py` (48) | `f05_source_identity_test`; device step 06 ("quote matches this page exactly") |
| Practice grading | `test_practice.py` (14) and `test_phase_b2.py` (19) | `practice_test`; device B2 steps 03–07 |
| Offline reading | `test_offline_pack.py` | `offline_reading_test`; device B2 steps 11–13 with the API stopped |
| Account isolation | `test_learners_cannot_access_each_others_objects`, `test_other_user_cannot_submit_turn`, cross-user SSE replay (3), practice isolation | `auth_isolation_test`, `live_isolation_test` (opt-in); device step 11 (second learner sees nothing) |
| Banglish regression | `test_banglish.py` (21), `test_phase_b3.py` (8), `test_terminology.py` (6) | — |
| API spending controls | 25 tests matching budget/spend/cap/ledger (reserve-before-call, fail closed, unknown-usage halt) | — |
| Idempotency and SSE | 32 idempotency tests | `stop_lifecycle_test`; device steps 09–10 (backend restart, Try again) |
| Responsive layout | — | Goldens at 320 dp with 200% text, 390 light and dark, 700×450 at 200%, tablet portrait and landscape; device small-screen check (below) |
| Accessibility | — | `journey_accessibility_test`, `f06_large_text_test`, `contrast_test`, semantics guideline checks in 9 files, reduced motion in 3 files |

## Retrieval evaluations (offline, deterministic, no provider calls)

These scores use the final default terminology: source-named pairs only.

| Frozen set | Supported kept | Unsupported refused | Citations valid |
|---|---|---|---|
| B3-R2 final (22 / 20) | 6 | 20 | 6/6 |
| B3 remediation held-out (23 / 22) | 12 | 22 | 9/9 |
| Initial B3 held-out (18 / 18) | 10 | 18 | 12/12 |
| Instructor script (21 / 4) | 21 | 4 | 34/34 |

The instructor rehearsal through the real API (fallback tutor, hybrid retrieval, k=2) scored **25/25** in Phase B3-R2. The code it exercises is unchanged by B4, apart from the terminology default, which is covered by the offline instructor split above (25/25).

## Device journeys (emulator and simulator)

Screenshots: `docs/screenshots/{android,ios}/`. Logs: `docs/screenshots/*.log`.

| Device | Journey | Result |
|---|---|---|
| Android 16 emulator (1080×2400, 420 dpi), demo backend | `backend_journey_test`: sign in, class, catalogue, reader, grounded answer, cited original page, unsupported question, offline and retry after a backend restart, second learner isolated, password reset | **Pass**, 12 screenshots. See the note below |
| Android 16 emulator | `phase_b2_test` step 1: download, practice, server-graded result, progress, photo | **Pass** |
| Android 16 emulator, **API stopped** | `phase_b2_test` step 2: fresh process reads the downloaded book and its original PDF page | **Pass** |
| Android 16 emulator at 360×640 dp, **font scale 2.0** | Release-mode TEST APK: Home, Learn, AI Teacher, Practice | Rendered without clipping; no overflow or fatal errors in logcat (`evidence/android/small-200pct/`). `home.png` was recaptured in B4-R1 with the corrected wording; the other three are unchanged screens |
| Android 16 emulator | Release-mode TEST APK and profile DEMO APK: install and launch | **Pass** (`ANDROID-RELEASE.md`) |
| iPhone 17 simulator (iOS 26.5) | `backend_journey_test` | **Pass**, 12 screenshots |
| iPhone 17 simulator | `phase_b2_test` steps 1, 3 (camera permission revoked, explained) and 2 (API stopped) | **Pass**, 13 screenshots |
| iPad Pro 13" simulator | `teacher_tablet_test`: answer beside sources, then the original page | **Pass**, 3 screenshots (first attempt blocked by the full host disk; passed after the owner freed space) |

**Note on the backend journey.** Its first Android run, against the demo backend (`ADHYAY_RETRIEVAL=hybrid`, k=2), failed one assertion. The test expects "From 2 pages of the book", but hybrid retrieval cited two passages on the **same** page of the two-page fixture. The answer itself was grounded and correctly labelled (`evidence/android/b2/` and the logs). The test was written for the backend's default retriever and passes against it, on Android and iOS. The test was **not** changed to force a pass.

## Not covered

- **Physical phones:** none were used.
- **A real camera capture:** simulators have no camera; the permission-denied path was verified instead.
- **Live OpenAI generation:** not run in B4 (no spending authorised). The Phase B2 recorded evaluation is the only live evidence.
