# Independent review handoff (single entry point)

> **SUPERSEDED. Do not review from this file.** Use [`docs/final-release/REVIEWER-HANDOFF.md`](../final-release/REVIEWER-HANDOFF.md) (release candidate 3). This is the Phase E-03 record as of RC1; several statements below are out of date: a team-signed APK now exists, the instructor demo runs the RC3 backend, and the paid-path gate was widened in RC3.

**Approval: PENDING.** The academic release is otherwise complete; independent approval is still required before any live AI activation. Everything listed here was built and self-checked by Claude, an AI coding assistant. None of it is independent. The reviewer must have had no part in the implementation.

| Item | Value |
|---|---|
| Repository | Private GitHub repository; local clone `Adhyay-AI-publish` |
| Branch to review | `feature/phase-e-03-academic-release` (built on E-02, E-01 and QA-01-R5) |
| **Release candidate** | Local tag `academic-release-rc1` (not pushed) on branch `feature/phase-e-03-academic-release`. Its last code-changing commit is `16ad602` (signing tooling for the academic-demo APK). The previous code commit, `f1d588c7af898288a0d2d491dff4dc40a681c737`, is what the E-03 suites ran against; `16ad602` changes only the Gradle signing-password source and adds two release scripts |
| Shareable copy | Sanitised snapshot `Adhyay-AI-Final-Delivery/review/adhyay-academic-release-rc1.tar.gz` (made with `scripts/privacy/release-snapshot.sh`; its scan passes) |
| Frozen evaluation | Final set `docs/qa-01-r4/evidence/r4_final_eval.jsonl` (SHA-256 `8f3499d6…d8a4`), freeze `4a2e3b1`, run once at `9e785e1`. **Consumed: do not re-run with paid calls** |

## Reproduce (no paid calls)

```sh
uv sync --frozen
createdb adhyay_review_test
export ADHYAY_TEST_DATABASE_URL=postgresql+psycopg:///adhyay_review_test

uv run pytest -q                                                   # 840 expected
PYTHONPATH=. uv run python scripts/eval/verify_r5_evidence.py --out /tmp/r5.json   # 61/61
uv run pytest services/api/tests/test_trace_integrity.py           # replays 920 stored replies
uv run pytest services/api/tests/test_runtime_budget.py services/api/tests/test_live_preflight.py
cd apps/mobile && flutter test                                     # 703 expected, 4 skipped
flutter test test/core/build_profile_test.dart test/features/answer_kind_test.dart
cd ../.. && scripts/privacy/release-snapshot.sh HEAD /tmp/snapshot.tar.gz   # all PASS
```

## What to check, and where

| Area | Read | Expect |
|---|---|---|
| R5 benchmark evidence | `docs/qa-01-r5/FROZEN-BENCHMARK-RESULTS.md`; raw replies in `evidence/e2-records.json`; sample 10 cases by hand | 0/83 contradicted and 0/25 insufficient accepted; 58/67 supported accepted |
| E3 live evidence | `docs/qa-01-r5/LIVE-RAG-EVALUATION.md`; `evidence/sanitized/e3-records.json` | 32 displayed sentences supported; 25 citations exact; 19/22 answerable questions answered usefully |
| Trace integrity | `docs/phase-e-01/TRACE-INTEGRITY-REPORT.md`; `semantic_verifier.judge_traced` | Per-call records; decisions unchanged (hash files in `docs/phase-e-02/evidence/`) |
| Runtime budget | `services/api/ai_ledger.py`; `docs/phase-e-02/BUDGET-ENFORCEMENT-REPORT.md` | Worst case reserved before any call; every limit checked under one lock |
| Concurrent reservations | `test_concurrent_reservations_never_pass_the_total` (12 threads) | Never more than the cap |
| Authentication and authorisation | `tutor.create_turn` (`authorised()` before and after the answer); `test_fallback_never_bypasses_authorisation` | 403 and no ledger row without a grant; 401 without identity |
| Extractive fallback | `tutor.live_answer`; `test_live_failures_fall_back_*`, `test_a_refused_reservation_*` | Textbook words with a notice; nothing sent if accounting is unavailable |
| APK configuration isolation | `apps/mobile/lib/core/config/build_profile.dart`, `android/app/build.gradle.kts`, `res/xml/network_*.xml`; `docs/phase-e-03/SIGNED-DEMO-BUILD.md` | A normal release never accepts plain HTTP or the emulator; the academic-demo build permits loopback only |
| Live activation restrictions | `services/api/settings.py` (`live_limits`), `live_preflight.py`, `scripts/demo/demo-service.sh` (`ADHYAY_DEMO_LIVE_ENV`) | Default off; preflight-gated; never on the instructor profile |

## Known limitations (the reviewer should weigh these)

- **Evidence base.**
  - The test sets are small and self-authored.
  - E3 was classified by the same agent that built the system.
  - The semantic checks are not a guarantee of correctness.
- **Usability losses.**
  - Rule-layer false contradictions (Bangla number words, synonyms) lose some correct answers to the excerpt fallback.
  - Truncation on long excerpts.
- **Extractive mode.** Word overlap can surface an unrelated passage. For example, "Why is the sky blue?" returned the water-cycle page on the Science and Maths book (4 Dec 2026).
- **Untested.** The academic-demo APK was verified only with a debug-signed TEST build on an emulator. There has been no team-signed build and no physical phone.
- **Demo stability.** The cause of the instructor API stops is a hypothesis (SIGBUS on mapped files from the external disk). The supervisor's silent exit is unexplained.
- **History.** The repository history still contains a personal email address and spend amounts (`REPOSITORY-PRIVACY-REPORT.md` in Phase E-02; snapshot procedure in Phase E-03).

## Reviewer verdict

Record it in `docs/phase-e-02/INDEPENDENT-REVIEW-CHECKLIST.md` (sign-off table).
