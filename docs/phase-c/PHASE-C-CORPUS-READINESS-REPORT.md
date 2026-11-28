# NCTB corpus readiness report

Date: 2026-11-28. Scope: the 2026 NCTB secondary textbooks held locally (162 PDFs). This report covers integrity, OCR quality, evidence safety, page mapping, access control, human review, local indexing and the plan for paid embedding.

Everything below was measured on the owner's computer. No NCTB text, OCR output or page image was sent to any external service, and no OpenAI call was made. The only network reads were public pages: the four nctb.gov.bd class pages, the nctb.gov.bd officers directory and OpenAI's public pricing page. No NCTB PDF or OCR text is in the repository; the JSON reports in this folder hold only metadata (tokens, titles, hashes, counts, page indexes).

Supporting files in this folder:

| File | Contents |
|---|---|
| `integrity-report.json` | Per-PDF hashes, official listing check, chunk lineage |
| `ocr-study.json` | Stratified 131-page OCR comparison, by subject and content type |
| `ocr-textlayer.json` | Why the native text layer cannot serve as an accuracy reference |
| `mapping-report.json` | Per-book printed page numbers and chapter headings |
| `eligibility-recount.json` | Verified-eligible chunks and tokens under the final quality gate |

## A. Starting and ending commits

| | Commit | Branch |
|---|---|---|
| Start | `2150c28` ci: run golden image tests on macOS baselines only | `dev` (in sync with GitHub at the start) |
| End | see the list below; the last commit adds this report | `feature/phase-c-corpus` (local only, not pushed) |

Commits made in this phase, oldest first:

| Commit | Change |
|---|---|
| `41aaedc` | feat(ingestion): corpus integrity audit with official listing and chunk lineage checks |
| `055cfcb` | feat(api): separate technical validation from per-use source rights |
| `fcbc62e` | feat(ingestion): keep unreviewed digits, equations and tables out of verified evidence |
| `de0c3cb` | feat(ingestion): stratified OCR study and per-book page and chapter mapping report |
| `a6fbfab` | feat(ingestion): index only authorised books and refresh stale payloads |
| `ccaaa32` | fix(ingestion): match book titles regardless of Unicode composition |
| (this commit) | docs: Phase C corpus readiness report and final NCTB permission request |

## B. PDF integrity results

`python -m services.ingestion.integrity --data nctb-data` re-hashes every PDF and re-reads the four official class pages. A record is **verified** only when SHA-256, size and page count equal the manifest, the official page still lists the same government-cloud link for the same title, class and version, the OCR has one page per PDF page, and every chunk's lineage holds.

| Check | Result |
|---|---|
| PDFs verified | **162 of 162** (0 missing, 0 changed, 0 ambiguous) |
| SHA-256, size and page count equal the manifest | 162 of 162 |
| Official rows on nctb.gov.bd today / in the manifest (retrieved 2026-11-26) | 198 / 198, same links, titles, classes and versions |
| Listed officially but missing locally | 0 |
| Byte-identical PDFs under different listings | 0 groups |
| Total size, pages | 6,797,199,366 bytes, 24,629 PDF pages |
| OCR files with one page per PDF page | 162 of 162 |
| Chunk lineage (`chunks-o0.jsonl`) | 90,044 chunks; 0 duplicate IDs, 0 unknown sources, 0 source-hash mismatches, 0 page-text hash mismatches, 0 spans outside their page |

The audit was re-run after the chunk file was regenerated under the final quality gate (section K): still 162 verified and 0 lineage problems.

## C. Corpus inventory and verified source coverage

- 162 PDF files, from 198 official rows (some files serve both the Bangla and English listing), Classes 6, 7, 8 and 9–10, general secondary track, 2026 edition.
- OCR language per book: `ben` 78, `eng` 63, `ben+eng` 17, `ben+ara` 4.
- Every book is verified at source level (B). None is human-verified at content level (H).

Baseline differences from the brief: the brief quoted 88,400 chunks and 57,562 verified-eligible chunks (15.32 M tokens). The files on disk give 90,044 chunks and 25,462,744 cl100k tokens. 88,400 was the point count of the earlier local Qdrant collection, built from an older chunk file; the earlier eligibility figure predates the current OCR. All numbers in this report come from the current files.

## D. OCR experiments and measured accuracy

**No human ground truth exists yet.** The six transcriptions in `nctb-data/ocr-gt/ground-truth.json` were machine-made and marked for re-checking by a person, so the figures below measure agreement and known error signatures, not true accuracy. No page is counted as human-verified.

**Machine reference (6 Bangla pages, 2,059 characters).** Errors are measured against that unreviewed reference:

| Configuration | CER | WER | Digit errors |
|---|---|---|---|
| `ben+eng` 300 dpi (stored OCR for 17 books) | 6.41% | 15.77% | 29.2% |
| `ben` 300 dpi + danda fix (stored OCR for 78 books) | 4.91% | 10.71% | 41.7% |
| `ben` 400 dpi | 10.39% | 17.56% | 45.8% |
| `ben` 300 dpi binarised | 5.39% | 12.20% | 50.0% |
| `script/Bengali` 300 dpi + danda fix | **4.42%** | **8.93%** | **20.8%** |

Higher resolution and binarisation made results worse, so neither was adopted.

**Stratified study (131 pages, 36 strata by class, version and subject, 410 OCR runs).** Each page was re-read with every configuration suitable for its book. "Digit errors" here is the share of Latin digits in books that print only Bangla digits, a known error signature; it is not a CER.

| Subject (pages) | Stored-style config | `script/Bengali` | Note |
|---|---|---|---|
| Mathematics (26) | `ben+eng`: conf 83.0, 93% pages flagged, digit errors 33.4% | conf 82.4, 87% flagged, 28.5% | English books: `eng` conf 89.3 |
| Biology (10) | `ben+eng`: 86.8, 80%, 17.6% | 85.5, 40%, **8.5%** | |
| Science (14) | `ben+eng`: 87.6, 100%, 4.4% | 88.5, 67%, 3.6% | |
| Accounting (6) | `ben+eng`: 89.8, 75%, 10.3% | 89.8, 75%, **3.1%** | |
| Pali (8) | `ben`: 67.2, 75%, 14.5% | 68.2, 75%, 5.8% | |
| Sanskrit (5) | `ben+san`: 77.6, 100%, 25.7% | 76.4, 100%, 6.8% | |
| Arabic (12) | `ben+ara`: 66.5, 83%, 43.3% | not applicable | `ara` alone: conf 41.9 |
| Physics (12), Chemistry (12) | `eng`: 93.7 / 93.3 | not applicable | Sampled pages were English version |

| Content type (pages) | `ben+eng` | `script/Bengali` | `eng` |
|---|---|---|---|
| Prose (38) | conf 82.4, digit errors 26.8% | 84.9, 6.4% | 94.2 |
| Table (34) | 80.4, 27.3% | 83.1, 6.9% | 93.5 |
| Formula (26) | 76.6, 38.4% | 75.2, 39.2% | 90.6 |
| Diagram (33) | 81.2, 24.7% | 83.4, 15.6% | 91.0 |

Formulas are not fixed by any configuration: every one leaves 92–100% of formula pages flagged.

**Native text layer.** Only 15 of 366 pages in the one book with a text layer (Class 9–10 Physics) have one, so it cannot serve as an accuracy reference (`ocr-textlayer.json`). The earlier note that this book had a usable text layer was wrong.

**Whole-book pilot.** Four books were fully re-read with `script/Bengali` (823 pages):

| Book | Stored | Pages < 60 conf | Latin-digit share | Flagged paragraphs | Pilot result |
|---|---|---|---|---|---|
| Class 8 Science | `ben` | 1 → 1 | 0.475 → **0.150** | 10.1% → 6.5% | clear gain |
| Class 6 Mathematics | `ben` | 3 → 2 | 0.355 → 0.286 | 27.1% → 25.1% | small gain |
| Class 8 Mathematics | `ben+eng` | 12 → **27** | 0.509 → 0.455 | 40.6% → 41.7% | worse |
| Class 9–10 Chemistry | `ben+eng` | 1 → 1 | 0.731 → 0.698 | 23.7% → 18.7% | mixed (fewer English letters read: 17,454 → 13,929) |

**Decision: no full re-OCR.** `script/Bengali` helps Bangla-only science-type books but harms books with English formulas, and without human ground truth no change can be proven correct. Evidence safety was fixed in the quality gate instead (E). The pilot output is kept in `nctb-data/ocr-study/pilot/` and is not used for serving. Re-OCR candidates for after the human review: Bangla-only Science, Biology, Accounting, Pali and Sanskrit books with `script/Bengali`.

## E. Mathematics and science evidence quality

The quality gate (`services/ingestion/quality.py`) decides which chunks may back a verified answer. A flagged chunk stays searchable, so "page 10, problem 2" still finds its page, but an answer built on it sends the learner to the original page instead of quoting the OCR text. New rules in this phase:

| Rule | Catches | Chunks flagged |
|---|---|---|
| `latin_digit_in_bangla_digit_book` | a Latin digit in one of the 82 books that print only Bangla digits (Tesseract reads ৪ as 8, ০ as 0) | 8,900 |
| `numeric_unreviewed` | in Mathematics, Physics, Chemistry and Accounting books: a line with a number and an operator, or three or more numbers in the chunk | 9,601 |
| `equation_unreviewed` | an equation-like line in any book | 4,295 |
| `table_values` | four or more lines carrying two or more numbers each | 5,552 |
| `danda_between_digits` | a decimal point read as a danda ("৩।৫") | 433 |

Existing rules still apply: mixed digit scripts, lost superscripts and subscripts, letter-digit runs, detached numbers, Latin noise in Bangla, diagram labels, low page confidence, the 614 pages pending review, source limitations and partial Arabic OCR.

Result: Mathematics keeps 12.2% of its chunks as verified-eligible (886 of 7,263), Chemistry 38.4% (810 of 2,110), Physics 45.7% and Accounting 45.9%, against 83.6% for humanities and 87.5% for language books. Most numeric content in these subjects therefore waits for a person. That is deliberate: a misread digit changes the answer, and a machine check cannot prove a digit right. These are machine-classified eligibility figures, not human-verified correctness.

A title-matching bug was found and fixed during the recount: official titles spell য় in two Unicode forms, so the Bangla Chemistry book was at first not recognised as a numeric subject (`ccaaa32`, with a regression test).

## F. Arabic and Pali limitations

- **Arabic** (4 books, 1,051 chunks): Tesseract misses much vowelled Arabic. `ara` alone scores mean confidence 41.9 and `script/Arabic` 40.2; `ben+ara` reaches 66.5 but still mixes up digits. Every chunk carries `arabic_ocr_partial`, so **0 Arabic chunks are verified-eligible**. They need a better recognition method or human transcription.
- **Pali** (4 books): there is no Tesseract Pali model; NCTB prints Pali in Bengali script, so `ben` is used. The Class 7 Pali scan is 72 ppi on 109 of 114 pages (the Google Drive mirror is byte-identical), so all its 537 chunks are `source_limited`. The other Pali books are 71% machine-eligible, but confidence is low (mean 67–68), so their readings need a person most of all.
- **Sanskrit** (4 books): `ben+san` gives no gain over `ben`; `script/Bengali` cuts digit errors (25.7% → 6.8%) and is a re-OCR candidate after review.

## G. Chapter and page mapping

`python -m services.ingestion.mapping` checks every book. The PDF page index stays the navigation key, and the printed number is a separate label. No heading is invented: a book whose headings are not found stays one chapter.

| Measure | Result |
|---|---|
| PDF pages | 24,629 |
| Printed number read from the page itself | 20,383 (82.8%) |
| Printed number inferred from neighbouring pages | 3,139 (12.7%) |
| No printed number (covers, front and back matter) | 1,107 (4.5%) |
| Unnumbered pages inside a numbered run | 0 |
| Books with roman-numbered front matter | 8 (8 pages) |

| Book state | Books |
|---|---|
| `needs_review` | **69** |
| `no_problem_found_contents_unread` (the contents page could not be parsed for a cross-check) | 87 |
| `consistent_with_contents` | 6 |
| Human-verified | 0 |

Reasons for `needs_review`: chapter numbers skip or repeat (33), no chapter headings recognised (29), detected chapters differ from the contents page (11), printed numbering breaks (5), most numbers inferred (1). "Consistent" is a machine result and does not mean verified.

## H. Human review status

The workflow is built and tested; **no page has been reviewed yet**, and no annotation was fabricated.

- `python -m services.ingestion.review package` writes, per page, the page image (rendered locally from the hash-checked PDF), the OCR text, quality flags, formula-like lines, book identity, chapter, printed page and blank `decision` and `correction` fields. Packages contain textbook content, so they go under `nctb-data/review/packages/`, never into the repository.
- `review import` records each filled-in decision (`accept`, `correct` with the full corrected text, or `exclude`), with a named reviewer, in the append-only `source_reviews` table (migration 0008). A decision applies only to the exact page text the reviewer saw (its SHA-256); if the text changed, it is refused.
- `review authorize` changes technical status, rights or the publication switch only with a named reviewer and written evidence, and logs old and new values.
- An official book becomes `technically_validated` only when a person has accepted every page. OCR confidence never approves anything. A corrected or excluded page keeps the book out of validation until the correction is imported as a new revision.
- No review action modifies the PDF or the stored OCR text (tested).

| Item | Count |
|---|---|
| Pages reviewed by a person | 0 of 24,629 |
| Books technically validated | 0 of 162 |
| Pages pending review from the original OCR (confidence < 60) | 614 |

## I. Source-permission status

Technical validation and legal rights are separate columns on every revision (migration 0007):

| Use | Column | Status for every NCTB book |
|---|---|---|
| A. Local processing (OCR, chunking, local index) | `rights_local_processing` | **pending** |
| B. Sending text to OpenAI (embeddings, answers) | `rights_third_party_ai` | **pending** |
| C. Display to students | `rights_student_display` | **pending** |
| D. Redistribution (PDF download, offline pack) | `rights_redistribution` | **pending** |

Use A has been carried out on this computer only, as recorded in `docs/rag/PERMISSIONS.md`; uses B to D have not happened. The self-authored demonstration books carry all four rights as the team's own work.

What the code enforces (all tested in `test_source_authorization.py`):

- Learners see a revision only if it is `approved`, `technically_validated` and has display granted. This holds for every route: catalogue, subjects, chapters, sections, page, citation, tutor scope, practice and progress. An unauthorised book returns 404 even by direct ID.
- PDF download and offline pack also need the redistribution right. With display granted but redistribution pending, only those two routes refuse.
- An external AI tutor is refused (403) before any call unless the book has the third-party AI right. The external embedder receives only chunks of books with that right, and refuses to run without the rights database.
- Rights change only through `review authorize`, with evidence and an audit row.

**Permission request**: `docs/rag/NCTB-PERMISSION-REQUEST.md` is final and **not sent**. It now asks about uses A–D separately, offers a three-book pilot (at most 20 test users), and covers OpenAI processing (text only, `store: false`, terms to be confirmed), retention and deletion, and states that a public release would be a new request. The contacts were re-read today from https://nctb.gov.bd/pages/officers: Chairman (chairman@nctb.gov.bd), Member (Textbook) (membertext@nctb.gov.bd) and Chief Editor, acting (chiefeditor@nctb.gov.bd). The directory gives no postal address. Sending needs the owner's approval, the placeholders filled in and the supervisor's review.

Not authorisation: the free download, the books' educational purpose, the instructor's approval and passing technical checks. None of these grants uses B, C or D.

## J. Local indexing verification

All runs used the free local hash embedder (`--embedder hash`); nothing left the computer.

**Readiness test on 6,000 real chunks** (temporary Qdrant, deleted afterwards):

| Step | Result |
|---|---|
| 1. Interrupted run (`--limit 2500`) | 2,500 added |
| 2. Resume | 3,500 added, 2,500 skipped |
| 3. Re-run | 0 added, 6,000 skipped (idempotent) |
| 4. Chunk file replaced by the new quality gate; `--verify` | 1,368 stale payloads found; **exit 1** |
| 5. Re-index | 0 re-embedded, **1,368 payloads rewritten** |
| 6. `--verify` | 0 missing, 0 stale, 0 orphans, 0 wrong dimension; exit 0 |
| 7. `--embedder openai` without `--database-url` | refused before loading the key; exit 1; nothing sent |

**Full local index** (`nctb-data/qdrant`, collection `chunks-o0-hash-v1`), brought up to date with the final chunk file:

| Run | Added | Skipped | Payloads rewritten | Pruned |
|---|---|---|---|---|
| Refresh with `--prune` (the old collection held 88,400 points from an older chunk file) | 53,366 | 36,678 | 36,678 | 51,722 |
| After the Unicode title fix | 0 | 90,044 | 672 | 0 |
| Re-run | 0 | 90,044 | 0 | 0 |
| `--verify` | 90,044 points for 90,044 chunks; 0 missing, 0 stale, 0 orphans, 0 wrong dimension: **ok** | | | |

What the indexer now guarantees:

- **Idempotency and resume**: point IDs come from chunk ID plus text hash, so a re-run skips stored points and an interrupted run continues.
- **Duplicates**: a duplicate chunk ID stops the run (tested).
- **Versioning**: the payload carries the PDF SHA-256, page-text SHA-256, OCR language and post-processing, and the quality flags. A changed payload is rewritten without re-embedding; changed text gets a new point; `--prune` removes points of edited chunks; `--verify` compares full payloads.
- **Authorisation filter**: `--database-url` limits indexing to books whose revision allows the use. An external embedder needs it, and receives only chunks of books with the third-party AI right (tested with a spy embedder: 0 texts of unauthorised books sent). Today no book has that right, so a paid run would send nothing.

## K. Final verified-eligible chunk and token counts

| | Before Phase C | Final |
|---|---|---|
| Chunks (400 cl100k tokens, page-bounded, no overlap) | 90,044 | 90,044 |
| Tokens | 25,462,744 | 25,462,744 |
| Verified-eligible chunks | 71,760 (79.7%) | **65,532 (72.8%)** |
| Verified-eligible tokens | 20.06 M | **18,243,003 (71.6%)** |

| Subject group | Chunks | Eligible | Share | Tokens | Eligible tokens |
|---|---|---|---|---|---|
| Humanities | 43,556 | 36,397 | 83.6% | 12,248,548 | 10,140,707 |
| Language | 16,631 | 14,548 | 87.5% | 4,783,553 | 4,182,401 |
| Science (general) | 6,976 | 5,623 | 80.6% | 1,970,618 | 1,557,369 |
| Mathematics | 7,263 | 886 | 12.2% | 2,074,978 | 191,871 |
| Accounting and finance | 3,048 | 1,398 | 45.9% | 873,188 | 360,248 |
| Pali | 2,825 | 2,012 | 71.2% | 815,256 | 577,706 |
| Biology | 2,390 | 1,387 | 58.0% | 666,792 | 363,111 |
| Physics | 2,358 | 1,077 | 45.7% | 653,867 | 266,573 |
| Chemistry | 2,110 | 810 | 38.4% | 598,947 | 210,073 |
| Sanskrit | 1,836 | 1,394 | 75.9% | 519,178 | 392,944 |
| Arabic | 1,051 | 0 | 0.0% | 257,819 | 0 |

The most frequent reasons a chunk is not eligible (a chunk can have several): `numeric_unreviewed` 9,601, `latin_digit_in_bangla_digit_book` 8,900, `mixed_digit_scripts` 8,730, `detached_numbers` 7,075, `table_values` 5,552, `equation_unreviewed` 4,295, `latin_noise_in_bangla` 3,282, `diagram_labels` 2,538, `pending_review` 1,309, `low_confidence_page` 1,289. Per-book figures are in `eligibility-recount.json`.

These are machine classifications under the quality gate. They do not mean the text is human-verified correct.

## L. Proposed Phase D embedding costs

Prices were read today from OpenAI's official pricing page (https://developers.openai.com/api/docs/pricing; platform.openai.com/docs/pricing redirects there). They match the repository's price table (`services/api/openai_tutor.py`). Tokens are exact cl100k_base counts, the encoding the embedding models bill by.

| Model | Price per 1 M input tokens |
|---|---|
| text-embedding-3-small | $0.02 |
| text-embedding-3-large | $0.13 |

The page lists no Batch discount for embeddings.

Recommended: embed **every chunk** of an authorised book, not only eligible ones. Flagged chunks must still be findable, so that a question about "page 10, problem 2" reaches its page; the gate result travels in the payload and decides whether an answer may quote the chunk.

| Scope | Tokens | text-embedding-3-small | text-embedding-3-large |
|---|---|---|---|
| Pilot: Class 8 Science, Class 6 Mathematics, Class 9–10 Chemistry (Bangla) | 992,544 | $0.0199 | $0.1290 |
| Verified-eligible chunks only, whole corpus | 18,243,003 | $0.3649 | $2.3716 |
| All chunks, whole corpus | 25,462,744 | $0.5093 | $3.3102 |
| All chunks, with one complete retry allowed | 50,925,488 | $1.0185 | $6.6203 |

- **Model**: text-embedding-3-small. It is 6.5 times cheaper, and nothing measured here shows the large model would help. Compare both on the pilot's held-out questions before the full run.
- **Dimensions and storage** (float32 vectors, 90,044 points, before payload and index): 1,536 dims about 553 MB; 512 dims about 184 MB; 3,072 dims (large) about 1.1 GB.
- **Batches**: the indexer sends 256 chunks per request (about 72,000 tokens on average), each charged to the ledger before it is sent.
- **Query cost**: embedding a question (about 50 tokens) costs about $0.000001. A grounded answer with `gpt-5.4-mini` ($0.75 / $4.50 per 1 M input / output tokens, same page) at an estimated 2,500 input and 400 output tokens costs about $0.0037, roughly $3.70 per 1,000 questions. This is an estimate; the ledger records actual usage per call.
- **Re-embedding**: needed only when chunk text changes (re-OCR or corrections). A quality-gate change rewrites payloads for free (J).
- **Proposed caps**, for the owner to approve: pilot $0.10; full corpus $1.50 (all chunks plus one retry plus headroom). Embedding never needs the reported $19.51 balance.

## M. Backend and Flutter test results

| Suite | Result | Exit code |
|---|---|---|
| Backend (`pytest`, fresh PostgreSQL database, all migrations) | **482 passed**, 0 failed (460 before this phase) | 0 |
| Flutter (`flutter test`) | 338 passed, 3 skipped (unchanged count) | 0 |
| `ruff check` | clean | 0 |
| Migrations 0007 and 0008 on copies of the real demo and local-book databases | upgrade, downgrade to 0006, upgrade: all clean | 0 |

On the demo database copy, the 3 self-authored books became `technically_validated` with all rights granted, so the demo is unchanged. On the local-book copy, the 2 imported NCTB books stayed `needs_review` with all rights pending, and remain invisible.

New tests cover access control on every route, redistribution versus display, refusal of an external AI provider, lifecycle labels, review rules and the audit trail, review package round-trips, the new quality rules, Unicode title matching, chunk lineage drift, page mapping, payload refresh, pruning, duplicate IDs and the authorised-only embedder.

The Jamdani design, Firebase auth, demo textbooks, AI Teacher, Banglish gate, Practice, Progress, offline reading, camera, citation verification and the spend ledger were not changed beyond the visibility gate; their tests pass.

## N. Remaining technical blockers

1. **No human ground truth.** True OCR accuracy is unknown until a person transcribes a stratified sample (the review packages make this possible). Phase D should start with at least 100 human-reviewed pages across subjects.
2. **No book is validated.** A book can be shown only after a person accepts every page. A 300-page book is a few hours of review.
3. **Maths and chemistry evidence is mostly unverified** (12.2% of mathematics chunks and 38.4% of chemistry chunks are eligible): it needs page review, or better OCR proven on human ground truth.
4. **Arabic and the Class 7 Pali scan** cannot be verified from current OCR (F).
5. **Chapter mapping**: 69 books need review, and 87 could not be cross-checked against their contents page.
6. **Local Qdrant runs embedded**, which Qdrant does not recommend above 20,000 points. Use Qdrant server mode for the full corpus.
7. Corrections are recorded but applied only by importing a new revision; there is no in-place correction path, by design.

## O. Remaining authorisation blockers

1. Written NCTB permission for uses B (OpenAI), C (display) and D (redistribution), and confirmation for A. Every book stays `pending` until a reply is recorded with `review authorize`.
2. The owner's approval to send the permission request; the placeholders and the supervisor's review are needed first.
3. Confirmation of OpenAI's current API data-use and retention terms before any use B.
4. A spending cap approved by the owner for Phase D. The previously reported $19.51 balance is not an authorisation; no paid indexing was approved in Phase C.

## P. Git, privacy and spending confirmation

| Item | Status |
|---|---|
| Repository visibility | **PRIVATE** (checked with `gh repo view`) |
| Pushes, merges into `main`, force-pushes | none; all commits are on the local `feature/phase-c-corpus` branch |
| NCTB PDFs, OCR text, review packages or chunks in Git | none; the reports here hold only metadata (scanned for long text fields) |
| CI artifacts with source material | none |
| API credentials in Git or logs | none; the key stays in the untracked backup `.env`, and was not read in this phase |
| NCTB text, OCR or page images sent to an external AI service | none |
| OpenAI API calls / credit spent | **0 calls, $0.00** |
| Paid image-model calls | none |
| Emails or requests sent to NCTB | none |
| Codex | not invoked |

## Q. Exact next Phase D requirements

Phase D must not start paid embedding or NCTB RAG until all of these hold:

1. **NCTB written permission** recorded per book with `review authorize`: at least use B for any embedding, and C for any display, with the reply kept as evidence.
2. **Owner-approved spend cap** for the run, enforced by the fail-closed ledger (`--ledger-url`, `--cap-usd`), and confirmation of OpenAI's data terms.
3. **Human review** of the pilot books: every page accepted (or corrected and re-imported) by a named reviewer, plus a stratified human-transcribed OCR sample of at least 100 pages.
4. **Pilot before corpus**: embed only the permitted pilot books (about 1 M tokens, about $0.02), with `--database-url` so unauthorised books are excluded automatically, then `--verify` to exit 0.
5. **Stop conditions**: the ledger cap is reached; any verify failure; any chunk of a book without use B in the payload; or retrieval quality on the held-out pilot questions not better than the hash baseline.
6. **Index**: Qdrant in server mode for the full corpus; choose the embedding dimension before the first paid call. Re-embedding is needed only when chunk text changes, since gate changes rewrite payloads for free.
7. Only after the pilot is reviewed: the remaining books, one authorised batch at a time.

## Final verdict

`PHASE_C_READY_FOR_D_PENDING_PERMISSION`

The technical preparation is complete: integrity is verified, the evidence gate is fail-closed, access control holds on every route, and the review workflow and resumable, authorisation-filtered indexing are in place and tested. No NCTB book is authorised for any use, and none is human-validated. Restricted Phase D operations (sending text to OpenAI, display to students, redistribution) remain disabled until NCTB's written permission, the owner's spending approval and human review are in place.
