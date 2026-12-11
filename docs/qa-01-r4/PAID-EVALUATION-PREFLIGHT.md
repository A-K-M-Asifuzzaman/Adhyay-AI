# Paid evaluation preflight (awaiting owner approval)

**Status:**
- **No paid request has been made.**
- This document asks for approval of a bounded OpenAI experiment.
- Monetary limits are agreed in the approval conversation and enforced at run time; following the project rule, no spending figures are recorded in tracked files.

## Candidate models

Checked against OpenAI's official pricing and model pages (`developers.openai.com/api/docs/pricing` and `/models/<id>`) on 3 Dec 2026.

| Model ID | Listed | Standard price matches `services/api/openai_tutor.PRICING` | Structured outputs; Responses API | Use |
|---|---|---|---|---|
| `gpt-5.4-mini` | yes | yes | yes; yes | **Primary** (verifier and generator) |
| `gpt-5-mini` | yes | yes | not checked on its model page | Cheaper comparison, development sets only |
| `gpt-5.4-nano` | yes, **marked deprecated** | yes | yes; yes | **Excluded** (deprecated) |
| `gpt-5.4` | yes | yes | not checked | Not proposed (cost) |

**Availability for this account** is verified as step 0 of the approved run: one free `GET /v1/models` with the owner's key. The served snapshot ID returned in each response's `model` field is recorded with the results.

## Experiments, token budgets and request caps

**Token counts:**
- **Input:** measured with `tiktoken` (`o200k_base`) on the exact requests built by `OpenAIClaimVerifier.request`.
- **Output:** bounded by `max_output_tokens`: 200 per verification call, 800 per generation call. This includes reasoning tokens; reasoning effort is "low".

| # | Experiment | Data (self-authored only) | Requests (cap) | Input tokens | Output tokens (worst case) |
|---|---|---|---|---|---|
| 0 | Account check | `GET /v1/models` | 1 (free) | — | — |
| E1 | Development calibration of the hybrid with `gpt-5.4-mini` | R1 dev 60, R1 held-out 48, R2 125, R3 consumed 101, R4 dev 40 (exact-sentence claims need no call) | **374** | ~136,600 | ≤ 74,800 |
| E1b | Same claims with `gpt-5-mini` (cheaper candidate) | same | **374** | ~136,600 | ≤ 74,800 |
| E2 | **Final frozen evaluation**, once (`FRESH-EVALUATION-PROTOCOL.md`) | `evidence/r4_final_eval.jsonl` | **174** | ~65,600 | ≤ 34,800 |
| E3 | End-to-end live RAG: generation plus verification on the self-authored English and Bangla demo books | 30 questions (`END-TO-END-RAG-VERIFICATION.md` §3) | **30** generations + **≤ 120** verifications | ~75,000 + ~48,000 | ≤ 24,000 + ≤ 24,000 |

**Retries:** at most one per claim (or generation), after 5 s, on a failed call. Never more than the request cap.

**Rate:** at most 4 concurrent requests.

## Enforcement

| Control | Mechanism |
|---|---|
| Approval gate | `scripts/eval/paid_semantic_eval.py` exits unless `ADHYAY_PAID_EVAL_APPROVED=yes` |
| Per-run spend cap | `--cap`. Every call reserves its worst case (`max_output_tokens`) before it is sent; the run stops when the next reservation would exceed the cap. |
| Request cap | `--max-requests` per run |
| No double payment | Results cached by model, prompt version and claim digest; reruns skip cached claims |
| Total cap across E1–E3 | The sum of the per-run caps agreed in the approval. For E3, which runs the API, the existing monthly `ADHYAY_OPENAI_MONTHLY_CAP_USD` ledger on a **disposable** database. |
| Key handling | Read from the environment only. Never written to a file, log, commit or document. |
| Content | Self-authored fixtures and the self-authored demo books only. **No NCTB text is sent.** E3 uses the `third_party_ai` grants naming `openai` that the demo seed already records for the three self-authored books (`demo-water`, `demo-selfauthored-en`, `demo-selfauthored-bn`; checked in the disposable rehearsal database). No grant is added or changed. |
| Reporting | Spend is reported in chat. Tracked files record tokens and requests only. |

## Procedure after approval

1. **Step 0:** check the account and model availability.
2. **E1, then E1b, on development data.** Choose the model and confirm the policy and prompt. Any prompt or policy change happens here, **before** the freeze.
3. **Freeze the protocol** (commit): code hashes, model ID, prompt version, configuration, criteria.
4. **Run E2 exactly once.** Report it as it is: no tuning afterwards.
5. **Run E3** on a disposable stack (never the instructor's).
6. Report the results, and the actual spend in chat.

**Stop conditions:**
- a cap is reached;
- the request count is reached;
- an unexpected error rate above 10% in the first 20 requests, which triggers a pause and a report.
