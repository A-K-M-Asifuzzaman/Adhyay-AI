# QA-01-R5 reproducibility manifest

## Commits (branch `feature/qa-01-r5-live-evaluation`, from R4 `948d085`)

| Commit | Content |
|---|---|
| `9f747b9` | Verifier per-call instrumentation, paid-runner hardening, offline runner tests, preflight status |
| `d2bcf06` | Retry only transient transport failures; permanent errors stop the run |
| `f452a36` | Calibration: semantic rescue only for vocabulary-type insufficiency, with a test |
| `e91834f` | E3 runner; E1 evidence |
| `4a2e3b1` | **Freeze record** (hashes, model, prompt, gates); E1b evidence |
| `9e785e1` | E2 records and analysis (the single run) |
| `9297810` | E3 runner: per-run idempotency keys |
| `15663f3` | E3 records and manual classification |

Hashes of the frozen code, prompt, schema, final set and lockfile are in `FREEZE-RECORD.md`.

## Environment

- macOS, Python 3.12.6, `uv.lock` as hashed in the freeze record (httpx 0.28.1, FastAPI 0.141.1, Pydantic 2.13.5).
- PostgreSQL (local socket).
- OpenAI Responses API, `store=false`. Served snapshots: `gpt-5.4-mini-2026-03-17` and `gpt-5-mini-2025-08-07`.

## Inputs

| Input | Path | Origin |
|---|---|---|
| Development sets (380) | `services/api/tests/fixtures/claim_support/{dev,heldout,r2_independent,r3_consumed,r4_dev}.jsonl` | `3a1abcc`, `a77e8f4`, `61515ea`, `7d6fa5b`, `fec5b33` |
| Final set (175) | `docs/qa-01-r4/evidence/r4_final_eval.jsonl` (`8f3499d6…d8a4`) | `66147d0` |
| E3 questions (30) | `docs/qa-01-r4/evidence/e3_live_questions.jsonl` | `948d085` |
| E3 books | the self-authored demo books `demo-selfauthored-en` and `demo-selfauthored-bn` in a disposable database, with PDFs in that stack's blob directory | rehearsal stack |

All inputs are self-authored; none contains NCTB material.

## Commands

```sh
D=services/api/tests/fixtures/claim_support
DEV="$D/dev.jsonl $D/heldout.jsonl $D/r2_independent.jsonl $D/r3_consumed.jsonl $D/r4_dev.jsonl"

# Paid runs need the owner's approval, an exported key and the approved caps.
ADHYAY_PAID_EVAL_APPROVED=yes PYTHONPATH=. python scripts/eval/paid_semantic_eval.py \
  --model gpt-5.4-mini --cap <cap> --max-requests 390 --out docs/qa-01-r5/evidence/e1-records.json $DEV      # E1
ADHYAY_PAID_EVAL_APPROVED=yes PYTHONPATH=. python scripts/eval/paid_semantic_eval.py \
  --model gpt-5-mini   --cap <cap> --max-requests 374 --out docs/qa-01-r5/evidence/e1b-records.json $DEV     # E1b
ADHYAY_PAID_EVAL_APPROVED=yes PYTHONPATH=. python scripts/eval/paid_semantic_eval.py \
  --model gpt-5.4-mini --cap <cap> --max-requests 190 --out docs/qa-01-r5/evidence/e2-records.json \
  docs/qa-01-r4/evidence/r4_final_eval.jsonl                                                                # E2
ADHYAY_PAID_EVAL_APPROVED=yes PYTHONPATH=. python scripts/eval/e3_live_rag.py --db <disposable_db> \
  --blobs <that stack's blob dir> --cap <cap> --out docs/qa-01-r5/evidence/e3-records.json                   # E3

# Free: recompute every metric from the stored records
PYTHONPATH=. python scripts/eval/paid_semantic_eval.py --analyse docs/qa-01-r5/evidence/e2-records.json \
  --model gpt-5.4-mini docs/qa-01-r4/evidence/r4_final_eval.jsonl
PYTHONPATH=. python scripts/eval/e3_live_rag.py --db <disposable_db> --blobs <dir> --out /tmp/e3.json --mock   # no network
```

A rerun of a paid command skips every claim that already has a successful judgment, so pointing it at an existing records file costs nothing extra. Model replies are not deterministic, so a fresh paid run can differ slightly. The stored records are the evidence of record, and `--analyse` reproduces every table from them.

## Evidence files

`docs/qa-01-r5/evidence/`:

- `e1-records.json`, `e1-analysis.json`
- `e1b-records.json`, `e1b-analysis.json`
- `e2-records.json`, `e2-analysis.json`
- `e3-records.json`, `e3-classification.json`

Each record holds the raw reply, verdict, tokens, latency, HTTP status, served model and any error. None holds a key or request headers; checked by scanning for `sk-`, `Authorization` and `Bearer`.
