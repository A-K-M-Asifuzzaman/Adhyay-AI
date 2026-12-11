# Phase E-02 budget enforcement report

> **Terminology (RC3).** "Session" limit in this report means a **rolling 24-hour limit per learner**, measured in server time across all of that learner's client sessions (`ai_ledger.Ledger.reserve`). Since RC3 the same activation gate also covers claim checks and embeddings (`docs/phase-e-03/LIVE-ACTIVATION-PREFLIGHT.md`).

**Values:** the owner approved the ceilings and limits. They are supplied only through the private runtime environment. **No amount is written in this repository**, in code, tests, reports or commit messages. Tests use synthetic values expressed in multiples of one answer's worst case.

## Controls, as implemented

| # | Control | Implementation | Test(s) in `test_runtime_budget.py` unless noted |
|---|---|---|---|
| 1 | Total ceiling | Sum of all ledger rows (every month) plus the new reservation must stay ≤ `ADHYAY_OPENAI_TOTAL_CAP_USD` | `test_the_total_counts_every_month_and_refuses_when_exhausted`; refused-reservation cases |
| 2 | Monthly ceiling | Rows of the current UTC month (database time) | `test_the_monthly_ceiling_rolls_over` |
| 3 | Session ceiling | The learner's rows in the last 24 h of database time (the server-defined spending session) | `test_new_client_sessions_do_not_reset_the_session_ceiling` |
| 4 | Answers per learner per day | Count of the learner's ledger rows in the last 24 h | `test_the_daily_learner_limit_uses_server_time` |
| 5 | Global concurrency | Unsettled rows younger than 120 s. A crashed answer stops holding a slot after that, but stays charged | `test_concurrency_counts_answers_in_flight_and_frees_stale_slots` |
| 6 | Atomic reservation | All checks and the insert happen in one transaction under one PostgreSQL advisory lock | `test_concurrent_reservations_never_pass_the_total` (12 threads, cap of 3 answers: exactly 3 succeed) |
| 7 | Answer-level worst case | One generation (input bound, 800 output tokens) plus 4 verifications (input bound, 200 output tokens each), rounded up | `test_one_reservation_covers_generation_and_every_verification` |
| 8 | Per-call bounds | Inside a reservation: model must be the evaluated one, output ≤ its limit, input estimate ≤ the input bound, and the call's worst case must fit what is left | `test_an_allowance_refuses_requests_outside_the_approved_bounds` |
| 9 | Reconciliation | Measured usage replaces the call's worst case. A call without measured usage (error, cancellation) keeps its worst case. The row settles to the total | `test_unmeasured_calls_keep_their_worst_case_and_measured_calls_settle`; `test_a_live_answer_is_reserved_settled_and_no_amount_reaches_the_learner` |
| 10 | Persistence | Rows live in PostgreSQL; a restart loses nothing, and an unsettled row keeps its whole reservation | Stale-slot test; settle-failure path |
| 11 | Interrupted and cancelled requests | `finally` settles synchronously, including on `CancelledError`. If settling fails, the row stays at its full reservation | `test_a_cancelled_answer_keeps_its_in_flight_charge` |
| 12 | Idempotency | A repeated request with the same key replays the stored turn: no new reservation, no new call. One learner is serialised by the existing owner lock | `test_a_duplicate_request_replays_without_a_new_reservation_or_call` |
| 13 | Accounting unavailable | Any ledger error: nothing is sent, and the textbook is shown with `ai_unavailable` | `test_live_failures_fall_back_to_the_textbook[ledger_down]`, `[no_ledger]` |
| 14 | No paid call outside a reservation | `LedgerBudget.charge` refuses when there is no current reservation | `test_a_paid_call_outside_a_reservation_is_refused` |
| 15 | No automatic retries | The live path never retries; a timeout falls back | `[timeout]` case |
| 16 | Missing or invalid configuration | The settings validator refuses live mode without activation, a review reference, any limit, positive values, the ordering session ≤ monthly ≤ total, a session limit covering one answer, the hash embedder, or a key | `test_missing_or_invalid_live_configuration_disables_paid_execution` (14 cases); `test_live_preflight.py` |
| 17 | Default disabled | The default settings have no ledger and no external provider | `test_live_generation_is_off_by_default` |

The provider dashboard budget is treated only as an extra alert; it is not relied on as a limit.

## Known limits

- **Global lock.** One advisory lock serialises reservations (marked `ponytail:` in the code). That is right for a classroom demo; per-learner locks would be needed only at real scale.
- **Stale window.** A crashed answer holds a concurrency slot for up to 120 s; its charge is never released.
- **Rolling window.** The learner's daily and session windows are rolling 24 h of server time, not calendar days. A learner may notice the limit lift at a different hour from local midnight.
- **What is not covered.** Embedding runs (offline tools) still use the older monthly `provider_spend` ledger; live mode refuses the OpenAI embedder, so no runtime embedding spend can occur.
