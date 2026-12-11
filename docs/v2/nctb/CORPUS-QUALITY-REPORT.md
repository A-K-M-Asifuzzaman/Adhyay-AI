# NCTB corpus verification and quality (N-01)

**Measured:** 10 December 2026, from the artifacts already on the project SSD. Nothing was downloaded again and nothing was OCR'd again.

**Tool:** `scripts/nctb_n01_registry.py`. It writes **numbers only**: no text, excerpt or derivative.

**Per-book registry:** [nctb-corpus-registry-2026.json](nctb-corpus-registry-2026.json), 162 books. Each row gives:
- the hash check;
- OCR engine, language and dpi;
- pages, mean confidence, pages below 60, empty pages and running header/footer lines;
- chunk, eligible and duplicate counts, the quality-flag counters, and printed-page status.

## Verification

| Check | Result |
|---|---|
| Official 2026 catalogue listings (Classes 6–10, general secondary) | **198** |
| Physical PDFs in the manifest / present on disk | **162 / 162** (198 listings → 162 files, because a Bangla and an English listing can share one file) |
| SHA-256 re-hashed against the manifest | **162 / 162 match** |
| PDF pages (manifest) / OCR page records | **24,629 / 24,629**; all 162 books match page for page |
| Year / edition | 2026, single edition, no duplicate files |
| Classes | 6: 35 files · 7: 35 · 8: 35 · 9–10: 57 |
| Chunks / machine-eligible | **90,044 / 65,532** (72.8%); every chunk belongs to a known book (0 orphans) |
| OCR engine | Tesseract 5.5.3, 300 dpi; languages ben 78, eng 63, ben+eng 17, ben+ara 4 |
| Authorization | 0 books with any content grant (see the [usage matrix](CONTENT-USAGE-DECISION-MATRIX.md)) |

## Quality, by class

| Class | Books | Pages | Mean OCR confidence | Pages < 60 | Empty pages | Chunks | Eligible | Eligible % |
|---|---|---|---|---|---|---|---|---|
| 6 | 35 | 3,613 | 88.6 | 46 | 10 | 12,050 | 9,352 | 77.6 |
| 7 | 35 | 4,009 | 88.0 | 159 | 18 | 13,906 | 10,550 | 75.9 |
| 8 | 35 | 4,555 | 87.9 | 102 | 15 | 15,801 | 12,390 | 78.4 |
| 9–10 | 57 | 12,452 | 88.5 | 274 | 25 | 48,287 | 33,240 | 68.8 |
| **All** | **162** | **24,629** | | **581** | **68** | **90,044** | **65,532** | **72.8** |

## Quality, by subject family

| Family | Books | Pages | Mean confidence | Eligible % | Main problem |
|---|---|---|---|---|---|
| Humanities | 95 | 12,068 | 90.4 | 83.6 | Clean |
| Language | 25 | 3,790 | 89.7 | 87.5 | Clean |
| Science | 10 | 1,830 | 91.1 | 80.6 | Clean |
| Mathematics | 10 | 2,562 | 83.1 | **12.2** | 3,163 unreviewed equations; lost super/subscripts |
| Physics / Chemistry / Biology | 6 | 1,996 | ≈90 | 38–58 | Formulas and numeric values awaiting review |
| Accounting & finance | 4 | 754 | 90.1 | 45.9 | Tables of values |
| Arabic | 4 | 691 | **65.7** | **0** | Arabic script only partly recognised; 277 pages below 60 |
| Pali | 4 | 516 | 73.7 | 71.2 | Low confidence; the weakest book scores 51.6 |
| Sanskrit | 4 | 422 | 76.9 | 75.9 | Low confidence |

Five books have no machine-eligible chunks at all: the four Arabic books and Class 7 Pali (confidence 51.6).

## Detected defects (chunk counts, out of 90,044)

| Signal | Chunks | Note |
|---|---|---|
| Broken Bangla (a vowel sign or ঁ/ং/ঃ with no base letter, or a doubled sign) | 1,347 | OCR splitting of conjuncts |
| Unicode replacement character | 0 | No encoding damage |
| Mixed Latin and Bangla digits in one number | 6,144 | Plus 8,900 flagged Latin digits in Bangla-digit books |
| Numeric values awaiting review / detached numbers | 9,601 / 7,075 | Numbers are not trusted until reviewed |
| Equations awaiting review; lost superscript / subscript | 4,295; 1,876 / 879 | Mathematics and science |
| Table values / diagram labels | 5,552 / 2,538 | Tables flattened by OCR; figure labels mixed into text |
| Latin noise in Bangla text | 3,282 | |
| Arabic only partly recognised | 1,051 | |
| Low-confidence page | 1,289 | |
| Identical text in another book | 1,061 (1,072 within any book) | Shared front matter. Embedded once (dedup). |
| Chunk not ending at a sentence end | 55,498 | Chunks are fixed-size spans that cut across sentences; a design property, not text loss |
| Running header/footer lines (repeated on ≥ 30% of a book's pages) | 174 lines across books | Kept in the OCR text, marked here |
| Printed page number | read 75,660 · inferred 11,674 · unknown 2,710 | The PDF page index is always exact |
| Chapter mapping (from the coverage registry) | consistent with contents 6 · needs review 69 · contents unreadable 87 | 1,164 chapter starts detected; chapters are not reliable enough to cite without review |

## Separation of machine-eligible and human-reviewed content

- **Human-reviewed NCTB pages: 0.** No human OCR ground truth exists.
- **`verified_eligible`** is a machine gate only. It is neither a human validation nor a serving permission.
- **Imports keep `review_state = unreviewed_ocr`**, and the importer keeps unreviewed OCR invisible to learners, whatever other approval it has.

## What would raise quality (once a basis exists)

- Review mathematics and science formulas and Bangla-digit numbers.
- Re-OCR the Arabic books with a better Arabic model.
- Review the 69 chapter mappings marked "needs review".

The review workflow (`services.ingestion.review`: assign, package, import, adjudicate) already exists.
