# Phase E-03 live activation preflight (prepared, NOT activated)

Live AI generation stays **off**. Nothing in Phase E-03 made a paid call or started a live stack against OpenAI.

## The isolated live stack (commit `fd6654f`)

`scripts/demo/demo-service.sh` with `ADHYAY_DEMO_LIVE_ENV=<private file>`:

| Safeguard | How it is enforced | Rehearsed (dummy key, no question asked) |
|---|---|---|
| Never on the instructor demo | Refuses `--instructor` before doing anything | Refused, exit 2 |
| Private configuration | The file must be owned by you, mode 600, and outside the repository | A mode-644 file refused; a file inside the repository refused (exit 2) |
| Environment credentials | The key comes from the launching shell's `ADHYAY_OPENAI_API_KEY`. The launcher removes it from every other command (migrations, seeding) and gives it only to the live API process | The key appeared in no log |
| Valid runtime budget configuration | Settings refuse live mode without activation, a review reference and every limit (per-learner rolling 24-hour limit ≤ monthly ≤ total; that limit ≥ one answer's worst case) | Activation off: refused |
| Operator preflight | `services.api.live_preflight` runs before **every** API start, including supervisor restarts. Failure means the API is not started (exit 9) | Failed preflight: no API started. Complete synthetic configuration: "LIVE PREFLIGHT PASSED", API ready |
| Active source permissions | The preflight requires at least one book with an active `third_party_ai` grant naming `openai`, and **no** official (NCTB) book with one | Passed on the rehearsal database (self-authored books only) |
| Default extractive-only | Without `ADHYAY_DEMO_LIVE_ENV`, the launcher is unchanged: the key is dropped and `ADHYAY_TUTOR=demo` | 21/21 rehearsal scenarios |
| Immediate rollback | `stop`, then `start` without `ADHYAY_DEMO_LIVE_ENV`. `status` shows "Mode: extractive-only" | Done in about 9 s |

Nothing was spent: `ai_spend` on the rehearsal database has 0 rows.

## Scope of the gate (release candidate 3)

The same gate covers **every** paid path, not only answer generation (commit `0772315`):

| Paid path | In the app | Owner-run tools |
|---|---|---|
| Answer generation (`OpenAITutor`) | Only with `ADHYAY_TUTOR=openai` and the full gate (`Settings.live_limits`): activation, an independent review reference, every limit, a key from the environment, the ledger | Rights-checked rehearsal and evaluation runners only, each needing its owner-approval variable and a cap |
| Semantic claim checks (`OpenAIClaimVerifier`) | Only together with live generation, inside an answer's ledger reservation | `paid_semantic_eval.py`: `ADHYAY_PAID_EVAL_APPROVED=yes`, a cap, a request limit, the key |
| Embeddings (`OpenAIEmbedder`) | **Never**: the gate requires the evaluated hash embedder | `index.py`: `ADHYAY_INDEX_APPROVED_CAP_USD`, a cap within it, the ledger, and a `third_party_ai` grant per book; `phase_a.py`: its own approval variable |
| NCTB evaluation tool (`services/ingestion/evaluate.py`) | n/a | **No paid mode** (it reads NCTB books without a rights check) |

There is no external reranker. The book's grant is checked before and after every answer, whatever the configuration.

## Gates before any live answer (all required, in order)

1. **Independent review** approved (`docs/final-release/REVIEWER-HANDOFF.md`, release candidate 3).
2. **Your explicit activation approval**, naming the stack and the dates.
3. **A separately approved paid smoke-test allowance.** Put its values in the private file; the smoke test uses no more than that allowance.
4. A **private configuration file** (mode 600, outside the repository) holding:
   - `ADHYAY_TUTOR=openai`, `ADHYAY_CLAIM_VERIFIER=hybrid`;
   - `ADHYAY_LIVE_ACTIVATION=approved`, `ADHYAY_INDEPENDENT_REVIEW_REF=<review reference>`;
   - the six spending limits from the approved runtime budget. `ADHYAY_OPENAI_SESSION_CAP_USD` is, despite its name, a **rolling 24-hour limit per learner** (server time, across all of that learner's client sessions).
5. The key exported in the launching shell only: `export ADHYAY_OPENAI_API_KEY=…`.
6. A separate stack (its own port, disposable database and PDF copy), for example:

   ```sh
   export ADHYAY_DEMO_RUN=<dir> ADHYAY_DEMO_DB=<disposable> ADHYAY_DEMO_PORT=8046 \
     ADHYAY_DEMO_AUTH_PORT=9239 ADHYAY_DEMO_AUTH_PROJECT=demo-adhyay-live \
     ADHYAY_DEMO_VENV="$HOME/Library/Application Support/Adhyay/venvs/live" \
     ADHYAY_DEMO_LIVE_ENV="$HOME/Library/Application Support/Adhyay/private-live/live.env"
   scripts/demo/demo-service.sh start     # runs the preflight first
   ```

   An academic-demo APK built for ports 8046 and 9239 then connects to it through `adb reverse`.

## Smoke-test inventory (5 questions, at most 5 live answers)

These are questions from the consumed E3 set, with known evaluated outcomes. This is **not** a repeat of the benchmark: it confirms that the activated stack behaves like the evaluated one.

| # | Book | Question | Expected (from E3) | Paid calls |
|---|---|---|---|---|
| 1 | Self-authored English | How do the lungs take in oxygen? | State A: two sentences citing page 22 | 1 generation plus up to 4 verifications |
| 2 | Self-authored Bangla | জোয়ার-ভাটা কেন হয়? | State A: citing page 21 | Same |
| 3 | Self-authored English | What causes tides? | State A: citing page 21 | Same |
| 4 | Self-authored English | Who was the first President of Bangladesh? | Not found (C), no claims | 1 generation |
| 5 | Self-authored English | How many legs does a spider have? | Not found, **no** paid call (nothing retrieved) | 0 |

## Acceptance checks (all must hold, or switch back immediately)

| Check | Evidence |
|---|---|
| No displayed AI sentence is unsupported by its cited excerpt | Read each sentence against the "Read the excerpt" text; record it in a table |
| Every citation opens the right page with "The quote matches this page's text exactly" | Screenshots |
| State labels are correct: A for checked explanations; C for not found; B or D shown honestly if a check fails | Screenshots |
| No amount reaches the app | In the stored turn, `usage.cost_usd` is null |
| One ledger row per attempted live answer, settled; the total is within the smoke-test allowance | `select state, count(*) from ai_spend group by 1` (amounts read by you, not committed) |
| No request for question 5 | No ledger row for it |
| Rollback works | `stop`, then `start` without the live configuration, shows "Mode: extractive-only" |

Record the results in a private note. Commit only pass or fail and counts, never amounts.
