# Phase E-02 runtime integration report

**Scope:** the live AI Teacher's runtime path, with its spending ledger, extractive fallback, activation gate and operator preflight. Live generation was **not** activated, and no paid call was made.

**Branch:** `feature/phase-e-02-runtime-integration`, from `a59ec9a`.

**Key commits:** `c828381` (ledger and fallback), `2343e26` (preflight).

## What changed

| Area | Change | Files |
|---|---|---|
| Spend ledger | New table `ai_spend` (migration `0013`): one row per live answer attempt, reserved for the whole answer's worst case before any call, then settled to measured cost | `services/api/ai_ledger.py`, `migrations/versions/0013_ai_spend.py` |
| Live turn path | External providers go through `live_answer()`. Reserve, then generate and verify inside the reservation, then settle in `finally` | `services/api/tutor.py` |
| Fallback | Any limit, accounting, provider, timeout, malformed or truncated reply, or budget failure returns the authorised excerpts with `notice` (`ai_unavailable` or `usage_limit`), or an abstention when there are none | `tutor.py`, `grounding.extractive_answer` |
| Contract | `Answer.notice` (optional) added; `Usage.cost_usd` may be null. Answers sent to learners carry no amounts: the server keeps them in the ledger and the turn row | `schemas.py`, `contracts/openapi.yaml` |
| Configuration | Live mode needs `ADHYAY_TUTOR=openai`, `ADHYAY_LIVE_ACTIVATION=approved`, `ADHYAY_INDEPENDENT_REVIEW_REF`, and every limit (total, monthly, session, answers per learner per day, concurrent answers, maximum input tokens). The limits must also satisfy session ≤ monthly ≤ total and session ≥ one answer's worst case. Anything missing or invalid refuses to start in live mode | `settings.py` |
| Wiring | In live mode the tutor and the semantic verifier hold a `LedgerBudget`. Every paid call must happen inside the current answer's reservation; outside one, nothing is sent | `app.py`, `ai_ledger.LedgerBudget` |
| Operator preflight | `python -m services.api.live_preflight` checks the configuration, the evaluated models and retrieval, the schema head, ledger reachability, and that only self-authored books may be sent to OpenAI. It never prints the key or any amount, and makes no network call to a provider | `services/api/live_preflight.py` |
| Answer note | "Checked for word overlap" became "checked against its excerpts before being shown; not reviewed by a teacher, and the check can still miss mistakes" (display text only) | `openai_tutor.py` |

## Operating modes

| Mode | How | Default |
|---|---|---|
| Extractive only | `ADHYAY_TUTOR=demo`, or unset. The deterministic teacher quotes the book; no key is needed or accepted | **Yes** |
| Controlled live | `ADHYAY_TUTOR=openai` plus every requirement above; the preflight must pass | No |
| Back to extractive | Restart the API without `ADHYAY_TUTOR=openai`. Nothing else changes. Answers already stored keep replaying from the database | — |

`scripts/demo/demo-service.sh` still removes any OpenAI key from the environment and runs `ADHYAY_TUTOR=demo`, so the permanent instructor demo cannot enter live mode by accident.

## Decision behaviour is unchanged

These were compared between E-01 (`a59ec9a`) and E-02. Evidence is in `docs/phase-e-02/evidence/`:

| Check | Result |
|---|---|
| Source hashes of `decide`, `checked`, `request`, `judge_claims`, verifier prompt and schema, `PROMPT_VERSION`, `RESCUABLE`, the verifier output limit, `claim_check`, `quantities` and `numeric` | Identical |
| Source hashes of `verify_answer`, `verify_citation`, `supported_by`, `claim_content`, `make_citation`, `uncertain*`, the generation prompt and schema, `OpenAITutor.ask` and `generate`, the generation output limit (800), and the whole retrieval module | Identical |
| `grounding.py` file hash | Changed. Only `extractive_answer` (the `notice` parameter) and the new `NOTICES` changed |
| Offline R5 evidence verifier | 61/61 |
| Replay of 920 stored verifier replies | 920/920 |
| Mock E3 (local transport) compared with E-01 | All 30 HTTP statuses, final answers (apart from the withheld amount and note wording) and judgment pairs identical |
| The 12,000-token input bound against the evaluated questions | The largest conservative byte-based estimate across the 24 E3 generation requests is 9,711, and actual counted tokens peak at 929. The bound refuses none of the evaluated questions |

Retrieval, models, prompts, token limits and acceptance rules were not changed. No new frozen evaluation is required.

## Behaviour changes that are intended

- On the live path, a generation `BudgetExceeded` now returns the textbook with notice `ai_unavailable` instead of HTTP 429. Provider errors and timeouts return the textbook instead of 503 or 504. The demo (non-external) path is unchanged.
- Live mode now refuses an OpenAI embedder: the evaluated retrieval uses the hash embedder.
- Seven existing tests were updated on purpose. Four injected an OpenAI tutor without a ledger, two had OpenAI settings without the new activation fields, and the ER diagram gained the new table.
