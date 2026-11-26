# NCTB corpus coverage and OpenAI cost report

Prepared 2026-11-27 for the owner's spending decision.

**Nothing paid has run.** No OpenAI request has been made and no credits have been used. All figures below come from local processing:

- **Text:** Tesseract OCR.
- **Tokens:** exact counts with tiktoken `cl100k_base`, the tokenizer of `text-embedding-3-small` and `text-embedding-3-large`.
- **Prices:** OpenAI's standard list prices, read from developers.openai.com/api/docs/pricing on 2026-11-26. Re-check them before any paid run.

Reported OpenAI balance: **$4.81**. This report assumes it has not changed.

Data directory, outside the repository: `/Volumes/ssd(mac)2/Adhyay-Workspace/nctb-data`. It holds the PDFs, OCR output and chunk files. The text-free summaries committed here are `corpus-audit.json`, `corpus-count-o0.json` and `corpus-count-o64.json`.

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
3. For "solve page 10 problem 2", the page image should go to a vision-capable model. That is a separate paid decision, not costed here, because its image-input price was not verified.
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

**Overlap:** on the free baseline (hash embedder), a 64-token overlap changed recall by one or two questions per language, in opposite directions. That is not significant on 15 questions each. Decide it in the paid benchmark below, which tests both settings for about $0.10.

## 7. Embedding cost

| Scenario | `text-embedding-3-small` ($0.02/M) | `text-embedding-3-large` ($0.13/M) | Both |
|---|---|---|---|
| Full corpus, no overlap | $0.4978 | $3.2357 | $3.7335 |
| Full corpus, 64 overlap | $0.5731 | $3.7251 | $4.2982 |
| Full corpus, 64 overlap, without Arabic/Pali | $0.5657 | $3.6770 | $4.2427 |
| **Comparison experiment**: both overlap settings, both models, plus 45 evaluation queries | | | **≈ $0.10** ($0.0543 for the overlap set + $0.0470 for the no-overlap set + $0.0003 for queries) |

Batch pricing for embeddings is not listed on OpenAI's pricing page, so standard prices are assumed.

**Embedding the full corpus with `-large` would use 77% of the $4.81 balance.** Only run it if the comparison shows a clear quality gain over `-small`.

## 8. Question (generation) cost

**Model:** `gpt-5.4-mini` through the Responses API, at $0.75/M input and $4.50/M output.

**Prompt size, measured with `o200k_base`** (the tokenizer of the GPT-5 family) on the gold questions, with top-4 passages:

| Language | Mean prompt tokens | Max prompt tokens |
|---|---|---|
| English | 1,237 | 1,438 |
| Bangla | 539 | 655 |

o200k encodes Bangla far more compactly than cl100k does.

**Per-call assumptions:**

| | Input tokens | Output tokens | Cost per call |
|---|---|---|---|
| Typical | 1,300 | 400 | $0.00278 |
| Worst case | 1,800 | 800 | $0.00495 |

- Worst-case input adds the schema overhead to the largest prompt.
- Worst-case output is the request's `max_output_tokens`. GPT-5 models count reasoning tokens as output, and this ceiling bounds them too.
- The query embedding (about 30 tokens) is negligible.

| Workload | Typical (×1.25 attempts) | Worst case (every question tried 3×) |
|---|---|---|
| 100 development + 30 instructor-demo questions | $0.45 | $1.93 |
| 200 development + 30 instructor-demo questions | $0.80 | $3.42 |
| Gold evaluation, 45 questions once | — | $0.22 |
| *Cheaper alternative, `gpt-5-mini` ($0.25 / $2.00), 230 questions* | *$0.32* | *$1.41* |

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

## 10. Proposed spending plan and cap

**Model choices for your approval:**

- **Embeddings:** `text-embedding-3-small`, unless the benchmark shows `-large` is clearly better.
- **Generation:** `gpt-5.4-mini`, with `gpt-5-mini` as the cheaper fallback.

**Phases:**

| Phase | What runs | Expected | Cap |
|---|---|---|---|
| A. Benchmark | Class 6 Science pilot: both embedding models, both overlap settings, 45 gold queries. Then 45 grounded answers with `gpt-5.4-mini`, scored by the evaluation harness | $0.10 + $0.22 | **$0.40** |
| B. Index | Full corpus without the 4 Arabic/Pali books, `-small` (with or without overlap, per phase A) | $0.50–0.57 | **$0.60** |
| C. Questions | Up to 200 development + 30 demo questions with `gpt-5.4-mini` | ~$0.80 | **$1.50** |
| **Total** | | **≈ $1.70** | **$2.50** |

How the cap works and what it leaves:

- **Enforcement:** `ADHYAY_OPENAI_MONTHLY_CAP_USD=2.50` is enforced in PostgreSQL. Each call reserves its worst-case cost first and is refused when the reservation would pass the cap.
- **Phase B choice:** `-large` would add about $3.10 over `-small` and does not fit inside this cap.
- **Balance:** the plan leaves at least $2.31 of the $4.81 balance unspent.
- **Account-level backstop:** setting a project budget limit in the OpenAI dashboard as well is recommended.

**Your decisions are needed before any paid call:**

1. Approve or adjust the cap and the phases. Phase A can be approved alone.
2. The rights decision: may NCTB textbook text be sent to OpenAI, and later shown in the app (§2)?
3. Whether to add the page-image (vision) path for maths. It is priced separately once approved for investigation.
