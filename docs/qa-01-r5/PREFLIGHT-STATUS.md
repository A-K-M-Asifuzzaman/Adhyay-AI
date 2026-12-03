# QA-01-R5 preflight status (4 Dec 2026)

**Result: STOPPED before any paid request.**

The OpenAI API key is not available in this session's environment (`OPENAI_API_KEY` unset). The brief requires the key to come from the environment, and it must not be searched for elsewhere; a search of local files was refused, correctly. **No request of any kind was sent to OpenAI, so nothing was spent.**

## Preflight checks

| Check | Result |
|---|---|
| Repository: branch `feature/qa-01-r4-semantic-verification` at `948d085`, clean, all six R4 commits present, private | **Pass** |
| R5 branch `feature/qa-01-r5-live-evaluation` from `948d085`; the R4 branch is preserved | **Done** |
| API key in the environment | **FAIL**: not set |
| Model availability (`GET /v1/models`) | Not possible without the key |
| Current pricing | Verified against the official pages on 3 Dec 2026 (`docs/qa-01-r4/PAID-EVALUATION-PREFLIGHT.md`). To be re-checked at run time. |
| Budget ledger and request-count enforcement | **Pass (offline):** `test_paid_eval_runner.py`. Retries count against the limit; reaching the limit before every claim is judged marks the run incomplete; a budget refusal is not retried; worst-case reservation never exceeds the cap. |
| Output-token limit | **Pass:** `max_output_tokens=200` per verification call (includes reasoning tokens); reserved before each call |
| Retry and cache behaviour | **Pass (offline):** at most one retry; reruns skip only claims with a successful judgment |
| Evaluation isolation | **Pass:** E1 and E2 call the verifier directly with an in-memory budget, with no database. E3 is planned on the disposable rehearsal database `adhyay_qa01r1_demo`, never on `adhyay_instructor_ui06r3` (read-only check only). |
| Third-party AI grants naming `openai` for the three self-authored books | **Pass:** `demo-water`, `demo-selfauthored-en` and `demo-selfauthored-bn` are active with no expiry. No grant was created or changed. |
| No NCTB material in any request | **Pass:** all inputs are self-authored fixtures (R1 dev and held-out, R2, R3 consumed, R4 dev, R4 final, E3 questions; 555 lines in total, 0 NCTB references). The rehearsal database holds only the three self-authored books. |
| Content provenance | Each set has its committed generator or origin commit: R1 dev `3a1abcc`, R1 held-out `a77e8f4`; R2 `61515ea`; R3 `7d6fa5b`; R4 dev `fec5b33`; R4 final `66147d0`; E3 questions `948d085` |

## Risk to resolve before running: zero retry headroom

| Experiment | Calls needed | Approved request limit | Headroom for retries |
|---|---|---|---|
| E1 | 374 | 374 | **0** |
| E1b | 374 | 374 | **0** |
| E2 | 174 | 174 | **0** |
| E3 | 30 generations + up to 120 verifications | 30 + 120 | up to the unused verification slots |

Retries count against the limits. So a single transient failure (429, 5xx, timeout or a malformed reply) during **E2** makes the frozen benchmark incomplete, which the brief treats as a stop.

**Options, for the owner:**
1. Keep the limits. E1 and E1b may end slightly incomplete (reported as coverage). E2 must succeed on every first attempt.
2. Approve a small retry allowance, for example E2 at 190 requests within the **same** cost cap. That limit is far above the cost-driven need.

## Prepared for the run (offline, no spend)

- `OpenAIClaimVerifier` records per call:
  - the served model snapshot;
  - status and HTTP status;
  - input, output and reasoning tokens;
  - latency;
  - the raw reply and any error type.

  It never records the key or headers.
- `scripts/eval/paid_semantic_eval.py`:
  - the testable `evaluate()`;
  - the `--analyse` mode: three-class confusion matrix, per-class precision, recall and F1, macro and weighted F1, acceptance with Wilson intervals per language, quote validity, latency, tokens and no-judgment counts, for rules-only, semantic-only and hybrid;
  - the E2 gate check.

## To proceed

1. Start the session with the key exported in its environment, for example `export OPENAI_API_KEY=…` in the terminal **before** launching the assistant. A variable set later in another terminal does not reach this session.
2. Decide the retry-headroom question above.

The run then begins with the account and pricing check, followed by E1.
