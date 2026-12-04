# Phase E-01 independent review package

**Approval status: PENDING.** Claude built the system and ran QA-01-R1 to R5. Everything in this package was prepared by Claude, and none of it is an independent verification. A reviewer who did not take part in the implementation must check it and issue the verdict.

## 1. What is being reviewed

The claim that the live generative AI Teacher, run on the self-authored books with the frozen hybrid verifier, is reliable enough for a private academic demonstration. The QA-01-R5 verdict was `QA_01_R5_EVALUATION_PASSED_PENDING_INDEPENDENT_REVIEW`.

## 2. Baseline

| Item | Value |
|---|---|
| Repository | `Adhyay-AI-publish` (private) |
| R5 branch and head | `feature/qa-01-r5-live-evaluation` at `82db64dda668f4b53bec54a6385a34d699b5a15e` (worktree `Adhyay-AI-qa01-r5`), unchanged by this phase |
| Phase E-01 branch | `feature/phase-e-01-review-preparation` (worktree `Adhyay-AI-phase-e01`), from `82db64d` |
| Freeze commit | `4a2e3b1` (`docs/qa-01-r5/FREEZE-RECORD.md`) |
| E2 record (run once) | `9e785e1` |
| E3 record | `15663f3` |
| Phase E-01 commits | `75b662b` (trace fix), `458c9e3` (usage fix and offline evidence verifier), `ef847d8` (course notes), plus the documentation commit |
| Phase E-02 (added later) | Branch `feature/phase-e-02-runtime-integration`; final implementation commit `4227902` (runtime ledger and fallback `c828381`, mobile response states `f184c90`, live preflight `2343e26`). Review it with `docs/phase-e-02/INDEPENDENT-REVIEW-CHECKLIST.md` |

## 3. Claims to check, with where the evidence is

| # | Claim | Evidence | How to check offline |
|---|---|---|---|
| 1 | The final set was frozen before design work, never tuned on, and run once | `66147d0`; `FREEZE-RECORD.md`; `git log -- docs/qa-01-r4/evidence/r4_final_eval.jsonl` | `verify_r5_evidence.py` (freeze and final-set checks) |
| 2 | E2: 0/83 contradicted, 0/25 insufficient, 58/67 supported accepted | `docs/qa-01-r5/evidence/e2-records.json` (raw replies) | Independent tally in `verify_r5_evidence.py`; sample raw replies by hand |
| 3 | Failed or truncated replies stayed in the denominators and never counted as support | `e2-records.json` (`f164`) | Verifier checks; `decide()` in `semantic_verifier.py` |
| 4 | Confusion matrix and F1 are computed correctly | `e2-analysis.json` | Recomputed cell by cell, independently of `analyse()` |
| 5 | Claim, citation and decision mapping is correct | `e3-records.json` (`final`, `trace.judgments`) | 32 displayed claims re-pass the rule; 25 citations checked against the database |
| 6 | E3: 0 unsupported displayed claims, 0 fabricated citations | `e3-records.json`, `e3-classification.json` | Read the 32 claims against `final.citations[].quote` |
| 7 | Rights: only granted self-authored books were sent; nothing from NCTB | Rehearsal database `adhyay_qa01r1_demo` (grants, `source_kind`) | Verifier check; the rights tests listed in `EVALUATION-EVIDENCE-VERIFICATION.md` |
| 8 | Spending is reserved before sending, atomic, persistent and fail-closed | `openai_tutor.Budget`, tests | Read the code; run the budget tests |
| 9 | Prompt injection: untrusted text is sent as data, and output is validated | `INSTRUCTIONS`, `checked()`, `verify_answer` | Read the code and tests |
| 10 | Unverifiable answers fall back to excerpts or abstain | `tutor.py` `ValueError` branch | `test_unverifiable_generated_claims_are_replaced_by_the_textbook` |
| 11 | The trace fix changes no decision | `TRACE-INTEGRITY-REPORT.md` | `test_trace_integrity.py` (920 replays); decision hashes; mock E3 comparison |

## 4. Commands (no network, no paid calls)

```sh
cd Adhyay-AI-phase-e01
uv sync --frozen
PYTHONPATH=. uv run python scripts/eval/verify_r5_evidence.py --db adhyay_qa01r1_demo --out /tmp/r5-verify.json
ADHYAY_TEST_DATABASE_URL=postgresql+psycopg:///<new disposable *test* db> uv run pytest -q
PYTHONPATH=. uv run python scripts/eval/paid_semantic_eval.py --analyse docs/qa-01-r5/evidence/e2-records.json \
  --model gpt-5.4-mini docs/qa-01-r4/evidence/r4_final_eval.jsonl
```

Do **not** re-run E2 with paid calls: the final set is consumed.

## 5. Known weaknesses the reviewer should weigh

- **Test sets.** Every set was written by the project. The final set has 175 cases; the Banglish subset is 11 supported cases.
- **E3 sample.** 30 questions, classified by the same agent that built the system.
- **Rule-layer false contradictions** cost 8 of 9 lost supported claims in E2: Bangla number words, synonyms, passive voice.
- **Truncation.** 23% of semantic checks were truncated on full-page excerpts in E3. The system fails safe.
- **Two trace attribution defects in the R5 E3 runner,** now fixed. The classification did not depend on the affected fields.
- **`e3-records.json` contains per-answer cost fields,** contrary to the project's no-money rule. It is left unmodified pending the owner's decision.
- **The OpenAI key used in R5 was shared in chat** and has not been rotated (owner's choice).

## 6. Reviewer verdict (to be completed by the reviewer)

| Field | Entry |
|---|---|
| Reviewer name and role | |
| Independence statement | |
| Date | |
| Checks re-run | |
| Findings | |
| Verdict (approve / approve with conditions / reject) | |
