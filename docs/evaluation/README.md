# AI Teacher evaluation

All evaluation data is **self-authored** and was written for this project. Question sets were frozen and hashed before each change they measure. Results are pre-generation retrieval decisions unless marked as live. Raw data is in [`../rag/`](../rag/) and [`../../services/ingestion/eval/`](../../services/ingestion/eval/).

## Live generation (2026-11-28)

A controlled run with the OpenAI Responses API (`gpt-5.4-mini`) on the two demonstration books, under a separate US$0.10 cap:

| Measure | Result |
|---|---|
| API calls | 30 |
| Estimated cost | US$0.023668 |
| Expected behaviour on the 25-question demonstration script | **25/25** (one explanation limited by what its source page says) |
| Off-topic questions | Refused before any model call, at no cost |
| Median latency | about 1.6 s |

No NCTB content was sent. Data: [`../rag/phase-b2/live-results.json`](../rag/phase-b2/live-results.json).

## Retrieval and abstention (offline, deterministic)

"Kept" means the correct passage reached the tutor. "Refused" means an unsupported question was stopped before generation.

| Frozen set | Supported kept | Unsupported refused | Citations valid |
|---|---|---|---|
| Final Banglish and mixed-script set (22 / 20) | 6 | **20/20** | 6/6 |
| Earlier held-out set (23 / 22) | 12 | **22/22** | 9/9 |
| Instructor demonstration script (21 / 4) | 21 | **4/4** | 34/34 |

No unsupported question is accepted on any set. Recall for Banglish questions is the main open problem: refusing is the safe failure.

## Terminology

English science terms inside Banglish ("photosynthesis kivabe hoy") are matched through a bilingual index learned from the parallel English and Bangla demonstration books.

- **Used by retrieval:** only pairs that the books name themselves, through an aligned title, a definition or a shared loanword. There are 52 such terms.
- **Not used yet:** pairs found only through co-occurrence statistics. They wait for a teacher's review using the [review form](terminology-review-form.md).

Builder: `services/ingestion/terminology.py`. Index: `services/api/fixtures/terminology-demo.json`.

## OCR (reference sample)

On a six-page reference sample, Bangla-only recognition reduced the character error rate from 6.41% to 5.10% and the word error rate from 15.8% to 10.7%. Low-confidence pages (614) are excluded from evidence until reviewed. Data: [`../rag/phase-b1/ocr-eval.json`](../rag/phase-b1/ocr-eval.json).
