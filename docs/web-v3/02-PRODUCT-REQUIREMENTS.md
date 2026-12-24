# 02 Product requirements

Each requirement has an ID (`STU-`, `RDR-`, `TCH-` and so on), a priority and a status against the current code. Acceptance tests for each are in [18](18-ACCEPTANCE-CRITERIA.md); the phase that delivers each is in [16](16-IMPLEMENTATION-ROADMAP.md).

**Priority:** P0 is needed for a supervised school pilot. P1 is needed for a general release. P2 is valuable but can wait for evidence of need.

**Status against the backend at `5ad28fb`:** *Exists* means an API and tests exist and the web only needs a frontend. *Partial* means part of it exists. *Missing* means nothing exists. *Blocked* means it depends on a permission or approval outside engineering.

## Users and roles

| Role | Who | Sees | Signs in with |
|---|---|---|---|
| Student | Class 6 to 10 learner | Their own data only | Email and password today; phone or school-issued accounts are an owner decision (see [closure](PHASE-W00-CLOSURE.md)) |
| Guardian | Parent or carer of a student under the consent age | Consent record and, if the product offers it, a summary of their child | Separate account, linked by an invitation the student or school issues |
| Teacher | Subject or class teacher | Learning aggregates for cohorts they are assigned to, as far as consent covers them. Never AI Teacher conversations | School-verified account |
| School administrator | Head teacher or coordinator | Their school's cohorts, teachers and aggregate reports | School-verified account |
| Content reviewer | Subject expert | Review queues for book revisions, concepts, questions and evaluation items | Invited account |
| Platform administrator | Adhyay operations | Operational data, configuration and audit logs; no learner content ([ADR 0013](../adr/0013-server-side-roles-and-cohort-authorisation.md)) | Invited account with authenticator-app MFA |

A person may hold several roles. Roles are granted in the database by an authorised person and checked on every request (ADR [0013](../adr/0013-server-side-roles-and-cohort-authorisation.md)). Today the backend knows only a verified user ID; there are no roles.

## Personas and primary journeys

- **Rumana, Class 8, Bangla version, Sylhet.** Uses her mother's Android phone in the evening on mobile data. Types Banglish. Journey: open the chapter for tomorrow's class, ask "photosynthesis e alo keno lage?", open the cited page, do five practice questions, see what to revise.
- **Tanvir, Class 10, English version, Dhaka.** Laptop, preparing for SSC. Journey: timed chapter test, review wrong answers with the source page, follow the plan for the weak concepts, ask the AI Teacher to work through a similar maths problem step by step.
- **Ms Akter, science teacher, 3 sections of Class 7.** Journey: create a cohort, invite students, assign a practice set, see after two days which concepts most students missed and which wrong answer they chose, and print a summary for the head teacher.
- **Content reviewer.** Journey: review a newly imported edition page by page, approve concept tags for a chapter, approve or reject generated questions with reasons.
- **Platform administrator.** Journey: see that answer latency rose after a model update, compare evaluation reports for the two model versions, roll back.

## A. Student learning workspace

| ID | Requirement | P | Status |
|---|---|---|---|
| STU-01 | Choose class, version (Bangla or English), curriculum edition and interface language. The choice is remembered per account and can be changed. | P0 | Exists (`updateProfile`, `listEditions`, `listGrades`) |
| STU-02 | Dashboard showing: continue reading, today's plan, concepts to revise, recent practice, recent questions. Each item links to its source. | P0 | Partial (progress, recommendations and plan APIs exist; no aggregate dashboard endpoint) |
| STU-03 | Catalogue of supported books by class, version and subject, with each book's availability state (usable, add to library, official link only) and the reason. | P0 | Exists (`listBooks`, `listOfficialBooks`, `addToLibrary`) |
| STU-04 | Chapter and section navigation for a book revision. | P0 | Exists |
| STU-05 | Search within a book and within a chapter, by words and by printed page number. | P0 | Partial (`searchBookPages` exists; chapter-scoped search missing) |
| STU-06 | Bookmarks and highlights anchored to revision, page and character span, synced across devices, deleted with the account. | P1 | Missing (no tables; mobile keeps reading place on the device) |
| STU-07 | Notes linked to a source anchor. | P1 | Exists (`/v1/notes`) |
| STU-08 | Learning objectives shown per chapter, from reviewed concept tags. | P1 | Missing (concept IDs exist only in the self-authored question bank) |
| STU-09 | Study plan from exam date and available time, re-planned after missed days. | P1 | Exists for the deterministic planner (`/v1/learning/study-plan`) |
| STU-10 | Weak-topic identification and revision recommendations with a plain-language reason for each. | P0 | Partial (recommendations exist; evidence is uncalibrated, see [08](08-ADAPTIVE-LEARNING-ARCHITECTURE.md)) |
| STU-11 | Study history: reading, questions asked, practice attempts, each deletable by the student. | P1 | Partial (tutor history deletable; reading events are not) |

## B. Intelligent textbook reader

| ID | Requirement | P | Status |
|---|---|---|---|
| RDR-01 | Read the original page (PDF) with zoom, keyboard page turning and a text layer for selection. | P0 | Partial (API serves the PDF only where `pdf_download` is granted; web viewer missing) |
| RDR-02 | Show extracted text beside the original page, synchronised by page, with text reflow for small screens. | P0 | Exists in API (`getSourcePage`) |
| RDR-03 | Always show the printed page number; map it to the file page internally. | P0 | Exists (`printed_page_label`) |
| RDR-04 | Open a citation at its page with the quoted span highlighted. | P0 | Partial (span offsets exist; no page geometry for highlighting on the PDF image) |
| RDR-05 | Render equations, tables and diagrams legibly; equations as accessible MathML. | P1 | Missing (text is plain; equations from scans are often misread) |
| RDR-06 | Offline reading of a book where the grant allows offline copies, removed at sign-out and on revocation. | P1 | Exists for mobile; web needs a different storage model (ADR [0014](../adr/0014-official-textbooks-on-the-web.md)) |
| RDR-07 | Official NCTB books open in a way consistent with their recorded permissions. Without a grant, the official link only. | P0 | Exists in policy; web delivery path decided in ADR 0014 |
| RDR-08 | "Ask about this page" and "ask about this selection" start a scoped AI Teacher question. | P0 | Exists in API (session scope with `page_id`); selection scope missing |

## C. AI Teacher

| ID | Requirement | P | Status |
|---|---|---|---|
| TUT-01 | Accept questions in Bangla, English, Banglish and mixed forms, and answer in the student's chosen language. | P0 | Exists, with weaker Banglish quality (25 of 37 held-out correct [R]) |
| TUT-02 | Contextual multi-turn conversation: follow-ups ("explain it more simply", "why?") keep scope and prior answer. | P0 | Exists |
| TUT-03 | Every textbook claim cites revision, printed page and exact quoted span, checked before display. | P0 | Exists |
| TUT-04 | Distinguish visibly between (a) the book's own words, (b) an explanation verified against the book, (c) general guidance not from the book. | P0 | Partial (a and b exist and are labelled; c is not offered) |
| TUT-05 | Explanation levels: simple, standard, deep dive. | P0 | Exists (modes) |
| TUT-06 | Step-by-step guidance, worked examples, Socratic mode ("guide me") and "test me". | P1 | Partial (modes exist; quality not evaluated per mode) |
| TUT-07 | Ask a clarifying question when the request is ambiguous (which question, which page, which part). | P0 | Exists for page and exercise references |
| TUT-08 | Detect a likely misconception or false premise and correct it with a source. | P1 | Partial (3 of 7 false-premise items handled well [R]) |
| TUT-09 | Abstain honestly, saying what was searched, when evidence is insufficient. | P0 | Exists |
| TUT-10 | Citation inspection panel: the passage, its page, why it was chosen, and the verification result. | P1 | Partial (data exists in events; no "why chosen" field) |
| TUT-11 | Mathematical reasoning with a symbolic engine, every step verified, with interactive visualisation. | P0 | Exists for supported problem types (linear, quadratic, simultaneous, factorising, percentage, basic measurement) |
| TUT-12 | Grounded visual explanations (diagram, number line, balance) generated from verified content only. | P2 | Partial (maths visualisations only) |
| TUT-13 | Visible progress while an answer is prepared: searching, writing, checking, then verified text. | P0 | Missing on the wire: the stream is replayed after the answer is complete (see [07](07-ADVANCED-RAG-ARCHITECTURE.md), ADR [0012](../adr/0012-progressive-verified-tutor-streaming.md)) |
| TUT-14 | Stop, retry and rate an answer; report a wrong answer with a reason. | P0 | Exists (`cancelTurn`, `createFeedback`) |
| TUT-15 | History of conversations, renamable and deletable; deletion erases question and answer text. | P0 | Exists |

## D. Multimodal learning

| ID | Requirement | P | Status |
|---|---|---|---|
| MM-01 | Upload or photograph a question; image quality is checked (blur, size, darkness) before processing, with guidance to retake. | P1 | Partial (upload and Tesseract OCR exist; no quality check) |
| MM-02 | OCR of printed Bangla and English text and of mathematical expressions, shown to the student for confirmation and correction before use. | P1 | Partial (text OCR exists; maths transcription only for a page-crop flow, provisional) |
| MM-03 | Interpret tables and diagrams in an uploaded image, only where an evaluation set shows acceptable accuracy. | P2 | Missing |
| MM-04 | Handwritten questions, only after a validated evaluation on consenting students' handwriting. | P2 | Missing |
| MM-05 | Explicit consent before upload; images processed on Adhyay's servers by default, deleted after a short retention period, never used for training without separate consent. | P0 if MM-01 ships | Partial (device-only photo store; server path exists for OCR) |
| MM-06 | Separate evaluation sets for text questions, maths and images, with per-set acceptance thresholds. | P1 | Partial (text and maths sets exist; no image set) |

## E. Practice and assessment

| ID | Requirement | P | Status |
|---|---|---|---|
| PRA-01 | Chapter practice sets with multiple-choice, true/false, short-answer, fill-in and numerical items. | P0 | Partial (item kinds exist; bank is self-authored and small) |
| PRA-02 | Difficulty progression based on recent performance. | P1 | Partial (adaptive selection exists; not evaluated) |
| PRA-03 | Feedback for each item explains the correct answer and links to the source span. | P0 | Exists |
| PRA-04 | Grading only on the server; the answer key never reaches the client before submission. | P0 | Exists |
| PRA-05 | Attempt history and retry. | P0 | Exists |
| PRA-06 | Timed assessments with server-owned start, end and resume. | P1 | Partial (exam kinds in migration 0015; web flow missing) |
| PRA-07 | Question quality checks before publication: answerability from the cited passage, single correct option, distractor plausibility, duplicate and leakage checks. | P0 | Partial (machine checks exist for generated items) |
| PRA-08 | Reviewer-approved question banks: no item reaches students without an approval record. | P0 | Partial (review tables exist; workflow UI missing) |
| PRA-09 | Practice derived from official textbooks only where the content permission allows derived assessments. | P0 | Blocked (no NCTB grant) |
| PRA-10 | Short-answer grading with a rubric, human-calibrated, with teacher override. | P2 | Missing |

## F. Adaptive learning

| ID | Requirement | P | Status |
|---|---|---|---|
| ADP-01 | Concept-level mastery estimate per student, with its uncertainty and the evidence count, labelled as an estimate. | P0 | Partial (BKT with uncalibrated defaults, labelled `bkt-uncalibrated-v1`) |
| ADP-02 | Reviewed prerequisite graph per subject and class. | P1 | Missing |
| ADP-03 | Misconception tracking from wrong-option choices tagged with reviewed misconceptions. | P1 | Missing (no misconception tags on items) |
| ADP-04 | Next-step recommendation with a reason a student can read ("you missed 3 of 4 on X; Y comes first"). | P0 | Partial |
| ADP-05 | Spaced repetition of flashcards and missed items. | P1 | Exists (flashcard scheduler) |
| ADP-06 | Revision schedule integrated with the study plan. | P1 | Partial |
| ADP-07 | Model upgrade only through an offline evaluation that beats the baseline on held-out learner data ([08](08-ADAPTIVE-LEARNING-ARCHITECTURE.md)). | P0 | Missing (no learner data yet) |

## G. Teacher workspace

| ID | Requirement | P | Status |
|---|---|---|---|
| TCH-01 | Create cohorts (class sections) and invite students by code or school roster; students accept explicitly. | P0 | Missing |
| TCH-02 | Cohort progress summary: activity, coverage, practice results, by chapter. | P0 | Missing |
| TCH-03 | Concept mastery heatmap with evidence counts; cells with too little evidence shown as such. | P1 | Missing |
| TCH-04 | Create assignments (practice sets, reading, timed tests) with due dates. | P0 | Missing |
| TCH-05 | Assessment management: choose approved items, set time and attempts, view item statistics. | P1 | Missing |
| TCH-06 | Common misconceptions per assignment, with example wrong answers. | P1 | Missing |
| TCH-07 | Intervention suggestions (who to regroup, what to reteach), explained and dismissible. | P2 | Missing |
| TCH-08 | Written feedback to a student on an attempt. | P1 | Missing. On hold: needs an owner decision on whether assigned work is an authorised view of one student |
| TCH-09 | Curriculum coverage of the cohort against the chapter list. | P1 | Missing |
| TCH-10 | Export a cohort report (PDF and CSV) containing only what the teacher may see. | P1 | Missing |
| TCH-11 | A teacher never sees a student's AI Teacher conversations. No policy setting or consent changes this. | P0 | Decided by the owner on 24 December 2026; enforced in W08 |

## H. Administration and operations

| ID | Requirement | P | Status |
|---|---|---|---|
| ADM-01 | Role-based access control with audited grants and revocations. | P0 | Missing |
| ADM-02 | Curriculum management: grades, subjects, editions, chapters, concepts. | P1 | Partial (data model; no admin UI) |
| ADM-03 | Textbook version management: import, technical validation, approval, retirement, with SHA-256 lineage. | P0 | Exists as CLI tools (`services/ingestion`) |
| ADM-04 | Content review workflows with assignment, decisions, reasons and audit trail. | P0 | Partial (`source_reviews`, `review_assignments`; CLI only) |
| ADM-05 | Rights grant management (record, expire, revoke) with evidence references stored outside Git. | P0 | Exists (`rights.py`, `source_grants`; CLI only) |
| ADM-06 | User administration: find, disable, delete, export a user's data on request. | P0 | Missing (no server-side account deletion or export) |
| ADM-07 | Operational health: uptime, error rates, latency by route and by pipeline stage, queue depth, model server health. | P0 | Partial (JSON logs, `Server-Timing`, `/health`, `/ready`) |
| ADM-08 | AI evaluation reports per model and pipeline version, comparable over time. | P1 | Partial (reports exist as committed Markdown and JSON) |
| ADM-09 | Model usage and cost monitoring per answer, per day and per provider, with hard limits. | P0 if any paid provider is used | Partial (spend ledger, per-answer reservation) |
| ADM-10 | Audit log of security-relevant and data-access events, append-only, retained per policy. | P0 | Missing |
| ADM-11 | Backup and tested recovery. | P0 | Missing for production |
| ADM-12 | Incident response and support procedures, including safeguarding reports. | P0 | Missing |

## Cross-cutting requirements

| ID | Requirement | P |
|---|---|---|
| X-01 | Every screen in Bangla and English, switchable at any time, with correct Bangla typography and numerals per locale. | P0 |
| X-02 | Responsive: 320 px phone to large desktop; touch and keyboard. | P0 |
| X-03 | WCAG 2.2 AA conformance for all student and teacher journeys. | P0 |
| X-04 | Works on the browsers in [12](12-PERFORMANCE-AND-SCALABILITY.md#browser-support), including low-memory Android Chrome. | P0 |
| X-05 | Useful on slow and intermittent connections: skeleton states, retries, resumable answers. | P0 |
| X-06 | No fabricated educational content, citations, evaluation results or learner progress anywhere in the product or its marketing. | P0 |
| X-07 | Every number shown to a student or teacher about learning has a defined computation and states its evidence. | P0 |
| X-08 | Light and dark themes; reduced motion respected. | P0 |

## Out of scope for 3.0

- Live video classes, social feeds, chat between students.
- Payments and subscriptions (an owner decision; no design here assumes a price).
- Content for curricula other than NCTB Classes 6 to 10, and Madrasah or technical streams, until their permissions and evaluation sets exist.
- Native mobile apps for the new platform. The Flutter app stays maintained in its current scope.
