# Phase E-01 runtime budget policy (proposal, for owner approval)

**Status:** proposed. It is not yet in force, and no paid call is authorised by it.

Following the project rule, **no monetary amounts are written in the repository**. The owner sets each ceiling at run time through the environment. The proposed values were given to the owner directly.

A provider dashboard budget is a notification, **not a hard limit**. The hard limits below are enforced in our backend before any request leaves it.

## 1. Controls

| # | Control | Mechanism | Today | Proposal |
|---|---|---|---|---|
| 1 | **Monthly ceiling** | `provider_spend` row per month in PostgreSQL; atomic `UPDATE … WHERE usd + reservation <= cap` | **Built** (`openai_tutor.Budget`) | Keep; set `ADHYAY_OPENAI_MONTHLY_CAP_USD` |
| 2 | **Total ceiling** (whole demo period) | A second ledger row with a pinned period (`Budget(period=…)`, already supported); every call must reserve in both rows | Mechanism built; not wired | Wire a second `Budget` with a fixed period; new setting `ADHYAY_OPENAI_TOTAL_CAP_USD` |
| 3 | **Per-session ceiling** | Sum of the session's reservations and settled costs; refuse a turn whose worst case would pass it | Not built | Add, from the turn rows' recorded usage plus an in-flight reservation |
| 4 | **Requests per learner** | Count of live (provider `openai`) turns per learner per day | Partial: 30 turns per minute and 100 sessions per day | Add a daily live-turn limit per learner |
| 5 | **Concurrent requests** | Process-wide semaphore around live turns; verifier calls are already limited to 4 per answer | Partial | Add a global limit on live turns; beyond it, the extractive answer |
| 6 | **Context length** | `retrieval_k` ≤ 10 (validated); the grant's excerpt limits; the request size is measured before the call | Built | Pin `RETRIEVAL_K=4` (as evaluated) and refuse a request whose estimate passes a fixed token bound |
| 7 | **Output and reasoning tokens** | `max_output_tokens` includes reasoning: generation 800, verification 200 per claim (at most 4 claims); reasoning effort `low` | Built | Keep, as evaluated. Changing them requires re-validation. |
| 8 | **Bounded retries** | The live path never retries a paid call; a timeout gives 504 and the learner may retry safely through the idempotency key | Built | Keep: 0 automatic retries |
| 9 | **Pre-call reservation** | Worst case (request bytes + 4,096 tokens of input, plus the output limit) reserved before sending; settled to measured usage; a failed call keeps its reservation | Built | Keep |
| 10 | **Atomic tracking** | Single-row conditional `UPDATE` in its own transaction; concurrent workers cannot overshoot | Built (`test_concurrent_workers_cannot_reserve_more_than_total_cap`) | Keep |
| 11 | **Persistent across restarts** | The ledger is in PostgreSQL, not in memory | Built | Keep. (The R5 evaluation runners used in-memory budgets; that is acceptable for one-off experiments, not at runtime.) |
| 12 | **Ledger unavailable gives fail-closed** | A database error in `_reserve` raises before any request; the turn returns 503 | Built (fails closed; no call is made) | Return the extractive answer instead of 503 where the retrieval database is still available |
| 13 | **Safe fallback after exhaustion** | Generation `BudgetExceeded` | **Gap:** returns 429 | Return `extractive_answer(trusted)` with a limitation note ("AI explanations are paused; showing the textbook's own words"). The verifier's budget refusal already fails closed (no judgment, so the rule verdict stands, and an unverifiable answer falls back). |

## 2. How the ceilings relate

- **Per turn, worst case:** one generation reservation plus up to 4 verification reservations, all reserved before sending. Every ceiling is checked against the worst case, never against the expected cost.
- **Measured cost per turn in E3** was far below the worst case. The ceilings should therefore be set from the worst case for safety, and the expected number of turns judged from the measured figure. The owner has both figures.
- **Order of checks for each live turn:**
  1. learner's daily limit;
  2. concurrency slot;
  3. per-session ceiling;
  4. total ceiling;
  5. monthly ceiling;
  6. then the call.

  The first refusal gives the extractive answer, never an error.

## 3. Implementation outline (after approval)

- `settings.py`: add `openai_total_cap_usd`, `openai_session_cap_usd`, `live_turns_per_learner_per_day` and `live_turn_concurrency`. All are required when `tutor=openai`, and validated the same way as the monthly cap.
- `tutor.py`: run the checks before `provider.generate`. On `BudgetExceeded` or any limit, answer with `extractive_answer`. Update `test_exhausted_budget_is_a_retryable_quota_error` to expect the fallback.
- **Tests:**
  - each limit refuses before any request;
  - fallback content is excerpts only;
  - concurrent turns cannot exceed any ceiling;
  - a database outage sends nothing.
- **No change** to the verifier, prompt, model or acceptance rules.

## 4. Secret handling

- The key is read from the environment only. It is never logged, stored, displayed or committed. The verifier and runner records exclude headers by construction.
- **Known limitation:** the key used in QA-01-R5 was shared in plain text in a chat session. The owner has chosen not to rotate it at this stage. Treat it as exposed to that chat's history: keep a low provider-side limit as an extra signal, and rotate before any wider use.
