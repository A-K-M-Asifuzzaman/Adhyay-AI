# NCTB activation readiness

**Status on 10 December 2026.**
- **What works now:** official NCTB textbooks by link, on the learner's class screen.
- **What is technically ready:** the full ingestion, review, grant, indexing and serving workflow.
- **What is missing:** written permission from the rights holder for any operation on book content.

Nothing below has been transmitted, imported or indexed for serving.

## 1. Corpus coverage

Sources: the registry [`nctb-coverage-2026.json`](nctb-coverage-2026.json), built 4 December 2026, and [the coverage report](NCTB-CORPUS-COVERAGE-REPORT.md).

| | General secondary 6–10 | Dakhil | Technical |
|---|---|---|---|
| Rows in the official 2026 catalogue | 198 | 70 | 123 |
| PDFs held locally and matched to a row (SHA-256, size, page count) | 162 files cover all 198 rows (36 serve both versions) | 0 | 0 |
| Pages | 24,629 | — | — |
| OCR (Tesseract, sequenced per page) | 162 books; 581 pages below confidence 60 | — | — |
| Chunks prepared | 90,044 (65,532 pass the machine quality flag) | — | — |
| Chapter maps consistent with the contents page | 6 books; 69 need review; 87 have no readable contents comparison | — | — |
| Human-validated for learning | 0 | — | — |
| Authorized / visible to learners / indexed for serving | 0 / 0 / 0 | — | — |

## 2. Official source links

- **Catalogue page:** <https://nctb.gov.bd/pages/static-pages/695b98afc4774958d7b7044c>. Every row in the registry keeps the official class page it came from.
- **Shipped in the app (`6dbfd7a`):**
  - Learn → "Your class's official textbooks on nctb.gov.bd" lists the 2026 titles for the learner's class and version.
  - Tapping a title opens the official page in the browser.
  - The API (`GET /v1/nctb/official-books`) serves public catalogue metadata only: title, class, version, subject family and the official page URL.
- **Why no grant is needed:** Adhyay stores, displays and processes no part of these books, so linking needs no content grant.

## 3. Documented source terms

Each entry states what was checked and what was found, as of 9 December 2026.

| Source | What it says |
|---|---|
| The 2026 catalogue page on nctb.gov.bd (fetched, HTTP 200) | **No terms of use, licence or copyright notice for the PDFs.** The footer carries only the national portal's standard accuracy disclaimer and a sitemap link. |
| National portal terms of use, [bangladesh.gov.bd "ব্যবহারের শর্তাবলি"](https://bangladesh.gov.bd/pages/static-pages/69a55ba386514399668e4e70) (page dated 9 May 2015) | Users may print the information shown on the site **without alteration, merging or modification**. Content carrying another organisation's copyright needs that organisation's permission. The page does not mention NCTB, textbooks, processing, indexing or AI. Whether it governs nctb.gov.bd content is **not established**. |
| Imprint pages of the textbooks (rights statement in each PDF) | **Not yet recorded.** Next step: transcribe the imprint page of each pilot book from the local copies into the review packet. |
| Bangladesh Copyright Act 2023: ownership of government works, and any education or private-study exception | **Not verified.** The official text (bdlaws.minlaw.gov.bd) timed out twice. No legal conclusion is drawn here. |

**Reading.** No published document grants, or expressly refuses, the operations Adhyay needs. Printing unaltered pages is the only use the portal terms describe. Processing, indexing, excerpting into answers and sending text to an AI provider are all derived uses. They need the rights holder's written terms.

## 4. Operations: basis and what would resolve each

| Operation | Basis today | Status | Evidence that would resolve it |
|---|---|---|---|
| Link to the official page | Public catalogue; the content stays on the government site | **Live** | — |
| Learner opens their own copy of the PDF on their phone, outside Adhyay | The learner's own use | Not Adhyay's operation | — |
| Inspect catalogue metadata; hash the local files | Public metadata | **Done** (registry) | — |
| Local OCR, chunking, review packets (project team only) | None documented | Pending | NCTB written permission for local processing by named people: purpose, retention and deletion. Recorded with `review grant --use local_processing --audience project_team`. |
| Local embedding and indexing (Qwen3-Embedding, bge reranker, BM25; no data leaves the machine) | None | Pending | The same local-processing grant, stating that derived vectors and indexes may be stored |
| Show pages, excerpts or the PDF to learners | None | Pending | A display grant naming the audience (project team, pilot testers or all learners), full page or excerpt length, attribution, PDF download and offline retention. Recorded with `--use student_display`, `--full-page-display`, `--max-excerpt-chars`, `--pdf-download`. |
| Practice questions, flashcards or explanations written from the books | None | Pending | Terms for derivative materials (often part of the display request) |
| Send passages to OpenAI (generation, claim checks) or to Jev/TypeSafe | None | Pending | A separate third-party AI grant naming each processor (`--processors openai,typesafe`), data classes and retention, plus the owner's spending approval |
| Redistribution or public release | None | Pending | Separate terms per channel |

## 5. Ready workflow once a grant exists

All of the following is built and tested on the self-authored books. Every step checks rights in code, so it is refused until a grant is recorded.

1. **Fetch, OCR and count** (local, free):
   ```
   nctb manifest | fetch | ocr | count --data <outside-repo>
   ```
   This step is already done for 162 books.
2. **Record the grant** with the exact revision, SHA-256, audience, terms and evidence reference:
   ```
   review grant --revision <id> --use local_processing …
   ```
3. **Import**, which is refused without the local-processing grant:
   ```
   importer --data … --token <file> --database-url … --blob-dir …
   ```
   The PDF goes to the content-addressed store. Weak OCR blocks fall back to the page image.
4. **Human review:**
   ```
   review assign | package | import | progress
   ```
   This gives two-person acceptance of pages flagged for numbers, formulas or tables, with adjudication of disagreements. Then `review authorize` sets the technical status.
5. **Serve:**
   - **Settings:**
     - `ADHYAY_RETRIEVAL=multilingual`;
     - `ADHYAY_LOCAL_EMBEDDING_SNAPSHOT` (Qwen3-Embedding-0.6B);
     - `ADHYAY_LOCAL_RERANKER_SNAPSHOT` (bge-reranker-v2-m3);
     - `ADHYAY_LOCAL_ENTAILMENT_SNAPSHOT` (mDeBERTa).
   - **Indexing:** the versioned index is built locally on first use, per revision, and never leaves the server.
   - **Rights at serving time:** checked on every request. Revocation (`review revoke`) or expiry removes the book from answers, replays and offline packs at the next request, and `review purge` deletes it.
6. **Question bank:** the same tooling as the self-authored bank. Every answer is checked against its page, and drafts stay hidden until reviewed.

**Recommended pilot:** 2 to 4 books chosen by the owner. Prefer books whose registry rows show few OCR pages below confidence 60 and a chapter map consistent with the contents page. Only 6 books meet the second condition today.

## 6. Independent paths that need no NCTB grant

| Path | Feasible? | Notes |
|---|---|---|
| Official-source linking | **Yes, live** | Section 2 |
| Learner-provided PDF, processed **only on the phone** | Technically possible, **not built** | The learner picks their own copy. On-device text extraction and search need no server copy. But Adhyay would still create derived data (an index on the phone), and answering from it means the AI Teacher on the server would see excerpts. Treat that as needing the same terms, or keep it strictly on-device with extractive search only. Recommend deciding after NCTB replies. |
| Learner-provided PDF uploaded to the server | **No** | This is server-side processing of a copy: the same restrictions apply. |
| Photo of a textbook question (already live) | Yes, with consent | The learner's own photo of one question is read locally by server OCR and not stored. It is the learner's content, not an import of the book. |

## 7. Next action for the owner

Send the [draft permission request](NCTB-PERMISSION-MATRIX.md#draft-request-for-instructor-or-department-review), with the pilot titles and SHA-256 values from the registry, through the instructor or department. When a signed reply arrives, record each granted use with `review grant` and run steps 3 to 5 for the pilot books. The signed reply itself stays outside Git.
