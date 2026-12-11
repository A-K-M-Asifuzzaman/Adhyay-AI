# Phase E-01 evaluation evidence verification

**Who did this:** Claude, the same agent that built and ran QA-01-R1 to R5. **This is a self-check, not an independent review.** It is prepared so that an independent reviewer can re-run every step offline.

**How:** `scripts/eval/verify_r5_evidence.py`. Offline, with no network call and no paid request. It re-derives every count with its own tally code instead of the reporting code (`paid_semantic_eval.analyse`). It shares only the frozen decision functions under evaluation (`assess`, `decide`, `checked`, `claim_content`).

**Result:** 61/61 checks pass (`evidence/r5-evidence-verification.json`). With the owner-approved per-run caps passed through `--caps`, the 4 spend-within-cap checks also pass (65/65). The caps are supplied at run time and never written into the repository.

```sh
PYTHONPATH=. python scripts/eval/verify_r5_evidence.py --out report.json [--caps e1=…,e1b=…,e2=…,e3=…]
PYTHONPATH=. python -m pytest services/api/tests/test_trace_integrity.py   # replays all 920 stored replies
```

## What was verified

| Area | Verified | Result |
|---|---|---|
| **Frozen dataset** | SHA-256 of `r4_final_eval.jsonl` now and at the freeze; committed only once (`66147d0`); no script or service reads it; no claim shared with the development sets | Pass: `8f3499d6…d8a4`; overlap 0 |
| **Freeze** | All 8 hashed files at `4a2e3b1` match `FREEZE-RECORD.md`; no code, data or lockfile change between the freeze and the E2 record `9e785e1` | Pass |
| **Model and prompt** | Every record key is `model \| r4-claim-verifier-1 \| digest(claim, evidence)`. Every E2 reply came from `gpt-5.4-mini-2026-03-17`. The prompt and schema hashes match the freeze. | Pass (174/174 E2 replies) |
| **All 175 E2 outcomes** | Each case re-decided with `decide(assess(...), stored judgment)` | Pass: 0/83, 0/25, 58/67, the same as reported |
| **Stored verdict and raw reply** | Each stored verdict equals `checked(raw reply, evidence)`; all 920 stored replies replay through the current code to the same verdict | Pass |
| **Missing and truncated replies** | Every no-judgment is a completed reply with status `incomplete`, not retried and not dropped (E2: 1, E1: 7, E1b: 15). Each stays in its denominator, and the rule verdict stands. | Pass |
| **Worst case for the truncated E2 case** | If `f164` had come back SUPPORTED, it would still be rejected (structural overreach) | No gate depends on it |
| **Confusion matrices** | Recomputed from scratch for E1, E1b and E2, and compared cell by cell | Pass |
| **Precision, recall and F1** | Recomputed per class to 1e-9 | Pass |
| **Denominators** | E2: 83 + 25 + 67 = 175; E1 and E1b: 189 + 62 + 129 = 380 (duplicates kept, as reported) | Pass |
| **Evidence quotes** | Every SUPPORTED verdict's quote appears verbatim in the cited evidence (E2: 66, E1: 121, E1b: 112) | Pass |
| **E3 citations** | All 25 are exact spans of the stored page text, the page hash matches, and the status is `verified_excerpt`; no claim cites a missing citation | Pass |
| **E3 displayed claims** | All 32 displayed generated claims re-pass the frozen hybrid rule when recomputed from the trace | Pass |
| **E3 classification** | Covers all 30 questions once; its classes agree with the answer kinds returned (16 generated, 3 extractive, 11 refusals) | Pass |
| **Rights and NCTB** | Only the two self-authored books with an active `openai` third-party-AI grant were cited; the rehearsal database's only source kind is `synthetic_fixture` | Pass |
| **Request limits** | E3: 24 generations (30 allowed) and 26 verifications (120 allowed); E1, E1b and E2 had no retries | Pass |
| **Secrets** | No key, `Bearer` or `Authorization` in any record | Pass |

## Code review of the safety properties (with the tests that pin them)

| Property | Where enforced | Tests |
|---|---|---|
| Rights: an external AI processor needs a current third-party-AI grant naming it, checked before processing and again after the answer | `tutor.py`: `authorised()`, `may_send_to_ai(processor=…)` for the provider, embedder and verifier | `test_an_external_ai_provider_is_refused_without_a_third_party_ai_grant`, `test_an_external_embedder_counts_as_sending_text_to_a_third_party`, `test_the_tutor_also_needs_local_processing`, `test_revision_availability_is_authoritative_per_revision` |
| No NCTB processing without the rights database | corpus tools, index | `test_nctb_tools_refuse_new_processing_without_the_rights_database`, `test_nctb_chunks_are_never_indexed_without_the_rights_database` |
| Spending: worst case reserved atomically in PostgreSQL before every call; refused past the cap; failed calls keep their reservation | `openai_tutor.Budget` | `test_budget_reserves_worst_case_settles_actual_and_refuses_past_cap`, `test_concurrent_workers_cannot_reserve_more_than_total_cap`, `test_reservations_round_up_and_failed_or_unmeasured_work_remains_charged`, `test_budget_refusal_happens_before_any_request`, `test_paid_calls_need_key_cap_and_known_price` |
| Prompt injection: excerpts and claims are sent as data with an instruction to ignore embedded instructions; model output is schema-checked and validated, never trusted | `INSTRUCTIONS` in both modules, `checked()`, `verify_answer` | `test_instructions_inside_valid_pdf_remain_untrusted_source_data`, `test_model_replies_are_validated_not_trusted`, `test_untrusted_expansion_cannot_bypass_gate_with_high_dense_score` |
| Extractive fallback: an unverifiable generated sentence is never shown; the textbook's excerpts replace it | `tutor.py`, the `ValueError` branch | `test_unverifiable_generated_claims_are_replaced_by_the_textbook`, `test_a_claim_citing_the_wrong_excerpt_is_not_shown`, `test_an_unanswerable_question_abstains` |
| Fail-closed: no judgment never counts as support; a timeout gives 504; a dependency failure gives 503; a budget refusal gives 429 with nothing sent | `semantic_verifier.decide`, `tutor.py` | `test_the_hybrid_rule`, `test_provider_timeout_rolls_back_and_can_retry`, `test_exhausted_budget_is_a_retryable_quota_error`, `test_unreachable_database_fails_closed`, `test_a_budget_refusal_sends_nothing` |

## Findings

1. **Trace attribution, two defects.** Fixed; see `TRACE-INTEGRITY-REPORT.md`. The original artefacts are left unmodified.
2. **Money figures in R5 evidence.** `docs/qa-01-r5/evidence/e3-records.json` contains the API's per-answer cost fields in 30 places. They conflict with the project rule that no spend figures are committed. The file was left unmodified, as this phase requires, and its SHA-256 is recorded in the trace report. **Owner decision needed before any push:** keep it as is, or redact the cost fields in a new, documented commit.
3. **The R5 E3 runner had a default cap value in code.** It is now a required argument.
4. **E3 ran with the runner's in-memory budget**, not the persistent PostgreSQL ledger, so the rehearsal database's `provider_spend` is empty. The persistent ledger is covered by its own tests (above), not by the E3 run.

## For the independent reviewer

Re-run the two commands above. Then sample E2 cases against the raw replies in `docs/qa-01-r5/evidence/e2-records.json` and the 32 displayed E3 claims against `final.citations[].quote`. Nothing here needs a paid call.
