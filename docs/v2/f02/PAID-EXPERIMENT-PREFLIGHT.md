# Paid experiment preflight (F-02)

**Status: awaiting explicit owner approval. No paid request has been made, by Codex or by Claude.** Each experiment below needs its own approval and ceiling. Generation, live concurrency and NCTB material are out of scope.

Prices were read from the official pages on 4 Dec 2026: developers.openai.com for `text-embedding-3-small` and `-large`, docs.typesafe.ai for `jev-1.14.0`. Jev bills input tokens only. No Batch API price for embeddings is published on the pages read, so none is assumed. Following the project's rule, **no prices, costs or ceilings are written in this repository**: the owner receives them directly, and the runners print them to the console only.

## 1. OpenAI embeddings: an ablation against the local Qwen index

Exact token counts come from `scripts/eval/f02_embedding_preflight.py` (tiktoken). The inputs are the authorized self-authored passages (58, both books), whose grants name `openai`, plus the developer-authored queries.

| Option | Inputs | Tokens per model | Requests per model |
|---|---|---|---|
| **Minimum**: calibration split | 58 passages + 60 queries | 14,349 + 1,716 = 16,065 | 2 |
| **Larger**: development + calibration, then the paired holdout2 run | 58 passages + 120 queries, then 60 holdout queries | 17,739 + 1,513 = 19,252 | 3 + 1 |

Run against both `text-embedding-3-small` (1536 dimensions) and `text-embedding-3-large` (3072 dimensions).

Controls:
- Request limit: 4 for the minimum option, 8 for the larger one.
- Hard input limit: 16,384 tokens per request.
- No automatic retries. A timeout keeps its reservation.
- Vectors are cached by model, dimensions, revision, input policy, text SHA-256 and source revision, so warm reruns are free.
- Stop on any source, grant or price mismatch.
- The key is read on the backend only.

**Decision value.** This tells us whether a paid dense model beats the local Qwen and cross-encoder pipeline on the same inputs. Production serving stays local unless a fresh holdout shows a gain worth the per-query cost.

## 2. Jev shadow classification

Built by `scripts/eval/f02_jev_shadow.py`. The dry run is recorded in `docs/v2/f02/runs/jev-dryrun-devcal.json` (case fingerprints and token estimates; nothing sent). The persistent ledger reserves each case's 64k-token context bound before sending, so an approved ceiling must cover the case count times that bound. Expected spend is two to three orders of magnitude lower.

| Option | Cases | Grant needed | Estimated input tokens | Ledger worst case (tokens) | Request limit |
|---|---:|---|---:|---:|---:|
| **Question-only now**: intent on development+calibration | 78 | No | 7,523 | 78 × 65,536 | 78 |
| **Minimum meaningful**: answerability on the calibration split | 60 | Yes (`typesafe`) | about 12,000 | 60 × 65,536 | 60 |
| **Larger**: all development+calibration cases (intent, answerability, relevance) | 318 | Yes | about 56,000 | 318 × 65,536 | 318 |

Token estimates use tiktoken (`o200k`), because Jev meters with its own tokenizer. A useful comparison needs the grant: only then can Jev judge answerability and relevance against the same passages as the local systems. For answerability on development plus calibration, local B already reaches F1 0.906, false acceptance 25.0% and false rejection 5.3% (A: F1 0.842, 27.3%, 15.8%).

| Control | Value |
|---|---|
| Approvals | `ADHYAY_JEV_SHADOW_APPROVED=yes`, an approved manifest (case fingerprints), `--cap`, `--max-requests` |
| Retries | One retry, only on documented 429/529, after at most 2 s |
| Repeats | Each case is reserved and sent at most once |
| Stopping | Stops at the ceiling, the request limit, or any manifest mismatch |
| Key | Private mode-600 file outside the repository |
| Recording | Labels, latency and metered tokens go to the output file. Amounts stay in the private ledger |

## Not requested here

- Generation or semantic-verifier spending.
- Any NCTB text.
- Live concurrency with paid providers.
- Re-running the consumed frozen split.
