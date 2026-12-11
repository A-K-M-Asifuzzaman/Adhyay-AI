# ADR 0004: Textbook ingestion, hybrid retrieval and OpenAI generation

- Date: 2026-11-26 (Asia/Dhaka)
- Status: Accepted. Implemented behind off-by-default settings.
  - No paid request has been made.
  - No NCTB text is served to learners.
- Builds on: [ADR 0003](0003-openai-provider.md).

## Context

Before this change, the AI Teacher had no retrieval and no generation:

- `DemoRetriever` mapped three fixed questions to fixed blocks.
- `DeterministicTutor` returned those blocks verbatim.

The 2026 NCTB textbooks are published for free download on nctb.gov.bd. The class pages link each book to Google Drive and to the government cloud (`drive.egovcloud.gov.bd`). Both pilot PDFs (Class 6 Science, Bangla and English versions) are **image-only scans with no text layer**, so text has to come from OCR.

## Decision

### 1. Ingestion (`services/ingestion/nctb.py`)

All steps are local and free. Data lives outside the repository, in a directory passed as `--data`.

1. **`manifest`**:
   - Read the four official general-secondary class pages (Classes 6, 7, 8 and 9–10).
   - Record, for every row: class, title, version, source page URL, egovcloud URL and Drive URL.
   - Keep each file once. One file can serve both versions.
2. **`fetch`**:
   - Download from egovcloud.
   - Record SHA-256, size, page count and retrieval time.
   - Non-PDF responses are skipped.
   - TLS verification stays on. nctb.gov.bd omits its intermediate certificate, so the system curl completes the chain.
3. **`ocr`**:
   - Render each page at 300 dpi and run Tesseract (`ben+eng` for Bangla-medium files, `eng` for English).
   - Keep the per-page text and Tesseract's mean word confidence.
   - Every OCR'd file is marked `unreviewed_ocr`.
4. **`count`**:
   - Pack paragraphs into chunks of at most 400 tokens.
   - Each chunk keeps its code-point span on its page.
   - Count tokens exactly with `cl100k_base`, the tokenizer of `text-embedding-3-*`.

### 1a. Printed page numbers

Students cite the page number printed on the page, as in "10 no page 2 no math" or "১০ নং পৃষ্ঠার ২ নং অংক". They never cite the PDF index. The two differ: in the 2026 Class 6 books checked so far, printed page = PDF index − 4. Numbers may also be misread or missing.

- **Where the number is:** checked on rendered pages from Science, Mathematics, English For Today, Charupath and others.
  - The number is in the running header: top right on odd pages, top left on even pages, next to the subject.
  - Chapter openers print none.
  - The margin carries a rotated year ("2026"/"২০২৬") and print-form footers ("Science - Class-6, Forma-4"). Neither is a page number.
- **How it is read** (`printed_pages`):
  - Candidates are standalone 1–3 digit numbers, in Bangla or Latin digits, in each page's first and last three OCR lines.
  - Each page takes the PDF-to-printed offset that pages within ±8 agree on (at least 3 votes), falling back to the book's main offset.
  - Every chunk records `printed_page` and `printed_page_status`: `read` when the page's own OCR shows the number, `inferred` when only its neighbours do.
  - Covers and back pages outside the numbered run get none.
- **Routing** (`route_to_page`):
  - A question that cites a page is answered from that printed page only.
  - The block where the cited problem starts comes first. Recognised starts: "7.", "৭।", "(7)", "Example 7", "উদাহরণ ৭".
  - If the page is not in the learner's scope, the tutor abstains instead of guessing.
  - The demo book's printed labels are "D-7" and "D-8", so "page 1" never resolves to PDF page 1.
- **Measured:** the gold set's 5 page-reference cases all route correctly.
- **Limit:** Bangla mathematics OCR scrambles stacked fractions and equations; mean confidence on the Class 6 গণিত page checked was 75.7. Finding the right problem works; *solving* it reliably needs the page image sent to a vision-capable model. That is a paid call, and is costed separately.

### 2. Retrieval (`services/api/retrieval.py`)

- **Ranking:** BM25 plus dense vectors in Qdrant, fused with reciprocal rank fusion (k = 60).
  - BM25 tokenizes Bangla as whole words. Vowel signs are not `\w` in Python.
- **Embedders:** `OpenAIEmbedder` (HTTPS, backend key, usage-capped), or the deterministic `HashEmbedder` for tests and free evaluation.
- **Scope:**
  - The vector search is filtered to the point IDs of the PostgreSQL in-scope blocks.
  - Every hit is mapped back to an in-scope record.
  - A point's ID is derived from its block ID plus a hash of its text, so a stale vector cannot match.
- **Abstention:** retrieval returns nothing unless at least 50% of the question's content words appear in the top 4 passages, or the best dense similarity reaches `min_dense`.
  - `min_dense` must be recalibrated for each embedding model.

### 3. Generation (`services/api/openai_tutor.py`)

- **Request:** the Responses API with a strict JSON schema, `{status, claims[{text, evidence[]}]}`, and `store: false`.
  - Excerpts are labelled `E1…En` and declared to be data, not instructions.
- **Mapping:** claims that cite unknown labels, or no label, fail closed. Cited labels become `Citation`s built from PostgreSQL text.
- **Wording:** generated claims carry the new `support_status: "model_cited"`.

### 4. Verification (`grounding.verify_answer`)

- Every citation must still be the exact verified excerpt.
- A `model_cited` claim passes only if at least half of its content words appear in its cited excerpts.
  - This is a lexical proxy. It rejects unrelated or invented claims, not subtle misreadings.
  - It is marked `ponytail:` in the code.
- Answers are never streamed before verification.
- Live answers are labelled `status: "live"` in the event stream. Replay re-verifies them.

### 5. Spend control

- **Ledger:** a `provider_spend` row per month in PostgreSQL (migration 0004).
- **Reservation:** each paid call first reserves its worst-case cost (estimated input plus the maximum output) under the cap, then settles to the usage OpenAI reports.
  - A failed call keeps its reservation.
  - An exhausted usage cap returns `429 quota_exceeded`.
- **Settings:**
  - Every paid path (`ADHYAY_TUTOR=openai`, `ADHYAY_CLAIM_VERIFIER=hybrid`, `ADHYAY_EMBEDDER=openai`) requires `ADHYAY_OPENAI_API_KEY` and the full live gate (`Settings.live_limits`: activation, an independent review reference and every spending limit). Since RC3 the paid embedder is refused in the app: live answers use the evaluated hash embedder.
  - Models without verified usage metering are refused.
  - A key set without an OpenAI feature is refused.

### 6. Evaluation (`services/ingestion/evaluate.py`, gold set `services/ingestion/eval/c6-science.json`)

- **Gold set:** 15 English and 15 Bangla questions, with gold pages located by lesson headings.
  - The harness refuses to run if a gold page lacks its term.
  - Each book also has 5 off-topic questions.
- **Retrieval metrics:** recall@1/4/10 and MRR for BM25, dense and hybrid.
- **Gate:** abstention on the off-topic questions.
- **Answers:** the share answered, the verifier pass rate, the share of citations on gold pages, and abstention on negatives.
- **Modes:** free and offline only. The tool reads NCTB books without a rights check, so since RC3 it has no paid mode.

## Consequences

- **The serving schema is still demo-sized.**
  - A revision holds at most 10 pages and a 256 KB PDF.
  - Evidence queries stop at 100 blocks.
  - `page_payload` reports `source_kind: synthetic_fixture`.
  - Real NCTB books need PDF object storage and a reviewed import before learners see them. That is the next milestone, not part of this change.
- **The app** ignores `support_status` and `usage`, so the wire change is safe. A visible "AI-generated" label is shown through `limitations` today. A dedicated badge is follow-up UI work.
- **OCR quality** varies. Mean confidence is 88.0 for the Bangla pilot and 94.0 for the English one. Bangla has character-level errors; for example, উদ্ভিদ is OCR'd as উত্ভিদ in places. Text needs review before it is quoted to learners as the textbook.
- **Rights:** NCTB distributes the books free of charge. Rehosting their text in the app, and sending it to OpenAI, still need the owner's rights decision.
