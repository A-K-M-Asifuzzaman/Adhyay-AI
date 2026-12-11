# Phase E-02 independent review checklist

**Approval: PENDING (4 Dec 2026).** Everything in QA-01-R1 to release candidate 3 was built and checked by Claude, so none of it is independent; the RC2 adversarial self-review ended `RC2_INDEPENDENT_REVIEW_BLOCKED` for that reason. **Review release candidate 3** (local tag `academic-release-rc3`; entry point `docs/final-release/REVIEWER-HANDOFF.md`) and use this checklist for the runtime controls. A reviewer who took no part must work through this list and sign the table at the end. Every step runs offline: no paid call, and no change to the instructor demo.

**Code to review:** tag `academic-release-rc3` on branch `feature/phase-e-03-academic-release` (it contains all of Phase E-02). Earlier packages: `docs/phase-e-01/INDEPENDENT-REVIEW-PACKAGE.md` (R5 and E-01).

## Setup (once)

```sh
cd <worktree> && uv sync --frozen
createdb adhyay_review_test          # name must match adhyay_*test*
export ADHYAY_TEST_DATABASE_URL=postgresql+psycopg:///adhyay_review_test
```

## Checks

| # | Area | Do | Expect |
|---|---|---|---|
| 1 | R5 evaluation evidence | `PYTHONPATH=. uv run python scripts/eval/verify_r5_evidence.py --out /tmp/r5.json`; sample 10 E2 cases by hand against `docs/qa-01-r5/evidence/e2-records.json` | 61/61; your samples agree |
| 2 | Trace attribution fixes | `uv run pytest services/api/tests/test_trace_integrity.py`; read `docs/phase-e-01/TRACE-INTEGRITY-REPORT.md` | 12 passed, including the replay of all 920 stored replies |
| 3 | Runtime budget enforcement | `uv run pytest services/api/tests/test_runtime_budget.py`; read `services/api/ai_ledger.py` (about 180 lines). The setting `ADHYAY_OPENAI_SESSION_CAP_USD` is a rolling 24-hour limit per learner, not per client session | 46 passed; every limit is checked before the insert, under the lock |
| 4 | Concurrent reservation safety | Read `Ledger.reserve`; re-run `test_concurrent_reservations_never_pass_the_total` several times | Never more than the cap; exactly 3 of 12 succeed |
| 5 | Fallback behaviour | Read `tutor.live_answer`; run the `test_live_failures_fall_back_*` and `test_a_refused_reservation_*` cases | Textbook words with a notice; nothing sent when accounting is unavailable; no generated text leaks |
| 6 | Source authorisation | `test_fallback_never_bypasses_authorisation`; check that `authorised()` runs before `live_answer`, and again after it, in `tutor.create_turn` | 403 and no ledger row when the grant is missing; 401 without identity |
| 7 | Model configuration integrity | Compare `docs/phase-e-02/evidence/decision-hashes-e01.json` with `-e02.json`, and `verifier-hashes-e02.json` with the R5 freeze record | Identical; only `extractive_answer` and `NOTICES` changed in `grounding.py` (`git diff a59ec9a -- services/api/grounding.py`) |
| 8 | Mobile response labelling | `cd apps/mobile && flutter test test/features/answer_kind_test.dart test/visual/answer_kind_goldens_test.dart`; view the 8 `teacher-*-state_*.png` goldens | 15 and 8 passed; labels never claim correctness |
| 9 | Live activation safeguards | `uv run pytest services/api/tests/test_live_preflight.py`; run `python -m services.api.live_preflight` with no live variables | 4 passed; the preflight fails in extractive mode and never prints a key or amount |
| 10 | No amounts reach learners | `test_a_live_answer_is_reserved_settled_and_no_amount_reaches_the_learner` | `cost_usd` is null in every event |
| 11 | No money or secrets in the tree | `git grep -nE '\$ ?[0-9]+\.[0-9]'` and the credential patterns in `REPOSITORY-PRIVACY-REPORT.md` §2 | Only the documented R5 original |
| 12 | Paid-path activation gate (RC3) | `uv run pytest services/api/tests/test_paid_activation_gate.py`; read `Settings.paid_calls_are_capped` and `docs/phase-e-03/LIVE-ACTIVATION-PREFLIGHT.md` (scope table) | 42 passed; no paid path (generation, claim checks, embeddings, owner tools) runs without its activation, limits, key and grant |
| 13 | Full suites | `uv run pytest -q`; `flutter analyze && flutter test` | 882 passed; 703 passed, 4 skipped |

## What to look for in particular

- Can any path reach `provider.generate` for an external provider without `CURRENT` holding an allowance? It should not, because `LedgerBudget` refuses.
- Can a failure after a successful generation display generated text that was not checked? It should not: unverifiable claims are replaced by excerpts.
- Is any reservation released below its worst case without measured usage? It should not be.
- Do the label texts ever say "verified" or "correct"? They should not.

## Reviewer sign-off

| Field | Entry |
|---|---|
| Name, role, independence statement | Codex reviewed independently of Claude’s implementation |
| Date | 4 December 2026 |
| Checks re-run (numbers) | 100 focused backend tests, 920 saved verifier decisions, 61/61 offline checks and 200 SHA-256 checks. Instructor application pin, health and readiness confirmed. |
| Findings | [RC3 independent review](../v2/RC3-INDEPENDENT-REVIEW.md) |
| Verdict: approve, approve with conditions, or reject | Approved for the self-authored extractive academic demo. Live activation still requires a separate owner and quality decision. |
