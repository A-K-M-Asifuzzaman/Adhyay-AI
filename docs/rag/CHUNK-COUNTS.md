# Chunk counts: which configuration gives which number

**Chunker** (`services/ingestion/nctb.py`):

- packs paragraphs, split at blank lines, up to **400 `cl100k_base` tokens**;
- splits a paragraph longer than that on word boundaries;
- never crosses a page, so every chunk cites exactly one page;
- may add an optional word-aligned **overlap**, which repeats the end of the previous chunk on the same page.

Overlap changes chunk *size*, never the chunk *count*.

| Count | Tokens (overlap 0 / 64) | Configuration | Where reported |
|---|---|---|---|
| **88,267** | 24,890,275 / 28,654,420 | All 162 files. The Arabic books are OCR'd with `ben+eng`, the original setting | Cost report §5–6 (2026-11-27) |
| **86,952** | — / 28,284,510 | The 88,267 minus the four low-confidence books: সহজ আরবি পাঠ (7) and (8), পালি (7) and আরবি (9–10), 1,315 chunks | Cost report §6 |
| **88,400** | 24,940,610 / 28,713,399 | **Current.** All 162 files after re-OCR of the four Arabic books with `ben+ara`. Recovering Arabic text adds 133 chunks | This file |
| **86,956** | 24,558,468 / 28,286,422 | Current, minus the four low-confidence books (now 1,444 chunks) | This file |
| **57,562** | 15,320,364 / — | Current, overlap 0, **verified-eligible only**: no quality flag, page confidence ≥ 60, not source-limited, not partial Arabic | This file |
| 53,758 | — / 16,578,381 | The same with overlap 64. Overlap can carry a flagged line into a neighbour | This file |

Embedding cost of the current configurations (standard prices read 2026-11-26):

| Configuration | `text-embedding-3-small` | `text-embedding-3-large` |
|---|---|---|
| All, overlap 0 | $0.4988 | $3.2423 |
| All, overlap 64 | $0.5743 | $3.7327 |
| Without the four books, overlap 64 | $0.5657 | — |
| Verified-eligible only, overlap 0 | $0.3064 | $1.9916 |

The chunk files (`nctb-data/chunks-o0.jsonl`, `chunks-o64.jsonl`) contain textbook text and stay outside the repository.
