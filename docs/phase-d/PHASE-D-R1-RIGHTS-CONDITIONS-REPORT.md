# Rights conditions and review operations

Date: 2026-11-28. This report covers the conditional rights engine, where it is enforced, expiry and revocation, excerpt and attribution controls, the review workflow and its workload, the self-authored rehearsal, test results, and what is needed before NCTB books can be activated.

All work used self-authored books and test fixtures. No NCTB book was enabled, no NCTB content was processed further or sent anywhere, and no OpenAI call was made. Every grant in the tests names a test rights holder and test evidence; none represents a real permission.

Companion documents:

| File | For |
|---|---|
| `PERMISSION-RESPONSE-GUIDE.md` | owner: sending checklist, contact checklist, response record, conditions-to-database mapping, partial answers, what cannot be recalled |
| `NCTB-PERMISSION-LETTER.md` | supervisor review and signature; the reply form now asks for each enforceable condition |
| `REVIEWER-GUIDE.md` | reviewers: updated for assignments, votes, disputes and adjudication |

## A. Starting and ending commits

| | |
|---|---|
| Start | `330a624` on `feature/phase-d-prep` (clean worktree; the Phase C commits are its ancestors; `dev` = `origin/dev` = `2150c28`) |
| Branch | `feature/phase-d-r1`, local only |
| Repository | **PRIVATE** (checked with `gh repo view`) |

| Commit | Change |
|---|---|
| `b6f892e` | feat: conditional source rights enforced across the API and every NCTB tool |
| `a0df0b8` | test: rights conditions and a scoped-permission rehearsal on self-authored books |
| `2946322` | feat(ingestion): revoking a processing grant can delete its vectors |
| (this commit) | docs: rights conditions report, permission response guide, updated letter and reviewer guide |


## B. Conditional rights schema

The four status columns on `source_revisions` were replaced by grant records (`services/api/rights.py`, migration `0009`).

**`source_grants`**: one row permits **one use** of **one exact file**.

| Field | Meaning | Rule |
|---|---|---|
| `use` | `local_processing`, `third_party_ai`, `student_display` or `redistribution` | one use per row; one use never implies another |
| `book_id` + `source_sha256` | the exact file | a new edition (another SHA-256) has no grants; no wildcard exists |
| `rights_holder`, `evidence_reference` | who granted it, and the written reply | both required |
| `effective_from`, `expires_at` | the window | time zone required; the end is exclusive; it must end after it starts |
| `revoked_at`, `revoked_by`, `revocation_reason` | revocation | all three, or none |
| `audience` | `project_team` ⊂ `pilot_testers` ⊂ `all_learners` | a grant covers its audience and every narrower one |
| `max_excerpt_chars` | longest total quotation per response | display grants only |
| `full_page_display` | whole pages, sections and offline packs may be shown | display grants only; default off |
| `attribution` | wording shown with every excerpt | display grants only |
| `processors` | permitted third parties, for example `["openai"]` | required for, and only for, `third_party_ai` |
| `pdf_download` | the full PDF may be downloaded | redistribution grants only; default off |
| `restrictions` | other conditions, recorded as text | not enforced: see `PERMISSION-RESPONSE-GUIDE.md` §5 |
| `recorded_by`, `recorded_at` | who entered it | required |

**Decision rule.** A use is allowed when **exactly one** grant for that use and file is active now, and it covers the request's audience and processor. Everything else is denied:

- no grant;
- a grant that starts in the future, has expired or is revoked;
- the wrong audience or processor;
- another edition of the file;
- two active grants at once, which is ambiguous.

`review grant` refuses incomplete or overlapping grants. A renewal may start exactly when the old grant ends.

**Permanence.** A database trigger refuses any `UPDATE` or `DELETE` on `source_grants` and `source_reviews`. The only exceptions are adding a revocation to a grant, and a deletion request carried out by `review purge` under `SET LOCAL adhyay.purge = 'on'`.

**Deployment audience.** `ADHYAY_AUDIENCE` sets it. Unset means `all_learners`, so only grants for all learners apply.

**Migration 0009** turned the three self-authored demo books' old granted columns into four grants each, with no end date. On a copy of the demo database: 12 grants. On a copy of the local-book database: 0 grants for its 2 imported NCTB books. The migration refuses to run if an official book had a granted column, because it will not invent evidence. Downgrade and re-upgrade both pass.

## C. Permission enforcement coverage

| Operation | Rights required | Where |
|---|---|---|
| OCR (`nctb ocr`) | A, per file (manifest SHA-256) | `nctb.main`: needs `--database-url`; processes only granted files |
| Chunk generation (`nctb chunk`) | A, per file | same; writes `chunks-o0-authorised.jsonl` and never overwrites the full file |
| Import | A for the exact PDF, checked before the PDF is stored | `import_book` |
| Review package and sheet | A | `review.require_local` |
| Reference scoring | A, per page's book | `groundtruth score` (needs `--database-url`) |
| Local indexing and index rebuild | A, per (book, file) | `index.select_chunks`; NCTB chunks are refused without the rights database, even for `--verify` |
| Paid embedding | B with processor `openai`, **re-checked before every batch** | `index.index` (`withdrawn_during_run`) |
| Catalogue (subjects, books) | approved + validated + C (audience) | `reader.visible_revisions` |
| Chapters | same | `reader.revision` |
| Sections, page text, page image link | same + whole-page permission | `reader.require_full_pages` |
| Citation endpoint | C; refused if the quote exceeds the excerpt limit; carries attribution | `reader.get_citation` |
| Offline pack | C with whole pages + D | `rights.may_offline` |
| PDF download | offline conditions + `pdf_download` | `rights.may_download_pdf` |
| Tutor session creation, including idempotent replays | C | `tutor.create_session` (checked before replay) |
| Tutor turn: retrieval | C + A | `tutor.create_turn` (`may_retrieve`) |
| Tutor turn: external model or embedder | B naming each external component's processor | `tutor.create_turn` |
| Tutor turn after generation | A, B, C re-read from the database | `authorised(fresh=True)`: answer discarded, 403 |
| Stored answers (event replay) | C now, with current excerpt limit and attribution | `tutor.read_events` |
| Practice and progress | C (via scope and chapter checks) | `practice`, `progress` |
| Citation verification inside answers | C | `grounding.in_scope` |

**Per-book isolation.** Granting one book never opens another: grants match on book and file. Test: `test_one_book_approved_never_opens_another`.

## D. Expiration and revocation behaviour

- **Evaluated on every request**, against the current time. A grant expires at `expires_at` exactly (tested at the boundary), and revocation takes effect at `revoked_at`.
- **In-flight requests.** A turn checks its grants before work starts and again from the database after generation. A revocation landing in between discards the answer: 403, nothing stored. This test found a real bug. The fresh check re-queried the grants but got back objects already loaded in the same session, with their old values. It now forces a reload (`populate_existing`).
- **Caches.** Grant lookups are cached per request only. Stored tutor answers are re-checked and re-limited on every replay. Idempotent session and turn replays re-check before returning. Vectors of a revoked book are never searched, since retrieval is limited to the requesting book's visible passages, and `review revoke --qdrant-path` deletes them.
- **Paid embedding runs** re-check before each batch, so a grant withdrawn mid-run stops that book's text being sent (tested).
- **Recovery.** A renewed grant restores the use from its start date (tested).
- **Device copies and third parties.** Some copies cannot be recalled: text already sent to OpenAI (retained under OpenAI's API terms); offline packs and PDFs already saved on phones; what students have read. Documented in `PERMISSION-RESPONSE-GUIDE.md` §6, with the advice to grant D only to a small pilot audience.

## E. Excerpt and attribution controls

- **The limit covers the whole response.** It is the sum of all citation quotes, not each chunk alone. A verbatim claim is verified equal to its quote and counted once; generated wording is not counted.
- **Answers keep whole claims, in order, while they fit.** A quote is never cut, because it would no longer match its page.
- **What the learner sees when content is cut.** The answer is marked `partial` and its limitations say so, pointing to the page. If nothing fits, the answer carries no quotation and points to the page; the app already shows this as an abstention.
- **Stored answers follow the grant in force now.** The stored answer stays the full verified one, and every replay applies the current limit and attribution.
- **Whole pages** (page text, sections, offline packs) need `full_page_display`. Without it, learners see only limited excerpts.
- **Citation endpoint**: a quote over the limit returns 404.
- **Attribution** goes with every excerpt that leaves the server:
  - the `attribution` field on citations, pages and sections (new optional schema fields; OpenAPI regenerated);
  - offline-pack pages and citations;
  - the tutor answer's `limitations` list, which the app already displays.

  The app's other screens do not yet render the new field. Self-authored books have no attribution, so the demo is unchanged.

## F. Human-review workflow readiness

Built and tested on self-authored books. **No NCTB page has been reviewed, and no reviewer name or decision was created.** Tests use role labels such as "test reviewer A".

| Need | Implementation | Test |
|---|---|---|
| Review assignment | `review assign`: a first reviewer for every page; a different second reviewer for every flagged page; by stage or chapter | `test_assigned_two_person_review_with_adjudication_and_chapter_progress` |
| Independent submissions | only assigned people may vote on an assigned page, in their role; each vote names its reviewer, role and the text hash seen | same |
| Two reviewers for maths and science content | flagged pages need accepts from two different people | same, plus `test_flagged_pages_need_a_second_independent_reviewer` |
| Disagreement and third-reviewer adjudication | disagreeing votes make a page **disputed**; `review adjudicator` assigns only a third person, only on a disputed page; their vote settles it | same, plus `test_an_adjudicator_never_replaces_the_second_reviewer` |
| Corrections and provenance | full corrected text, reviewer, role, time and page-text hash in `source_reviews`; applied only by importing a new revision | same |
| Page approval | accepted = votes agree (two people if flagged) or an adjudicator ruled | `review.page_state` unit tests |
| Chapter progress | `review progress`: per-chapter counts of accepted, second check, disputed, corrected and unreviewed pages | same |
| Book validation | `technically_validated` only when every page is accepted; chapter progress never approves a chapter | `test_validation_needs_a_person_to_accept_every_page` |
| Immutable audit history | trigger-protected `source_reviews` and `source_grants` | `test_grants_and_review_records_are_permanent` |

Chapter-level activation was **not** introduced. Validation, and so display, stays per book. Chapter progress is for planning.

## G. Pilot review workload

From metadata only: chapter starts from the mapping report, and flagged pages from the quality flags in the existing chunk file. Hours rest on planning assumptions, **not measurements**: 4 minutes per plain page, 8 minutes per flagged page per reviewer, adjudication on 10% of flagged pages at 10 minutes each. The calibration stage below replaces them with measured times.

| Book | Pages | Flagged | Page reviews | Expected adjudications | Reviewer hours (estimate) |
|---|---|---|---|---|---|
| Class 8 Science | 162 | 115 | 277 | about 12 | about 36 |
| Class 6 Mathematics | 161 | 158 | 319 | about 16 | about 45 |
| Class 9–10 Chemistry | 310 | 297 | 607 | about 30 | about 85 |
| **Pilot total** | **633** | **570** | **1,203** | **about 57** | **about 166** |

**Staged plan for Class 8 Science**, the first candidate once local processing is permitted. It is not yet authorised for further processing.

| Stage | PDF pages | Pages | Flagged | Reviews | Hours |
|---|---|---|---|---|---|
| 0. Front matter, plus the chapter-mapping check (chapter 4 missing and 11 repeated in detection) | 0–4 | 5 | 1 | 6 | 0.6 |
| 1. Calibration: the 1st and 2nd detected chapters, timed, with disagreement measured | 5–27 | 23 | 22 | 45 | 6.3 |
| 2. Detected chapters 3–5 (printed numbers 3, 5, 6) | 28–68 | 41 | 29 | 70 | 9.1 |
| 3. Detected chapters 6–9 (printed 7–10) | 69–111 | 43 | 38 | 81 | 11.1 |
| 4. Detected chapters 10–13 (printed 11, 11, 13, 14) | 112–161 | 50 | 25 | 75 | 8.7 |
| **Total** | | **162** | **115** | **277** | **about 36** |

With three reviewers (two first-and-second, one available as adjudicator), that is about 12 hours each. Progress is tracked with `review progress` after each stage. The book is validated only after stage 4, when every page is accepted.

## H. Self-authored rehearsal results

`services/api/tests/test_rights_rehearsal.py` takes one narrowly scoped permission from grant to expiry and renewal. It runs on self-authored English books read by real Tesseract OCR, with OpenAI mocked and the real spend ledger. The permission is for pilot testers only, with a 2,000-character excerpt limit, required attribution, OpenAI as the only processor, and a 30-day end. All steps pass:

| Step | Result |
|---|---|
| Public deployment (`all_learners`) | 404; **0 requests to OpenAI** |
| Pilot deployment | answered and grounded; quotes ≤ 2,000 characters; attribution in limitations and on every citation; cited printed page "1"; the quote is found on the original page |
| Whole page | 404 (not part of the permission) |
| Tighter grant (40 characters) | `partial`, no quotation, "page 1" given, limit stated |
| Second book, only partly reviewed, with a display grant | validation refused ("3 pages unreviewed"); 404 everywhere |
| Third-party right revoked | OpenAI set-up refused (403), **0 new requests**; local search and quoting still answer |
| Display grant expired | 404 for new turns; **stored answer replay 404** |
| Renewal | answers return, with attribution; the stored answer replays again |
| Audit | every grant and revocation kept in order |

`test_rights_conditions.py` covers every case in the brief's list (16 tests):
- missing, future, expired, revoked and ambiguous grants, and the expiry boundary;
- incorrectly scoped grants: audience, processor and use;
- excerpt limits on whole and stored answers;
- attribution on every excerpt type;
- different rights for different books, and new editions;
- revocation during a turn, and stale replays;
- embedding-right checks against the real database, and withdrawal mid-run;
- tutor responses, PDF downloads and offline content;
- that grants and reviews are permanent;
- vector deletion on revocation.

The Phase D pilot rehearsal (`test_pilot_rehearsal.py`) still passes on the new engine.

## I. Regression test results

| Suite | Result | Exit code |
|---|---|---|
| Backend (`pytest`, fresh PostgreSQL database, all migrations) | **512 passed** (493 at the start, 19 new) | 0 |
| Flutter (`flutter test`) | **338 passed, 3 skipped** (unchanged) | 0 |
| `ruff check .`, `ruff format --check services` | clean | 0 |
| Migrations up, down to 0008 and up, on copies of the demo and local-book databases | pass | 0 |

Unchanged and still passing:
- the self-authored instructor demo;
- authentication, Practice Arena, learning progress and offline reading of the demo books;
- Banglish retrieval, citation verification and the spend ledger;
- full-book blob storage, Qdrant and BM25;
- the Jamdani UI.

Integrity tests that change a book's recorded hash now grant the altered file, so they still exercise the 503 integrity check rather than the rights check.

## J. NCTB permission status

| | |
|---|---|
| Grants for any NCTB book | **none**: every use is denied for all 162 files |
| Permission letter | final, supervisor-review version; asks about A–D separately; **not sent** |
| Reply form | now asks for each enforceable condition: books, dates, audience, excerpt length, whole pages, attribution, AI services, PDF download |
| Contacts | read from https://nctb.gov.bd/pages/officers on 2026-11-28; re-check on the day of sending |
| Placeholders still open | date; student name, ID, department, university, phone, email; supervisor name, designation, email; team members (optional) |

Only a written, signed or official NCTB reply may become a grant. A draft, a verbal approval, free download, educational purpose or an instructor's approval may not.

## K. Remaining human actions

| Action | Who |
|---|---|
| Approve and sign the letter; fill in the placeholders; re-check contacts; send | owner, supervisor |
| Record NCTB's answer, one grant per use per book, with the reply as evidence | owner |
| Implement any reply condition outside the grant fields before recording that use | owner (engineering) |
| Name real reviewers (at least three) and a coordinator | owner, supervisor |
| Run the Class 8 Science calibration stage and replace the workload assumptions with measured times | reviewers |
| Transcribe the 100-page reference sample | reviewers |
| Approve a spending cap ($1.00 pilot, $1.50 full index proposed), and confirm OpenAI's data terms | owner |
| Decide the pilot deployment's audience (`ADHYAY_AUDIENCE=pilot_testers`) and who the testers are | owner |

## L. Exact Phase D activation conditions

A restricted operation may run for an NCTB book only when **all** of these hold for that book's exact file:

1. NCTB's written answer is held, and recorded as a grant for that use, with the reply as evidence and its dates, audience and conditions.
2. Any condition outside the grant fields is implemented and tested.
3. For local processing (OCR, chunking, import, review, local index): an active A grant.
4. For display: every page accepted (flagged pages by two people, disputes adjudicated), the book `technically_validated` and `approved`, an active C grant covering the deployment's `ADHYAY_AUDIENCE`, and the excerpt, whole-page and attribution terms of that grant.
5. For OpenAI (embedding or answering): an active B grant naming `openai`, an owner-approved cap enforced by the ledger, and confirmed OpenAI data terms. The indexer is run with `--database-url`, `--ledger-url` and `--cap-usd`, then `--verify`.
6. For offline packs: C with whole pages plus an active D grant; for PDF download, D with `pdf_download`.
7. The evaluation stopping criteria from `PHASE-D-ACTIVATION-READINESS.md` §I hold throughout.

No NCTB book meets condition 1 today.

## M. API spending and Git confirmation

| Item | Status |
|---|---|
| OpenAI calls / spend in this phase | **0 calls, $0.00** |
| NCTB content sent to external AI providers | none |
| Paid image interpretation | none |
| NCTB content processed further | none: only existing metadata (reports, quality flags) was read for the workload estimate |
| NCTB PDFs, OCR text or review material in Git | none |
| Pushes, merges, history rewrites, deployments | none |
| Repository visibility | **PRIVATE** |
| Codex | not invoked |

## Final verdict

`PHASE_D_R1_READY_PENDING_AUTHORIZATION`

The conditional rights engine is in place and enforced in every route and tool, including caches, replays, in-flight turns and paid batches. It covers dates, revocation, audience, excerpt limits, attribution, processors and PDF download, per exact file. Review assignment, independent votes, adjudication, chapter progress and book-level validation are implemented, and their records are permanent. A scoped permission was rehearsed end to end on self-authored books. No NCTB book holds any grant, so every restricted operation stays disabled until NCTB's written answer is recorded.
