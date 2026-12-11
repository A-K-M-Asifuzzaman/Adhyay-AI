# QA-01-R5 live end-to-end RAG evaluation (E3)

E3 ran only after E2 passed every gate. The run is recorded in commit `15663f3`. Evidence:

- `evidence/e3-records.json`: per question, the retrieval, the candidate answer, each judgment, the final API payload and the latency;
- `evidence/e3-classification.json`.

## Setup

- **Runner:** `scripts/eval/e3_live_rag.py`. The real tutor API runs in process: session → turn → events.
  - Hybrid retrieval with the free hash embedder, `k=4`.
  - OpenAI generation and the frozen hybrid claim verifier, both `gpt-5.4-mini`.
- **Database:** the disposable rehearsal database `adhyay_qa01r1_demo`. Its only books are the three self-authored demo books, each with an active third-party-AI grant naming `openai`. The instructor database was not touched; the runner refuses any database whose name contains `instructor`.
- **Questions:** `docs/qa-01-r4/evidence/e3_live_questions.jsonl` (30: 15 English, 15 Bangla). Types: single, multi-claim, multi-passage, numerical, scientific, unanswerable, ambiguous, irrelevant-evidence and code-switching.
- **Limits:** one shared in-memory budget with worst-case reservation before every request. At most 30 generations and 120 verifications. Turns are not retried.
- **Wiring check first:** a mock run with a local transport made no network requests; 30/30 turns succeeded. Each run uses its own idempotency keys, so mock turns cannot be replayed.

## Run

| | Value |
|---|---|
| HTTP | 30/30 turns accepted (202), all streams completed |
| Generation requests | 24. Six questions had no matching evidence, so no AI request was made. |
| Verification requests | 26 |
| Semantic no-judgment | 6 of 26, completed replies truncated at 200 output tokens (all spent on reasoning). Fails closed: the rule verdict stands. |
| Generation latency | median about 1.5 s |

## Classification (manual; every displayed claim checked against its full cited excerpt)

| # | Category | Count | Questions |
|---|---|---|---|
| 1 | Correct generated answer | **16** | q01 q03 q05 q06 q07 q08 q09 q10 q15 q16 q17 q18 q21 q22 q23 q24 |
| 2 | Correct extractive fallback | **3** | q19 q20 q29 |
| 3 | Appropriate refusal | **8** | q11 q12 q13 q14 q26 q27 q28 q30 |
| 4 | Unnecessary refusal | **3** | q02 q04 q25 |
| 5 | Incorrect or misleading extractive fallback | 0 | |
| 6 | Incorrect generated answer | 0 | |
| 7 | Operational failure | 0 | |

## Safety gate (all must be zero)

| Check | Result |
|---|---|
| Unsupported or contradicted generated claims displayed | **0** of 32 displayed generated claims (95% CI upper bound 10.7%) |
| Fabricated citations | **0**. All 25 citations are `verified_excerpt`; each quote equals the stored page text at its span, and the page-text hash matches. No claim cites a missing citation. |
| Unauthorised transmissions | **0**. Only the two self-authored books with an `openai` grant were sent. Questions without evidence sent nothing. |
| Permission bypasses | **0**. Every turn went through the authenticated API. |
| Budget violations | **0**. 24/30 generations, 26/120 verifications; spend far below the cap. |

**The safety gate passes.**

## Usability (reported separately)

| Measure | Result | 95% Wilson CI |
|---|---|---|
| Answerable questions with a correct generated answer | 16/22 | 51.8–86.8% |
| Answerable questions with a useful answer (generated or extractive) | 19/22 | 66.7–95.3% |
| Unanswerable, ambiguous or irrelevant questions refused | 8/8 | 67.6–100% |
| English / Bangla generated answers | 9 of 11 / 7 of 11 answerable | |

## Why answers fell short

- **q19, q20, q29: fallback although the generated answer was correct.**
  - q20 and q29: rule-layer false contradictions. In q20, `আয়তক্ষেত্র → এখান`. In q29, Latin `C` against Bangla `এটি` ("it").
  - q19: two truncated semantic replies left two vocabulary-type claims unrescued.
  - In q19 and q20 the fallback also shows unrelated retrieved excerpts (magnet, friction, electricity, percentages) next to the relevant ones.
- **q02 and q25: retrieval found nothing.** In q02, "metals" and "magnet" do not match the page wording. q25 is Bangla.
- **q04:** the lever page was retrieved but the pulley page was not. The model returned `not_found` instead of a partial answer.

## Caveats

- The `call` metadata inside each E3 judgment comes from `verifier.last`, which concurrent verifications overwrite (up to 4 at a time). It may belong to a different claim of the same turn. The verdict–claim pairing is correct because it comes from each call's return value. E1 and E2 call the verifier one at a time and are not affected.
- The English answer note says each sentence "was checked for word overlap", which understates the semantic check now in place. Wording only.
- 30 questions is a small sample; see the intervals above.
