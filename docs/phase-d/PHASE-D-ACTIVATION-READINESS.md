# RAG pilot activation readiness

> Rights are now recorded as conditional grants, and the rights commands in this report's checklist have changed. Use `PHASE-D-R1-RIGHTS-CONDITIONS-REPORT.md` and `PERMISSION-RESPONSE-GUIDE.md` for the current ones.

Date: 2026-11-28. This report covers what must be true before the AI Teacher can use NCTB textbooks: the three-book pilot, the human review operations, the full RAG pipeline (rehearsed end to end on self-authored books), rights enforcement, costs, and the exact activation steps.

No NCTB text, OCR output or page image was sent anywhere, no NCTB content was processed further, and no OpenAI call was made. Network reads were limited to public pages: OpenAI's pricing page and NCTB's officers directory. Every pipeline check used self-authored books and mocked OpenAI endpoints.

Files in this folder:

| File | For |
|---|---|
| `PHASE-D-ACTIVATION-READINESS.md` | this report |
| `REVIEWER-GUIDE.md` | reviewers: page review, maths and science rules, the two-person rule, reference transcription |
| `NCTB-PERMISSION-LETTER.md` | supervisor review and signature; placeholders, addresses, reply form |
| `reference-sample-plan.json` | the 100 pages to transcribe (book identity and labels only, no text) |

## A. Current Git state

| | |
|---|---|
| Repository visibility | **PRIVATE** (checked with `gh repo view`) |
| `origin/dev` and local `dev` | `2150c28`, unchanged |
| Phase C branch | `feature/phase-c-corpus` at `db8a072` (7 commits over `dev`), preserved |
| This work | `feature/phase-d-prep`, branched from `db8a072`, local only |
| Pushes, merges, history rewrites, deployments | none |

Commits on `feature/phase-d-prep`:

| Commit | Change |
|---|---|
| `b207ca5` | feat: enforce local-processing and third-party rights in every NCTB tool |
| `9afed33` | test: rehearse the full pilot path on self-authored books |
| `cc44e2c` | feat(ingestion): two-person review of flagged pages, review sheets and reference transcriptions |
| (this commit) | docs: activation readiness, reviewer guide and permission letter for signature |

The Phase C figures were re-checked against the files on disk: 90,044 chunks and 25,462,744 tokens, of which 65,532 chunks and 18,243,003 tokens are verified-eligible; 162 of 162 PDFs verified; 24,629 pages; 0 lineage problems. Mapping: 69 books need review, 87 have no problem found but their contents page was unread, and 6 are consistent with contents.

## B. Pilot-book metadata

Proposed pilot: three Bangla-version books, chosen for range: general science, mathematics, and chemistry with English formulas. All figures come from metadata and existing reports; nothing was re-read.

| | Class 8 Science | Class 6 Mathematics | Class 9–10 Chemistry |
|---|---|---|---|
| Title | বিজ্ঞান | গণিত | রসায়ন |
| Token | `0bOss47EGDKxsPp` | `8DLCm943XS8vu3L` | `sDHVsdQgt7dVQzO` |
| Medium, edition | Bangla, 2026 | Bangla, 2026 | Bangla, 2026 |
| PDF pages / size | 162 / 43.2 MB | 161 / 36.1 MB | 310 / 102.9 MB |
| Source integrity | verified | verified | verified |
| Stored OCR | `ben` | `ben` | `ben+eng` |
| Chapters detected | 13 (numbers 1, 2, 3, 5, … 11, 11, 13, 14) | 8 (1–8) | 12 (1–12) |
| Mapping state | **needs review**: chapter 4 missing, 11 repeated | no problem found; contents page unread | no problem found; contents page unread |
| Printed numbers read / inferred | 138 / 18 | 138 / 17 | 277 / 27 |
| Pages pending review from original OCR (confidence < 60) | 0 | 1 | 0 |
| Chunks | 1,026 | 721 | 1,665 |
| Verified-eligible chunks (machine) | 760 (74%) | 112 (16%) | 736 (44%) |
| Embedding tokens, all chunks | 296,024 | 211,834 | 484,686 |
| Embedding tokens, eligible chunks | 213,328 | 25,425 | 201,001 |
| Main OCR risks (chunks flagged) | Latin digit in a Bangla-digit book 256, mixed digit scripts 173, tables 25 | numbers awaiting review 592, Latin digits 412, mixed digit scripts 333, tables 248, decimal read as danda 105 | numbers awaiting review 672, Latin noise in Bangla 505, mixed digit scripts 239, equations 110, lost subscripts 66 |
| Pages with a flagged chunk (need two reviewers) | 115 of 162 | 158 of 161 | 297 of 310 |
| Page reviews needed to validate | about 277 | about 319 | about 607 |
| Authorisation needed | A to import and review; B to embed and answer with OpenAI; C to show; D only for PDF and offline download | same | same |

Totals: 633 pages, 3,412 chunks, 992,544 tokens (439,754 eligible), and about 1,200 page reviews.

**Suggested order:** Class 8 Science first, since it needs the fewest reviews and has the most eligible text. Then Chemistry, then Mathematics: in Mathematics, 84% of chunks wait for a person, so most answers would point to the page rather than quote it.

## C. Permissions status

| Use | Every NCTB book | Enforced where |
|---|---|---|
| A. Local processing | **pending** | `nctb ocr` and `nctb chunk` refuse without `--local-processing-evidence`; the importer refuses without `--reviewer` and evidence, and records the right with an audit row; review packages, review sheets, local indexing of NCTB chunks and reference scoring refuse without the recorded right |
| B. Sending to OpenAI | **pending** | AI Teacher turns are refused (403) before retrieval if the tutor **or the embedder** is external; the indexer's OpenAI embedder needs the rights database and sends only chunks of books with B |
| C. Display to students | **pending** | every learner route requires `approved`, `technically_validated` and C (catalogue, chapters, sections, pages, citations, tutor, practice, progress) |
| D. Redistribution | **pending** | PDF download and offline pack additionally require D |

No right was changed in this phase. Rights change only through `review authorize`, which requires a named person and written evidence and keeps an audit row.

**Gap fixed in this phase:** with `ADHYAY_EMBEDDER=openai`, the AI Teacher embedded a book's passages through OpenAI on demand. The turn check looked only at the answering model, so a book cleared for display but not for B could have had its text sent. A turn now counts the embedder as third-party processing too (test `test_an_external_embedder_counts_as_sending_text_to_a_third_party`).

**Permission request:** the letter for supervisor review and signature is in `NCTB-PERMISSION-LETTER.md`. It asks about A–D separately, offers the three-book pilot, and includes a reply form. The addresses were re-read today from https://nctb.gov.bd/pages/officers and are unchanged: Chairman, Member (Textbook), Chief Editor (acting). The placeholders still open are the date, student name, ID, department, university, phone and email, the supervisor's name, designation and email, and optionally the team members. The directory shows no postal address. **Nothing has been sent.**

When a reply arrives, record each granted use per book with `review authorize`, quoting the reply. Conditions that need code (an expiry date, an excerpt-length limit, attribution wording in the app) must be implemented before the matching use is enabled. Today the code records conditions as evidence text only.

## D. Human-review readiness

Ready, and validated on self-authored books; **no NCTB page has been reviewed**, and no reviewer name, transcription or approval was created. Test fixtures use role labels such as "test reviewer", never names.

| Piece | Status |
|---|---|
| Review package (page image, stored text, flags, formula lines, identity, chapter, printed page, decision fields) | built in Phase C; now needs right A |
| Review sheet (CSV, no textbook text; corrections in separate text files) | **new**, round-trip tested |
| Import of decisions, refused if the page text changed since export | tested |
| **Two-person rule**: flagged pages need accepts from two different people; a correction or exclusion starts over | **new**, enforced at validation and tested |
| Audit trail (append-only `source_reviews`, every decision and rights change) | tested |
| Deletion (`review purge`): revision, pages, blocks, reviews, tutor and practice records quoting it, PDF, vectors, with a receipt | **new**, tested |
| Reference sample plan: 100 pages, stratified by subject, class, version and content type, from metadata only | **new**: `reference-sample-plan.json` |
| Ground-truth sheets: two independent transcriptions per page, adjudication by a third person on any digit or >1% difference | **new**, `services/ingestion/groundtruth.py`, tested |
| Scoring stored OCR against settled transcriptions (CER, WER, digit errors by subject) | **new**, needs right A |
| Reviewer instructions, maths, science, digit and formula rules, mapping review, acceptance criteria | `REVIEWER-GUIDE.md` |

The reference plan holds 20 mathematics, 12 humanities, 10 science, 10 language, 8 each of physics, chemistry, biology and Arabic, 6 Pali, 6 accounting and 4 Sanskrit pages. By content type: 29 prose, 26 diagram, 25 table, 20 formula. By class: 41 Class 6, 23 Class 7, 6 Class 8 and 30 Class 9–10. Class 8 is thin because it comes from the Phase C sample; add Class 8 pages if the reviewers have time.

A finished reference sample measures OCR accuracy. It does not validate any book: validation still needs every page accepted.

## E. Source quality limitations

From Phase C, unchanged:

- There is no human ground truth, so true OCR accuracy is unknown.
- Only 12% of mathematics and 38% of chemistry chunks are machine-eligible.
- Arabic is 0% eligible.
- The Class 7 Pali scan is 72 ppi.
- 69 books need mapping review.

New, from the rehearsal on clean self-authored pages rendered at 150 dpi and read at 300 dpi:

- Tesseract read **বাষ্প as বাম্প** (ষ্প → ম্প). A question using the correct word (বাষ্পীভবন) found no evidence, and the tutor said so instead of guessing; the model was not called. Ligature errors of this kind lower Bangla recall even on perfect scans, and only page corrections fix them.
- A page number printed alone, small or far from the text, was not read at all. Running headers ("Science 1", "বিজ্ঞান ১") were read. NCTB books use running headers, which is why 82.8% of their printed numbers were read.

## F. Indexing and retrieval implementation

The pilot path, rehearsed end to end (`services/api/tests/test_pilot_rehearsal.py`) on two self-authored books, English and Bangla:

| Step | Component | Verified in the rehearsal |
|---|---|---|
| Document | PDF rendered from self-authored pages, with running headers | – |
| Extraction | `nctb.ocr_page` (Tesseract, 300 dpi, `eng` / `ben`) | real OCR |
| Chunking and quality gate | `import_book` → page-bounded blocks; flagged blocks stored as `pdf_fallback` | imported as an official book: rights pending |
| Rights gate | `student_visible`, `may_send_to_ai` | unreviewed book: 404, **0 requests to OpenAI** |
| Review | package with page images → decisions → `authorize` | package refused before right A; then 4 of 4 pages accepted |
| Embedding adapter | `OpenAIEmbedder` (batches of 256, each charged to the ledger before sending) over a mocked transport | vectors from the deterministic hash embedder |
| Vector store | Qdrant collection per model, point ID = block ID + text hash, payload carries the revision | `count(revision)` > 0 |
| Lexical | BM25 with Bangla stems and Banglish expansion | – |
| Hybrid | RRF of BM25 and dense, coverage and similarity floors, page-reference routing | English, Bangla and Banglish questions answered from the right page |
| Evidence gate | untrusted OCR blocks never quoted | – |
| Answer adapter | `OpenAITutor` (Responses API, `store: false`, strict JSON schema) over a mocked transport | every request had `store: false` |
| Citation verification | `verify_answer` | every citation `verified_excerpt`, of the right revision and printed page (1, 1 and 2) |
| Idempotency | already-embedded passages are skipped | a repeated question sent only the query embedding (1 input) |
| Ledger | `Budget` reserves worst case, settles actual, rounds each call up to $0.000001 | ledger total = exact sum of provider usage |
| Unsupported question | abstention before generation | `not_found`, **0 model calls** |
| Revocation (B) | `authorize third_party_ai=denied` | 403, **0 new requests** |
| Revocation (C) | `authorize student_display=denied` | 404 |
| Deletion | `review purge` | revision, its tutor sessions (at least 3) and PDF gone; **0 vectors remain**; the other book's vectors untouched |

For the corpus-scale indexer (`services/ingestion/index.py`), Phase C verified resumable, idempotent, payload-refreshing and prune runs on 6,000 real chunks and on the full 90,044-chunk local index (0 missing, 0 stale, 0 orphans). That index was built under Phase C's processing. As of this phase, the indexer refuses NCTB chunks without the rights database: even `--verify` on the existing index now waits for right A.

## G. Citation verification

Every answer is verified against PostgreSQL before it reaches the learner:

- Every cited excerpt must exist in the session's revision and scope.
- Every claim must be supported by its excerpts (word overlap); numbers in a claim must appear in the excerpts.
- Printed page labels come from the stored page, never from the model.
- A page reference in the question ("page 12 problem 3") is routed to the printed page, never the PDF index.
- Replays re-verify the stored answer.

Tests: `test_rag.py`, `test_grounding.py`, `test_numeric.py`, `test_real_books.py` (an answer citing printed page 12), and the rehearsal (citations checked per language, revision and page).

## H. Security and rights-gate tests

| Check | Test |
|---|---|
| A book missing any of approval, validation or display is unreachable on all 10 learner routes | `test_a_book_without_every_clearance_is_unreachable_everywhere` (4 cases) |
| Display without redistribution: only the PDF and offline pack refuse | `test_display_without_redistribution_keeps_the_pdf_and_offline_pack_on_the_server` |
| External tutor refused without B, no call made | `test_an_external_ai_provider_is_refused_without_a_third_party_ai_grant` |
| **External embedder** refused without B, no call made | `test_an_external_embedder_counts_as_sending_text_to_a_third_party` |
| OCR, chunk and import refuse without written local-processing evidence | `test_nctb_tools_refuse_new_processing_without_written_permission` (3 cases) |
| NCTB chunks never indexed without the rights database | `test_nctb_chunks_are_never_indexed_without_the_rights_database` |
| The OpenAI embedder only receives authorised books' chunks | `test_only_authorised_books_reach_an_external_embedder` |
| Review package and sheet refuse without right A | `test_a_review_package_round_trips…`, `test_a_review_sheet_round_trips…` |
| Two-person rule, disagreement restart | `test_flagged_pages_need_a_second_independent_reviewer` |
| Ledger refuses before sending, past the cap | `test_budget_refusal_happens_before_any_request`, `test_exhausted_budget_is_a_retryable_quota_error` |
| Revocation and deletion | rehearsal steps 7–9 |

## I. Pilot and full-index API cost estimates

Prices were re-read today from OpenAI's official pricing page (https://developers.openai.com/api/docs/pricing). They are unchanged and match `services/api/openai_tutor.py`. The page lists no Batch price for embeddings, and none of its dated promotions or changes affect the models below.

| Model | Input | Output |
|---|---|---|
| text-embedding-3-small | $0.02 / 1 M tokens | – |
| text-embedding-3-large | $0.13 / 1 M tokens | – |
| gpt-5.4-mini (AI Teacher) | $0.75 / 1 M tokens | $4.50 / 1 M tokens |

**Embeddings** (exact cl100k token counts):

| Scope | Tokens | 3-small | 3-large |
|---|---|---|---|
| Pilot, all chunks (recommended: flagged chunks must stay findable) | 992,544 | $0.0199 | $0.1290 |
| Pilot, eligible chunks only | 439,754 | $0.0088 | $0.0572 |
| Full corpus, eligible chunks | 18,243,003 | $0.3649 | $2.3716 |
| Full corpus, all chunks | 25,462,744 | $0.5093 | $3.3102 |
| Full corpus, all chunks, one complete retry | 50,925,488 | $1.0185 | $6.6203 |

**Queries and answers:**

| Item | Basis | Cost |
|---|---|---|
| Query embedding | about 60 cl100k tokens per question (Bangla takes more tokens than English) | $0.0000012 each; 1,000 questions $0.0012 (3-small) |
| AI Teacher answer, measured | Phase B2 live run: 30 calls, 11,241 input and 3,384 output tokens, $0.023668 | $0.00079 per answer (short demo excerpts) |
| AI Teacher answer, NCTB estimate | 4 excerpts of up to 400 tokens, about 1,600 input and 150 output tokens | about $0.0019 per answer |
| AI Teacher answer, worst case reserved | 2,000 input, 800 output (the reservation cap) | $0.0051 per answer |
| Controlled pilot evaluation | 150 questions, of which 120 reach the model (unsupported ones are refused free) | expected $0.23; worst case $0.61 |
| Contingency | embeddings ×2 (one full retry); answers +25% | included below |

**Proposed caps**, each a separate owner approval:

| Cap | Covers | Amount |
|---|---|---|
| Pilot | 3-small pilot embedding with one retry ($0.04), an optional 3-large comparison on the pilot ($0.13), query embeddings ($0.01), 120 answers worst case plus 25% ($0.77) | **$1.00** |
| Full index | 3-small, all chunks, one retry ($1.02) plus headroom | **$1.50** |
| Full index with 3-large (only if the pilot shows it helps) | all chunks with one retry | $7.00 |

The reported $19.51 balance is not an approval, and none of these caps is approved.

**Cost-accounting checks**

- The ledger reserves each call's worst case before sending, and settles actual usage.
- Per embedding batch, provider `prompt_tokens` must equal the local cl100k count; the run stops if any batch differs by more than 1%.
- After the run, the ledger total must equal the sum of batch costs, and must be reconciled with OpenAI's usage dashboard by the owner.
- Stop if the average cost per answer exceeds twice the estimate.

**Evaluation plan for the pilot**

- **Questions:** about 50 per pilot book, written by a reviewer from accepted pages. 30 supported, each with its expected printed page; 10 unsupported or off-topic; 10 Banglish or mixed-script. Frozen and hashed before any paid run, as in the B2 and B3 sets (`services/ingestion/evaluate.py`).
- **Retrieval metrics:** recall@4 for the expected page, MRR, and refusal rate on unsupported questions (must be 100%). Compare against the free hash embedder on the same questions.
- **Citation metrics:** share of citations `verified_excerpt` (must be 100%), and printed page correct (must be 100%).
- **Groundedness:** every claim verified; a reviewer rates each answer correct, partial or wrong, and checks every number against the page.
- **Stopping criteria:** stop at once on any invalid citation; any unsupported question answered; any request carrying a book without right B; the ledger reaching the cap; provider errors above 5%; or retrieval no better than the hash baseline.

## J. Test results

| Suite | Result | Exit code |
|---|---|---|
| Backend (`pytest`, fresh PostgreSQL database, all migrations) | **493 passed** (482 at the Phase C baseline, 11 new) | 0 |
| Flutter (`flutter test`) | **338 passed, 3 skipped** (the opt-in tests, unchanged) | 0 |
| `ruff check`, `ruff format --check services` | clean | 0 |

The self-authored demo, Practice Arena, authentication, offline reading, citation verification, the spend ledger and the Jamdani UI are unchanged; their tests pass.

## K. Outstanding external decisions

| Decision | Who | Blocks |
|---|---|---|
| Approve sending the NCTB letter, fill in placeholders | owner | everything below |
| Review and sign the endorsement | supervisor | sending |
| NCTB's written answer on A, B, C and D (or the pilot) | NCTB | any NCTB processing, embedding, display or download |
| Confirm OpenAI's current API data-use and retention terms | owner | use B |
| Approve the pilot cap ($1.00) and later the full-index cap ($1.50) | owner | any paid call |
| Name the reviewers and transcribers (real people, at least three for adjudication) | owner and supervisor | validation, reference sample |
| Decide whether the pilot may show answers to test users, or only to reviewers | owner | use C during the pilot |

## L. Exact activation checklist

Each step only after the previous one; any failure stops the sequence.

1. Owner approves the letter; placeholders filled; supervisor signs; contacts re-checked; letter sent; copy kept.
2. NCTB replies. For each permitted book and use, record it: `review authorize --revision … --reviewer "<owner>" --evidence "<NCTB reply, date, reference>" --local-processing granted` (and later the others). Implement any condition that needs code before enabling its use.
3. With A granted, import the pilot books: `importer --token … --reviewer "<owner>" --local-processing-evidence "<reply reference>"` (it records A with an audit row).
4. Review. Generate packages or sheets, do the page review with the two-person rule (`REVIEWER-GUIDE.md`), and import the decisions. Corrected pages go into a new revision, which is reviewed again. Then `review authorize --technical-status technically_validated`. The command refuses while any page is unaccepted.
5. In parallel, do the 100-page reference sample: issue the sheets, transcribe, check and adjudicate, then `groundtruth score`. Record the measured CER, WER and digit error rates.
6. Write and freeze the pilot evaluation questions from accepted pages.
7. Owner approves the pilot cap and confirms OpenAI's data terms. Record B per pilot book.
8. Index the pilot: `index --chunks <pilot chunks> --embedder openai --database-url … --ledger-url … --cap-usd 1.00`, then `--verify` (must exit 0). Reconcile batch tokens with the ledger.
9. Run the evaluation: hash baseline first, then OpenAI, under the cap. Apply the stopping criteria. A reviewer rates the answers.
10. Only if every criterion holds, and C is granted: set `approved` for the pilot books, and serve with `ADHYAY_EMBEDDER=openai` and `ADHYAY_TUTOR=openai` under the cap.
11. Report the pilot to NCTB as promised. Ask about the full corpus.
12. Full index: one authorised batch at a time, under the full-index cap, each batch verified.

## M. Recommended next implementation step

While permission is pending, the most useful engineering step is to **enforce permission conditions in code**:

- an expiry date per right, checked by `student_visible` and `may_send_to_ai`, so a time-limited grant switches itself off;
- an optional excerpt-length limit applied when citations are shown.

NCTB is likely to attach conditions of this kind, and step 2 cannot finish until they are enforced. After NCTB's reply, the next step is step 3: import Class 8 Science and start its review.

## Final verdict

`PHASE_D_INFRASTRUCTURE_READY_PENDING_AUTHORIZATION`

The whole pilot path, from scan to verified answer, revocation and deletion, works and is tested on self-authored books with mocked OpenAI endpoints. Rights are enforced in every tool and route, including the external-embedder path fixed in this phase. Review operations, the reference sample plan, cost estimates and the signature-ready letter are prepared. No NCTB book holds any of the four rights, no NCTB page has been reviewed, and no paid call is approved, so every restricted operation stays disabled.
