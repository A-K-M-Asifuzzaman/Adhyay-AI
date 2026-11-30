# NCTB corpus coverage report

Prepared 2026-11-27 for the owner's spending decision.

No OpenAI request has been made. All figures below come from local processing:

- **Text:** Tesseract OCR.
- **Tokens:** exact counts with tiktoken `cl100k_base`, the tokenizer of `text-embedding-3-small` and `text-embedding-3-large`.


Data directory, outside the repository: `nctb-data/`. It holds the PDFs, OCR output and chunk files. The text-free summaries committed here are `corpus-audit.json`, `corpus-count-o0.json` and `corpus-count-o64.json`.

## 1. Integrity of the 162 PDFs

| Check | Result |
|---|---|
| Files downloaded | **162 / 162**, including the retried Class 7 গার্হস্থ্যবিজ্ঞান (`rCEaBHcm7mx2gUA`, 150 pages, SHA-256 verified) |
| SHA-256 matches the manifest | 162 / 162 |
| PDF header and end-of-file marker present; opens in pypdf | 162 / 162 |
| Page count matches the manifest | 162 / 162 |
| Byte-identical files under different links | None |
| Files with a usable text layer | 1, Classes 9–10 Physics (English, `IFbKj1wuaOQgoSP`). Every other file is image-only |
| Size on disk | 6.7 GB of PDFs, 63 MB of OCR text |

## 2. Source, provenance and usage permission

- **Source:** the official NCTB website. The manifest was read from the four 2026 general-secondary class pages:

  | Class | Page |
  |---|---|
  | 6 | https://nctb.gov.bd/pages/static-pages/695b987ac4774958d7b7040b |
  | 7 | …/695b9aeec4774958d7b70908 |
  | 8 | …/695b9858c4774958d7b703d8 |
  | 9–10 | …/695b99afc4774958d7b70612 |

  These are linked from NCTB's 2026 textbook page. The manifest was retrieved 2026-11-26T17:00:26Z.
- **Download origin:** every file came from the government cloud link printed on those pages (`https://drive.egovcloud.gov.bd/index.php/s/<token>`). The Google Drive mirror link is recorded too.
- **Per-file provenance** in `corpus-audit.json`: class, title, version, source page, egovcloud URL, SHA-256, bytes and pages.
- **Per-chunk provenance:**
  - edition `2026`;
  - file token and source SHA-256;
  - egovcloud URL and source page;
  - class, title and version;
  - PDF page index, plus the printed page number and whether it was read or inferred;
  - a code-point span into the page text, and the page-text SHA-256;
  - OCR confidence;
  - `review_state: unreviewed_ocr`.
- **What the books say about permission:** every imprint page checked states **"[All rights reserved by the Publisher]" / "প্রকাশক কর্তৃক সর্বস্বত্ব সংরক্ষিত"**, where the publisher is NCTB, and **"For free distribution by the Government of the People's Republic of Bangladesh" / "বিনামূল্যে বিতরণের জন্য"**.
- **What the website says:** the NCTB pages read carry no terms of use, licence or copyright notice.
- **Conclusion (not legal advice):**
  - The books are free to download and read.
  - No licence was found to republish their text, serve it inside the app, or send it to a third-party AI service.
  - Local processing for this evaluation has been done. Serving NCTB text to learners, and sending it to OpenAI, need **your decision**, ideally backed by NCTB's or the instructor's written permission.

## 3. Coverage

| | Count |
|---|---|
| Official rows (subject × version) | 198 |
| Subjects across Classes 6, 7, 8 and 9–10 | 99 |
| Subjects with separate Bangla and English editions | 63, giving 126 files |
| Subjects where one file serves both versions (Bangla, Arabic, Sanskrit, Pali, Music and similar) | 36 files |
| **Unique books (files)** | **162** |
| Duplicate editions | None beyond the 36 shared files, which are counted once. All are the 2026 edition |
| **Total pages** | **24,629** |
| OCR succeeded | 162 / 162 files, 24,629 / 24,629 pages; no OCR process failed |
| Pages with no recognisable text | 68 (see below) |
| Pages with mean word confidence below 60 | 614 |

**The 68 pages with no recognisable text** were classified by measuring ink on each rendered page:

| Kind | Pages |
|---|---|
| Truly blank | 10 |
| Front covers (PDF page 1) | 41 |
| Interior pages | 17 |

The interior pages are full-page illustrations or art (Arts & Crafts Class 6 pages 64–66, for example), plus a few dense layouts Tesseract could not segment. They are listed in `corpus-audit.json`.

**Pages by class and version:**

| Class | Bangla-version files | English-version files | Shared files | Pages |
|---|---|---|---|---|
| 6 | 13 | 13 | 9 | 3,613 |
| 7 | 13 | 13 | 9 | 4,009 |
| 8 | 13 | 13 | 9 | 4,555 |
| 9–10 | 24 | 24 | 9 | 12,452 |

**OCR quality by language model:**

| OCR languages | Files | Mean word confidence | Lowest |
|---|---|---|---|
| `eng` (English-version books) | 63 | 93.3 | 83.8 |
| `ben+eng` (Bangla and shared books) | 99 | 85.9 | 51.6 |

The low end is entirely Arabic and Pali:

| Book | Class | Mean confidence | Pages below 60 |
|---|---|---|---|
| আরবি | 9–10 | 53.0 | 244 of 346 |
| পালি | 7 | 51.6 | 109 of 114 |
| সহজ আরবি পাঠ | 8 | 65.6 | 61 of 149 |
| সহজ আরবি পাঠ | 7 | 66.9 | 31 of 78 |

They were read with the Bangla+English model; Arabic script needs Tesseract's `ara` model. **I recommend excluding these four books from any paid embedding** until they are re-OCR'd.

## 4. OCR accuracy audit (manual sample)

Each sample was checked by comparing the rendered page with its OCR text, line by line.

| Sample | Confidence | What is right | What is wrong |
|---|---|---|---|
| Bangla prose, Class 7 বিজ্ঞান, p. ২৬ | 85.5 | Most sentences word-perfect; the book's own typos kept | **One full line dropped** where a figure sits beside the text. Running header and figure label lost. A bold sub-heading garbled ("ভূ PAPA রুপান্তরিত"). Characters swapped: রূ→রু, ণ্ড→ন্ড |
| English prose, Class 8 Science, p. 26 | 90.6 | Text accurate | Noise from the illustration ("es)", "avr:") mixed into lines |
| English math, Classes IX–X, p. 56 | 77.5 | Words and problem text readable | **Exponents destroyed**: 2x² → "2x?", (m+n)⁶ → "(m+n)®". A variable misread (5x → "5a"). **Problem numbers detached** from their problems (printed as a separate list) |
| Bangla math, Class 8 গণিত, p. ৩৬ | 84.6 | Example markers ("উদাহরণ ৫") and units read | **Bangla ৪ read as Latin 8**: "৪০ মিটার" became "80 মিটার", so a wrong area followed. Stacked fractions are unreadable. Words became Latin garbage ("হেক্টরে" → "CIA") |
| Bangla text with Latin digits, Classes 9–10 রসায়ন, p. ৬৫ | 89.8 | Prose and most numbers read | **About 7 of 20 numbers wrong**: 8 → "৪" (four), 32 → "3", 57 → "5?". List letters misread |
| Table, Classes 9–10 Physics, p. 15 | 92.5 | Row structure kept as "label value" lines | **Scientific notation corrupted into plausible wrong values**: 6.022×10²³ → "x 107", 1.38×10⁻²³ → "10°" in one place and "10-3" in another |
| Labelled diagram, Class 6 Science (English), p. 26 | 95.8 | All labels read ("Golgi body", "Mitochondria"…) | Which label points to which part is lost. The drawing itself is not represented |

What this means:

1. **Prose is usable** for retrieval and cited explanation, with review.
2. **Numbers, formulas, tables of constants and diagrams are not trustworthy as OCR text.** Answers that depend on them must not quote OCR numbers as fact.
3. For "solve page 10 problem 2", the page image should go to a vision-capable model. That is a separate decision, not covered here, because its image-input price was not verified.
4. The one native text layer (Physics, English) should be used instead of OCR.

## 5. Chunks with page-accurate citations

- **Chunking:** paragraphs packed up to 400 tokens; oversized paragraphs split on word boundaries. Chunks never cross a page, so each one cites exactly one page.
- **Spans:** each chunk is an exact span of its page's text, verifiable against `page_text_sha256`.
- **Page numbers:** every chunk carries the printed page number students cite (ADR 0004 §1a). Across all 88,267 chunks:

  | How the page number was established | Chunks |
  |---|---|
  | Read from the page itself | 72,963 |
  | Inferred from neighbouring pages | 12,588 |
  | None (covers, front and back matter) | 2,716 |

- **Files:** `nctb-data/chunks-o0.jsonl` (124 MB) and `nctb-data/chunks-o64.jsonl` (133 MB). Not committed, because they contain textbook text.

## 6. Exact billable embedding tokens

Counted with `cl100k_base`, as billed by the `text-embedding-3` models.

| Configuration | Chunks | Billable tokens |
|---|---|---|
| Full corpus, no overlap | 88,267 | **24,890,275** |
| Full corpus, 64-token overlap (+15.1%) | 88,267 | **28,654,420** |
| Full corpus, 64-token overlap, without the 4 Arabic/Pali books | 86,952 | **28,284,510** |
| Comparison set: Class 6 Science, Bangla + English, no overlap | — | 313,310 |
| Comparison set, 64-token overlap | — | 361,997 |

**Where the tokens are:**

| Version | Tokens (no overlap) | Share |
|---|---|---|
| Bangla-version files | 15.8 M | 64% |
| Shared files | 5.0 M | 20% |
| English-version files | 4.0 M | 16% |

`cl100k_base` splits Bangla into about 4.4× more tokens per page than English: about 1,795 against about 404 on the pilot.

**Overlap:** on the local baseline (hash embedder), a 64-token overlap changed recall by one or two questions per language, in opposite directions. That is not significant on 15 questions each. Decide it in the paid benchmark below, which tests both settings for about $0.10.

## 9. Storage and bottlenecks

- **Vectors:**
  - `-small` (1,536 dimensions, float32): 88,267 × 6 KB ≈ **0.54 GB**.
  - `-large` (3,072 dimensions): ≈ **1.08 GB**.
  - Add the chunk text and metadata payload (about 0.13 GB) and the HNSW graph (tens of MB).
  - Qdrant's int8 scalar quantisation would cut vector memory about 4×.
- **Qdrant mode:** the app currently uses `qdrant-client` local mode (in-process). That suits tests and the pilot, not 88k vectors. For the full corpus, run the free Qdrant server locally (Docker) or Qdrant's on-disk storage. No cloud service is needed.
- **The serving database is still demo-sized** (10 pages and 256 KB per book revision). Importing real books needs PDF object storage and a reviewed import. This is the main engineering bottleneck before learners see NCTB content.
- **OCR is done:** 24,629 pages took about 5 hours of wall-clock time on 8–11 CPU threads. Re-running it is unnecessary; only the 4 Arabic/Pali books need a re-run with `ara`.
- **Embedding throughput:** about 28.7 M tokens is roughly 350 requests of 256 chunks each. Wall-clock time depends on the account's rate limit (TPM), which I can't see. Every request is budget-checked first.
- **Quality bottleneck:** OCR numbers, formulas and diagrams (§4). Retrieval will find the right page; correct maths needs the page image.
