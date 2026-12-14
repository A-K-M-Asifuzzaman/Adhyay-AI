# Official NCTB books: catalogue, database, index and live AI Teacher, book by book

**When:** 14 Dec 2026.
**API:** `http://127.0.0.1:8303`, the old showcase code, restarted about 10:10. Every probe used
here ran after the restart. A first grade-6 batch started while the restarted API was still warming
up and lost 5 of 34 turns to a 504. That whole batch was run again, and the second run is the one
recorded.

**Sources:**
- **Database:** `adhyay_flagship`, which has the same pages and revisions as the API's
  `adhyay_d03_demo_test`. A fingerprint over every page id, chapter, page index and label matches.
- **Qdrant:** `n01-corpus-ccc82a76…`, counted with a filter on the payload key `source_sha256`, the
  collection's indexed tenant key.

**Data:**
- Per book: [`eval/reconciliation.csv`](eval/reconciliation.csv).
- Totals: [`eval/reconciliation.json`](eval/reconciliation.json).
- Probe records: `eval/reconciliation-probe-{6,7,8,9-10}.json`.

Only ids, titles from the public catalogue, counts, statuses and timings are recorded. No textbook
text, answer text or quotes are recorded.

## Totals

| | Count |
|---|---|
| `GET /v1/nctb/official-books` rows, grades 6–10 × bangla/english (grades 9 and 10 return the same 9-10 list) | 264 |
| Catalogue listings (198) → **unique book ids** | **162**. 36 files serve both the Bangla and English version listing (Arabic, Pali, Sanskrit, English for Today, …) |
| `add_to_library` (processed, revision approved and `technically_validated`, SHA-256 equal to the catalogue's) | **160** (160/160 hashes match) |
| `official_link` (link only) | **2** |
| Pages / pages equal to the PDF's page count | 24,338 / 160 of 160 books |
| Pages with a numeric printed label | 23,241 (95.5%). Median per book 95.6%. Below 90% in 5 books, lowest 12% (Class 7 Pali) |
| Chapters (`mapping_status` from the API) | 1,311, all `review_required`. 28 books are a single chapter (no headings detected) |
| Blocks / quotable blocks | 89,384 / 65,116 |
| Qdrant points | **65,116. Equal to the quotable blocks in 160 of 160 books** |
| Books with **0** points (AI Teacher cannot cite them) | **5**: Arabic 9-10, সহজ আরবি পাঠ 7 and 8, সচিত্র আরবি পাঠ 6, Pali 7 |
| Live probe completed (library add 200, chapters 200, session 201, turn 202, `complete` event) | **160/160** |
| Probe answer status | **grounded 51**, unsupported 109, errors 0 |
| Grounded answers whose every cited page belongs to that book | **51/51** (no cross-book citation) |
| Probe time (turn POST to final event) p50 / p95 / max | 1,058 / 3,331 / 23,326 ms |

## By class and version

A file shared by both versions counts in each version.

| Class | Version | Listed | Processed (add_to_library) | Link only | File shared with other version | Pages | Pages with numeric printed label | Chapters | Quotable blocks = Qdrant points | Books with 0 points | Probe: grounded / unsupported | Cited pages in the book |
|---|---|---|---|---|---|---|---|---|---|---|---|---|
| 6 | bangla | 22 | 21 | 1 | 9 | 2,129 | 1,995 | 132 | 7,748 | 1 | 4 / 17 | 4/4 |
| 6 | english | 22 | 21 | 1 | 9 | 2,231 | 2,097 | 124 | 3,452 | 1 | 6 / 15 | 6/6 |
| 7 | bangla | 22 | 22 | 0 | 9 | 2,430 | 2,199 | 129 | 8,846 | 2 | 5 / 17 | 5/5 |
| 7 | english | 22 | 22 | 0 | 9 | 2,572 | 2,340 | 138 | 3,898 | 2 | 3 / 19 | 3/3 |
| 8 | bangla | 22 | 22 | 0 | 9 | 2,893 | 2,759 | 138 | 10,605 | 1 | 4 / 18 | 4/4 |
| 8 | english | 22 | 22 | 0 | 9 | 2,949 | 2,814 | 149 | 5,205 | 1 | 6 / 16 | 6/6 |
| 9-10 | bangla | 33 | 33 | 0 | 9 | 7,046 | 6,831 | 294 | 28,199 | 1 | 13 / 20 | 13/13 |
| 9-10 | english | 33 | 32 | 1 | 9 | 7,208 | 7,000 | 304 | 10,966 | 1 | 15 / 17 | 15/15 |

Subject, title, revision, page, label, chapter, block, point and probe columns for each book are in the CSV.

## Why two books are link-only

| Book id | Class | Listing | Reason |
|---|---|---|---|
| `nctb-2026-3cnILGxDh25rewK` | 6 | সংস্কৃত (Bangla and English listings share the file) | The PDF was downloaded and its SHA-256 matches NCTB's manifest (`docs/phase-c/integrity-report.json`: verified). The importer's PDF safety check refused it because the file carries an **`/AcroForm`** (interactive form) object (`docs/v2/PROGRESS-CHECKPOINT.md`, N-01B). Its coverage record also shows `mapping: needs_review` (numbering breaks, no chapter headings). |
| `nctb-2026-SGAdFc4XqQodUUY` | 9-10 | History of Bangladesh and World Civilization (English) | Same: verified download, refused for **`/AcroForm`**. Its OCR and mapping were otherwise clean (13 chapters detected, mean OCR confidence 95). |

Neither has a revision in the database, so the API offers each as an official nctb.gov.bd link. That
is correct behaviour, not a catalogue error. Making them available means an owner decision on the PDF
safety rule (for example, flattening or ignoring form fields for these two files), followed by import
and indexing. Indexing is out of scope here: no Qdrant writes.

## What the probe does and what it shows

For each of the 160 processed books:
1. A throwaway emulator learner (rotated before the API's 100-sessions-a-day limit) adds the book
   (`POST /v1/library` with the catalogue SHA-256).
2. The learner lists its chapters.
3. It opens a tutor session scoped to the first content chapter: the first chapter after front
   matter, or the only chapter of a one-chapter book.
4. It asks one content-neutral question in the book's medium: "What are the main ideas of this
   chapter?" / "এই অধ্যায়ের মূল বিষয়গুলো কী কী?".

Every step answered for every book (160/160). The old tutor grounded the generic question in
51 books and abstained (`unsupported`) in 109. It never cited a page from another book.
`unsupported` on a summary-style question is the old system's verified-excerpt policy at work. It is
not a broken book, so read the probe as a liveness and isolation check, not as answer quality. By
version: Bangla 26 grounded / 72 unsupported, English 25 / 37. One-chapter books: 4 grounded / 24.

## Findings that matter for the flagship

1. **English-version Mathematics is almost uncitable.** Quotable blocks / points are 11 for Class 6,
   16 for Class 7, 20 for Class 8 and 34 for Classes 9-10. Higher Mathematics has 27. The rest of
   each of these books is `pdf_fallback`: the corpus registry marks its equation and numeric chunks
   `equation_unreviewed` / `numeric_unreviewed`. The Bangla Mathematics books have 112–223. Any
   page or exercise answer in an English maths book therefore has almost no textbook evidence to
   cite. Workstream B's resolver should point the learner to the page and solve with the engine,
   not wait for an excerpt.
2. **Five Arabic and Pali books have 0 points.** Their OCR is partial: `arabic_ocr_partial`
   and `source_limited`, mean confidence 52–80. Learners can add them, but the AI Teacher can only
   abstain on them. The catalogue does not say so.
3. **Printed page labels** cover 95.5% of pages. Class 7 Pali (12%) and four arts and skills books
   fall below 90%. A "page N" request in those books will often be unresolvable.
4. **Chapters:** 28 books are one chapter, so chapter scope is the whole book. No chapter mapping is
   verified (`review_required` for 1,311 of 1,311).
5. Catalogue, database, hashes and index agree exactly. No book is offered without data, and no
   processed book is hidden.

## Reproduce

```
heavy.sh 900 python -m scripts.eval.flagship.reconcile --out docs/v2/flagship/eval/reconciliation --probe-grade 6   # also 7, 8, 9-10, one lock each
heavy.sh 600 python -m scripts.eval.flagship.reconcile --out docs/v2/flagship/eval/reconciliation                    # table + merge
```
