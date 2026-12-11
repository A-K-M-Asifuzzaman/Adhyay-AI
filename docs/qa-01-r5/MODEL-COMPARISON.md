# QA-01-R5 model comparison (E1 vs E1b)

Both runs used the same 380 development cases, the same prompt (`r4-claim-verifier-1`), reasoning effort `low`, `max_output_tokens` 200 and the calibrated R5 decision rule.

**Evidence:** `evidence/e1-*.json` and `evidence/e1b-*.json`.

| | `gpt-5.4-mini` (E1) | `gpt-5-mini` (E1b) |
|---|---|---|
| Served snapshot | `gpt-5.4-mini-2026-03-17` | `gpt-5-mini-2025-08-07` |
| Requests (limit 390 / 374) | 374 | 374 |
| No judgment (truncated replies) | 7 | 15 (all `incomplete` at HTTP 200; none retried) |
| Hybrid: contradicted accepted | 0/189 | 0/189 |
| Hybrid: insufficient accepted | 0/62 | 0/62 |
| Hybrid: supported accepted | 116/129 | 116/129 |
| Hybrid macro F1 / weighted F1 | **0.907 / 0.922** | 0.876 / 0.901 |
| Hybrid insufficient recall | **0.742** | 0.629 |
| Semantic only: supported / insufficient accepted | 119/129, 2/62 | 112/129, 0/62 |
| Evidence quotes valid | 121/121 | 112/112 |
| Latency median / p95 | **1,007 / 1,471 ms** | 2,079 / 3,649 ms |
| Input / output / reasoning tokens | 116,727 / 19,886 / 9,093 | 116,414 / 41,386 / 18,880 |
| Relative cost per claim | higher | about 37% lower |

Hybrid per language, the same for both models except one English supported claim:

| Language | `gpt-5.4-mini` | `gpt-5-mini` |
|---|---|---|
| English supported | 71/80 | 71/80 |
| Bangla supported | 34/38 | 34/38 |
| Banglish supported | 11/11 | 11/11 |

## Decision: `gpt-5.4-mini`

- The two models accept and reject exactly the same claims under the hybrid rule. Safety and usability on development data are identical.
- `gpt-5.4-mini` separates insufficient from contradicted better, answers in half the time (this matters for the tutor's live latency) and truncates half as often.
- `gpt-5-mini` costs less per claim, but the difference is small at this volume and does not outweigh the latency and truncation results.

The selection is recorded in `FREEZE-RECORD.md` (commit `4a2e3b1`), before E2.
