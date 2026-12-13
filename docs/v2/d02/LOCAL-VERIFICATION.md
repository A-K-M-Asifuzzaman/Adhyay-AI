# D-02 local verification (13 Dec 2026)

**Every result here is a local run on the presentation Mac.** GitHub Actions is blocked by billing, so none of this is CI. The candidate is `release/demo-2026-12-15`, and the backend checks ran against `adhyay_d02_demo_test` on port 8303.

## Backend

| Check | Result |
|---|---|
| `make check` (ruff lint and format) | pass |
| Full `pytest` | **1,202 passed**, 0 skipped. That is 1,165 plus 37 pilot tests. One earlier run had a single failure that did not recur on two reruns |
| Database-safety tests | pass (in the full suite) |
| OpenAPI drift | the regenerated contract is current. The only change is that `provenance_status` gains `ai_generated` |
| OSV vulnerability check (both lockfiles) | pass, 231 packages |

## Flutter

| Check | Result |
|---|---|
| `dart format` | 0 changed (201 files) |
| `flutter analyze` | no issues |
| `flutter test --exclude-tags golden` | **619 passed**, 4 skipped (the live tests, which skip by design) |
| Goldens | All 285 render. Re-rendering changes exactly the 197 files already approved for re-baselining, and D-02 changed none. Canonical acceptance waits for the CI-runner render |

## Real-backend checks (port 8303, final code)

| Check | Result |
|---|---|
| Live API checks (`scripts/eval/i01a_live_api.py`) | 38/38 cold, 38/38 warm |
| Demo journey (`scripts/eval/d01_journey.py`) | 16/16 |
| NCTB practice pilot (`scripts/eval/d02_practice_pilot.py`) | 23/23 |
| Health (`scripts/ops/check_services.sh`) | 18/18 |

## On device

| Run | Result |
|---|---|
| Android API 36 emulator, existing journey (`integration_test/backend_journey_test.dart`) | 12/12 steps pass |
| Android API 36 emulator, NCTB journey (`integration_test/d02_nctb_journey_test.dart`), final build against the final backend | **Pass**, 37 screenshots, no layout overflow. The NCTB PDF downloaded in 17 s and the AI Teacher answered in 17 s with a matching citation. Chapter Fourteen practice served pilot questions labelled as AI-generated |
| iOS 26.5 simulator, existing journey (D-01) | 12/12 steps pass |

## Defects found and fixed in D-02

- **Back closed the app on Android.** On API 36, Back on a tab root closed the app instead of returning to Home. The manifest now sets `android:enableOnBackInvokedCallback="false"`.
- **Practice notice on NCTB questions.** It read "written for Adhyay's demonstration book"; it now shows its own notice.
- **Importer gaps.** It could import without an accept verdict, a "reject" could be outvoted, and a quote crossing paragraphs could cite a passage without the answer. Each is now refused.
- **Predictable answer position.** The correct option sat in a predictable position (12 of 21 in second place); options are now shuffled per question.

## Known limitations

- **Turn timeout under load.** On Android, the emulator shares the Mac's CPU with the backend. One AI Teacher turn took 16.4 s against the 15 s turn timeout. Try again recovers it, and the timeout itself is unchanged; that is D-03 performance work.
- **First answer after a server start.** It takes about 14–15 s, so warm the server first (see the runbook).
- **NCTB practice coverage.** It is a 26-question pilot in three chapters. The questions are machine-checked, not teacher-reviewed.
- **Not resolved:** AppLink is provider-blocked, and the 20-learner p95 is above target.
