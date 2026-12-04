# Phase E-02 final activation checklist

**Final implementation commit:** `4227902b5c12b5e9b3078d805ab2cc0de1162423`. Later commits are documentation only.

**Live generation is OFF and was not activated in this phase.** Each box below must be ticked by the named person, in order. Claude cannot tick boxes 1–3.

## Before activation

| # | Gate | Who | Evidence |
|---|---|---|---|
| 1 | Independent review completed and approved (`INDEPENDENT-REVIEW-CHECKLIST.md` signed; covers the R5 package too) | Independent reviewer | Signed table and a review reference |
| 2 | Explicit activation approval, in writing, naming the stack and the dates | Owner | Approval message |
| 3 | Runtime limits set in the **private** environment: `ADHYAY_OPENAI_TOTAL_CAP_USD`, `ADHYAY_OPENAI_MONTHLY_CAP_USD`, `ADHYAY_OPENAI_SESSION_CAP_USD`, `ADHYAY_AI_ANSWERS_PER_LEARNER_PER_DAY`, `ADHYAY_AI_CONCURRENT_ANSWERS`, `ADHYAY_OPENAI_MAX_INPUT_TOKENS`, at the approved values. Never committed | Owner | Private env file, mode 600 |
| 4 | Key from the environment only (`ADHYAY_OPENAI_API_KEY`); never in a file under the repository, a log or a chat | Owner | — |
| 5 | A **separate** live stack: its own port, disposable database and blob directory. Never the instructor demo (8016/9199, `adhyay_instructor_ui06r3`) | Operator | Stack details |
| 6 | Migrate that database to head (`0013_ai_spend`) | Operator | `alembic current` |
| 7 | Source permissions: only the self-authored books hold an active `third_party_ai` grant naming `openai`; no NCTB grant | Operator | Preflight output |
| 8 | Set `ADHYAY_TUTOR=openai`, `ADHYAY_CLAIM_VERIFIER=hybrid`, `ADHYAY_RETRIEVAL=hybrid`, `ADHYAY_EMBEDDER=hash`, `ADHYAY_RETRIEVAL_K=4`, `ADHYAY_LIVE_ACTIVATION=approved`, `ADHYAY_INDEPENDENT_REVIEW_REF=<review reference>` | Operator | — |
| 9 | `python -m services.api.live_preflight` prints **LIVE PREFLIGHT PASSED** | Operator | Output, with no key or amount in it |
| 10 | Start the API with the same environment; `/ready` returns ready | Operator | — |
| 11 | Smoke test: at most 5 questions with known outcomes (`docs/course/demo-script-7min.md`, optional segment), on an emulator, with screenshots. **This is a paid step: authorise it separately** | Owner, then operator | Screenshots; ledger rows settled |
| 12 | Confirm the learner never sees an amount (the answer's `usage.cost_usd` is null) and the labels show state A, B or C as expected | Operator | Screenshot |

## Switching back to extractive-only (any time)

1. Stop the live API.
2. Start it without `ADHYAY_TUTOR=openai` (or with `ADHYAY_TUTOR=demo`), and without the key.
3. Check that the AI Teacher shows prepared or textbook answers.

Stored answers keep replaying. The ledger keeps its rows; nothing needs deleting.

**Stop at once** if a learner sees an amount, an unchecked generated sentence, or a source they should not see. Switch back first, then investigate.

## What stays forbidden without a new approval

NCTB processing or grants, public deployment, pushing or merging, rotating or exposing the key, and any paid run beyond the approved smoke test.
