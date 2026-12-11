# Jev integration report (F-02)

**Status: shadow-only infrastructure complete and tested with mocks. No Jev request has been sent. Jev decisions cannot change a learner answer, a permission or the evaluated verifier.**

## Provider facts (verified 4 Dec 2026)

Read from TypeSafe's official documentation: `docs.typesafe.ai/models`, `/api/system-one`, `/api/errors`, `/introduction/quickstart`.

| Item | Value |
|---|---|
| Endpoint | `POST https://api.typesafe.ai/v1/systemone`, header `Authorization: Bearer <key>` |
| Model | `jev-1.14.0` (current; alias `jev-latest`). `jev-1.13.0` remains available. There is no preview build |
| Request | `model`, `state` (string, object or array), `questions` (named; types `choice`, `score`, `noul`, `box`). Choice criteria: 1 to 255 options |
| Response | per question `choice`, `confidence`, `probabilities`; `usage.input_tokens` (billable) and `output_tokens` |
| Billing | Input tokens only; output tokens are free (rate given to the owner, not recorded here) |
| Context | 64k tokens per request (32k per question) by default. A request larger than that is refused with `400 max_tokens_exceeded` |
| Errors | `429` rate limit and `529` overload: retry after a short delay. Other codes are not retried |
| Data | "Jev is not trained on customer requests or responses". The retention period is not stated on the pages read |
| Languages | Bangla support is **not documented**. Treat it as unverified until measured |

## What exists

| Piece | Where | Behaviour |
|---|---|---|
| Adapter | `services/api/decision_shadow.py` (`JevShadowProvider`) | Validates the model snapshot, the answer keys, that each option's probability lies between 0 and 1, that probabilities sum to 1 (within 0.02) and the metering fields. Times out at 5 s per attempt. Makes one bounded retry on 429/529, honouring a `retry-after` of at most 2 s. Rejects responses over 128 KB. Any failure returns "unavailable" |
| Spending | Persistent ledger (`ai_ledger.Ledger` with `price=jev_price`) | Reserves each case's worst case (the 64k-token context bound) before sending. Allows **at most one reservation per case** (`once=True`). Settles at the measured input tokens. Failed or unmeasured calls keep the full reservation |
| Activation | `scripts/eval/f02_jev_shadow.py --run` | Requires all of: `ADHYAY_JEV_SHADOW_APPROVED=yes`, `--cap`, `--max-requests`, an owner-approved manifest whose fingerprints must match every case, and a mode-600 key file outside the repository. It is a dry run by default |
| Credentials | `~/Library/Application Support/Adhyay/private-live/jev.env` (owner-only, never committed) | Read only by the approved runner; never logged |
| Source rights | `rights.may_send_to_ai(revision, processor="typesafe")` | A case that carries a textbook excerpt is built only if a current `third_party_ai` grant names `typesafe`. Today the self-authored books name only `openai`, so **excerpt cases are withheld** |
| Learner routes | None | No learner route imports the adapter. Jev is optional and the app runs without it |
| Tests | `services/api/tests/test_jev_shadow.py` (10, mocked) | No call for unapproved cases; parsing and settlement; invalid replies keep their reservation; one retry; reserve-once; excerpts withheld without a grant; the runner refuses without approval |

## Tasks and what can be measured

| Task | Inputs sent | Labels available | Comparison |
|---|---|---|---|
| Question type (term, number, multi-part, other) | Question only | Benchmark categories, where unambiguous | No rule baseline exists; Jev accuracy only |
| Answerability of the top passage | Question and passage | Expected pages | A: legacy rule gate. B: local cross-encoder gate. C: Jev |
| Relevance of the top passage | Question and passage | Expected pages | Same as above |
| Subject and chapter routing | Question only | Weak: the benchmark is class 6 science and maths only | Deferred: needs a multi-subject set |
| Difficulty, adaptive assessment, recommendations | — | **No labelled data** | Not evaluable yet; needs teacher-labelled items |
| Claim-level semantic classification | Claims and excerpts | R5 E2 (consumed) | Not proposed: `gpt-5.4-mini` stays the evaluated verifier |

## Dry-run manifest

`docs/v2/f02/runs/jev-dryrun-devcal.json` (nothing sent). A = legacy Qwen gate (`devcal-qwen-legacy2.json`), B = selected cross-encoder gate (`devcal-s2-rerank-f0.3-b0.05.json`), on 120 development and calibration questions.

| | Cases | Sendable now | Blocked by rights | Estimated input tokens |
|---|---:|---:|---:|---:|
| Today's grants | 318 | 78 (question-only intent) | 240 | 7,523 |
| With a `typesafe` grant on the self-authored books | 318 | 318 | 0 | about 56,000 |

| Task (top passage) | System | Accuracy | Precision | Recall | F1 | False acceptance | False rejection |
|---|---|---:|---:|---:|---:|---:|---:|
| Answerability | A (rule) | 80.0% | 84.2% | 84.2% | 0.842 | 27.3% | 15.8% |
| Answerability | B (local cross-encoder) | 87.5% | 86.8% | 94.7% | 0.906 | 25.0% | 5.3% |
| Relevance | A | 81.7% | 86.5% | 84.2% | 0.853 | 22.7% | 15.8% |
| Relevance | B | 89.2% | 88.9% | 94.7% | 0.917 | 20.5% | 5.3% |
| Either | C (Jev) | Not run: awaiting approval and the grant | | | | | |

Most of B's false acceptances are false-premise questions. That is the one place Jev could add value, and it is what a shadow run should test. Latency, tokens and cost for C will come from the metered run.

## Next steps (owner decisions)

1. To evaluate answerability or relevance with excerpts, add `typesafe` to the self-authored books' `third_party_ai` grants. This is your decision as their rights holder. Without it, only question-only cases can run.
2. Approve a bounded run (`PAID-EXPERIMENT-PREFLIGHT.md`), then run `f02_jev_shadow.py --run` with the approved manifest.
3. Adopt Jev for a task only if it beats B on the same cases in Bangla, English and Banglish. Even then it stays advisory until a fresh holdout confirms the result.
