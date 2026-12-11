# QA-01-R5 freeze record (before E2)

Committed before the frozen benchmark (E2) is run. After this commit, nothing below may change until E2 is complete.

## Selected configuration

| Item | Value |
|---|---|
| Verifier model | `gpt-5.4-mini` (served snapshot in E1: `gpt-5.4-mini-2026-03-17`) |
| Prompt version | `r4-claim-verifier-1` |
| Reasoning effort | `low` |
| `max_output_tokens` | 200 (includes reasoning tokens) |
| Response format | strict JSON schema `claim_verdict`; `store=false` |
| Decision rule (`decide`) | A rule contradiction is final. The semantic layer can veto a rule acceptance. A semantic SUPPORTED with a verbatim quote can rescue a rule insufficiency only if the rule reason starts with `words not in the evidence` or `too little overlap` (`RESCUABLE`). Structural overreach (cause, condition, universal) is never rescued. |
| Retry policy | One retry for transient transport errors or HTTP 408/409/429/5xx only. Backoff is 5 s, or 20 s after a 429. HTTP 400/401/403/404/422 stop the run. A completed reply, even if malformed or truncated, is never regenerated. |
| E2 limits | 190 requests; cap as approved by the owner |

## Why gpt-5.4-mini (E1 vs E1b, development data only)

| | gpt-5.4-mini (E1) | gpt-5-mini (E1b) |
|---|---|---|
| Hybrid: supported accepted | 116/129 | 116/129 |
| Hybrid: contradicted accepted | 0/189 | 0/189 |
| Hybrid: insufficient accepted | 0/62 | 0/62 |
| Hybrid macro F1 / weighted F1 | 0.907 / 0.922 | 0.876 / 0.901 |
| Insufficient recall (not mislabelled as contradicted) | 0.742 | 0.629 |
| Claims with no judgment (truncated replies) | 7 | 15 |
| Latency median / p95 | 1,007 / 1,471 ms | 2,079 / 3,649 ms |
| Output tokens (of which reasoning) | 19,886 (9,093) | 41,386 (18,880) |

The two models accept and reject the same claims. gpt-5.4-mini separates the two rejection classes better, takes half the latency and truncates half as often. Details: `MODEL-COMPARISON.md`, `evidence/e1*-analysis.json`.

## Hashes (SHA-256)

| File or object | SHA-256 |
|---|---|
| `docs/qa-01-r4/evidence/r4_final_eval.jsonl` (final set) | `8f3499d604ed73c83bd38ecd877725881483fccc932ad975b8ddb2db3d95d8a4` |
| `services/api/claim_check.py` | `6f9ea4916c3a4cacf11b250e8a0867f056c99f444c2e5e98907c7102fe89714c` |
| `services/api/quantities.py` | `cb1c52f94537650b2d343b661fd7b23224cf451ce6f6ab47aad9a9da900a55bf` |
| `services/api/numeric.py` | `ec98f064d9138a5a2a8bdc9d57501dd0bfa888f7c44b548004c2a8863ed09203` |
| `services/api/semantic_verifier.py` | `e12fe1c9cf704457e7a5265e565b4def6182b247774898d0036369d769370cac` |
| `services/api/grounding.py` | `626b4417cdc02915ff48174e2276cefb12b2a609cce8d7101f6c880e283caeb6` |
| `scripts/eval/paid_semantic_eval.py` (runner and gates) | `bea0397e11c247f0a338774f1f612c445e0e523f5cfec7166235127403345048` |
| `uv.lock` (dependencies) | `eafc9591e163b7c73578c03cab14391e7a881dbeeebcc76d241ac81619b8eece` |
| `INSTRUCTIONS` (prompt text) | `a8662f4f7b18b21f3c46fc09746c35ac806b393249fd8cc39a4c99321dfaa7cc` |
| `SCHEMA` (canonical JSON, sorted keys) | `1a9adc004d2bac0ac7aa4f2a6332b7262d509da4a5f3bee9e54ea6c6f98465b5` |

Runtime: Python 3.12.6, httpx 0.28.1, FastAPI 0.141.1, Pydantic 2.13.5.

## Acceptance gates (unchanged from the brief)

Hybrid configuration, all 175 cases, nothing excluded:

- contradicted accepted ≤ 4/83;
- insufficient accepted ≤ 2/25;
- supported accepted ≥ 41/67 (mandatory);
- supported accepted ≥ 54/67 (usability target, reported separately).

A failed or truncated reply counts as "no judgment". The case stays in every denominator, and the rule-based verdict stands for it.

## Protocol disclosures

- **Final set untouched.** The final set was committed in `66147d0` (R4), before any R4 or R5 design work. It has not changed since; its hash is above. No script or service reads it, and no calibration in E1 or E1b used it. The only contact before E2 was a count of how many cases need a call: 174 of 175. One case is an exact whole cited sentence (Layer C), which is decided without a call and stays in every metric. That count read only the rule layer's Layer C reason, not labels against verdicts.
- **Calibration change.** The vocabulary-only rescue rule (commit `f452a36`) was chosen on E1 development results alone. It lowered dev insufficient acceptance from 2/62 to 0/62 and supported acceptance from 117/129 to 116/129.
- **Known weaknesses carried into E2.** `u071`: the stemmer reports a false contradiction, which is final. Truncation at 200 output tokens left 7 of 373 dev claims with no judgment.
