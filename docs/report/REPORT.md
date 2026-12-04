---
title: "Adhyay AI (অধ্যায়): A Citation-Grounded Textbook Tutor for Bangladeshi Secondary Students"
subtitle: "CSE 464 Mobile App Development · Final Project Report · DRAFT for team review"
---

<div class="title-page">

# Adhyay AI (অধ্যায়)

**Read your textbook. Ask with citations.**

CSE 464 Mobile App Development · Department of Computer Science and Engineering, SoSET · East Delta University · Fall 2026

| | |
|---|---|
| Team members | <mark>[Name 1 — student ID — role]</mark> · <mark>[Name 2 — student ID — role]</mark> · <mark>[Name 3 — student ID — role]</mark> · <mark>[Name 4 — student ID — role]</mark> |
| Course instructor | <mark>[Instructor name and title]</mark> |
| Submission date | <mark>[Date]</mark> |
| Repository | https://github.com/A-K-M-Asifuzzaman/Adhyay-AI |
| Figma design file | <mark>[Figma View link: to be added after the team builds the file]</mark> |
| Release APK | Team-signed academic-demo APK built and verified on 4 Dec 2026 (SHA-256 `8d2a0ebc…f426`). <mark>[Download link: to be added when published]</mark> |

*Draft status:* this report was drafted from the repository's verified evidence. Highlighted fields need human input or confirmation. No team contribution or instructor approval is asserted in this draft.

</div>

## Abstract

Adhyay AI is a cross-platform Flutter application that helps Class 6–10 students in Bangladesh learn from their own textbook. A student opens a book, reads a section beside the original printed page, and asks an AI Teacher questions in English, Bangla or Banglish (Bangla typed in Latin letters).

Every answer cites the exact printed page it comes from, and the cited quotation is checked against the page text. When the book does not contain the answer, the AI Teacher says so instead of guessing.

The app also provides a server-graded Practice Arena, learning progress, offline reading of downloaded books, and photo questions saved on the device.

The system has two parts:

- a Flutter 3.44 client using Riverpod state management;
- a FastAPI and PostgreSQL backend that verifies Firebase Authentication tokens and runs a hybrid retrieval and verification pipeline.

**Results:**

- 840 backend tests and 703 Flutter tests pass (4 opt-in live tests skipped).
- The main journeys pass on an Android 16 emulator, including the team-signed academic-demo APK, and on iPhone simulators.
- A frozen, once-run claim-verification benchmark (175 self-authored claims) accepted 0/83 contradicted, 0/25 unsupported and 58/67 supported claims; it is not yet independently reviewed.

**Limitations:**

- All demonstration content is self-authored rather than NCTB material, because NCTB permission is pending.
- The demonstration build shows prepared, not live, answers.
- Recall for Banglish questions is still limited.
- No physical device was tested.

## 1. Introduction

### 1.1 Problem statement

Bangladeshi secondary students learn from National Curriculum and Textbook Board (NCTB) textbooks. Many study without a tutor at home.

General-purpose chatbots are widely available, but they answer from the open internet rather than from the student's book, and they can state wrong facts fluently. A student cannot easily tell a correct answer from a confident fabrication, and the answer may not match the curriculum being examined.

Many students also type Bangla in Latin letters, for example `rongdhonu kivabe toiri hoy?` for "how is a rainbow formed?", or mix English science words into Bangla sentences. Ordinary search handles both of these poorly.

### 1.2 Target users

- Students in Classes 6–10, in Bangla and English medium.
- Users of low-cost Android phones, which may have small screens, large-text settings and intermittent connectivity.
- Secondarily, teachers who want to verify where an answer came from.

### 1.3 Objectives

| Objective | How it is measured in this project |
|---|---|
| Answer only from the student's book, with verifiable citations | Every cited quotation must match its page text exactly (citation verifier) |
| Refuse honestly when the book does not answer | Unsupported questions refused before any model call; measured on frozen negative sets |
| Support English, Bangla and Banglish | Separate evaluation sets per script |
| Work for reading without a connection | A downloaded book opens with the backend stopped |
| Be usable on small screens and with large text | Layout tests at 320 dp with 200% text, plus dark mode, tablet and landscape |
| Keep learners' data separate | Server-side ownership checks, plus cross-account tests |

### 1.4 Scope

**In scope:**

- authentication;
- class, subject and book selection;
- a reader with the original PDF page;
- the AI Teacher with citations and abstention;
- practice with server grading;
- progress;
- offline reading;
- photo capture (stored only on the device);
- Bangla and English interfaces;
- light and dark themes;
- phone, tablet and landscape layouts.

**Out of scope for this submission:**

- NCTB textbooks for students, pending written permission;
- production deployment;
- AI understanding of photos;
- mastery estimates.

### 1.5 Existing educational challenges addressed

1. **Hallucination.** Generic AI tools give answers that cannot be traced to a source.
2. **Page numbers.** Printed textbook page numbers differ from PDF page indices. A student told "page 10" must land on the printed page 10.
3. **Language.** Bangla OCR quality, Bangla word endings, and Banglish spelling variation all defeat simple keyword search.
4. **Connectivity.** Reading should not depend on a live connection.

## 2. Technology stack and rationale

| Layer | Technology | Why |
|---|---|---|
| Mobile UI | Flutter 3.44, Dart 3.12, Material 3 | One codebase for Android and iOS; course-recommended track (outline §3.1) |
| State | Riverpod 3 | Compile-safe dependency injection; providers can be overridden in tests; one consistent pattern (§2.6) |
| Navigation | go_router 18 | Declarative routes; one sign-in redirect; deep links `adhyay://app/<tab>` |
| HTTP | Dio 5 | Interceptors for ID tokens; typed errors |
| Authentication | Firebase Authentication (email/password) | Course requirement (§2.3). The demonstration uses the local Firebase Auth Emulator |
| Backend | FastAPI (Python 3.12), Pydantic | Server-side logic the device must not hold: retrieval, verification, spending control and the secret model key. Uses outline §2.4's "Firebase + REST API backend" option. <mark>[Instructor confirmation that FastAPI is acceptable]</mark> |
| Database | PostgreSQL 16, SQLAlchemy 2, Alembic | Relational integrity for books → revisions → chapters → pages → evidence, and for learner records; reviewable migrations |
| Retrieval | BM25 (custom, with Bangla stems), Qdrant (embedded), reciprocal-rank fusion | Exact terms plus paraphrase; no server needed for the demonstration |
| Language model | OpenAI Responses API, `gpt-5.4-mini`, strict JSON, `store: false` | Low cost; strict JSON lets the server verify every claim before it is shown |
| Local storage | shared_preferences, application-support files | Settings, offline books, photos |
| Device features | image_picker, platform PDF rendering (PDFKit, PdfRenderer) | Camera and library photos; sharp original pages |

## 3. System architecture

![System architecture: the Flutter layers (left) and the FastAPI server (right). The model key and verification stay on the server.](figures/architecture.png)

### 3.1 Flutter application

The app follows a feature-first layered architecture:

- `lib/features/{account, curriculum, home, reader, tutor, practice}` hold screens, controllers and feature data;
- `lib/core/{api, auth, content, photo, progress, settings, navigation}` hold shared infrastructure;
- `lib/shared/` holds reusable widgets;
- `lib/app/` is the composition root: router, shell and theme.

The rule "a feature never imports another feature" is enforced by an automated test (`test/architecture/layering_test.dart`). Shared needs, such as the cited-sources registry and the reader position, live in `core`.

### 3.2 FastAPI backend

The backend exposes 28 operations under `/v1` (contract: `contracts/openapi.yaml`, OpenAPI 3.1). A test keeps the committed contract, its generator and the served schema identical.

- Every route requires a Firebase ID token, verified by Firebase Admin.
- Write operations require an `Idempotency-Key`: the same key with the same body returns the stored result; a different body is rejected with 409.
- Errors use a single envelope.
- Per-learner rate limits apply.
- The AI Teacher streams its answer as server-sent events with replay (`Last-Event-ID`), so an interrupted connection resumes without repeating text.

### 3.3 Firebase Authentication

The app supports:

- sign up, sign in and sign out with email and password;
- password reset by email;
- a session that persists across restarts, held in Firebase's platform credential storage.

The server never trusts a user ID sent by the client. It derives the learner's identity from the verified token, and every learner-owned row stores that `owner_uid`.

The demonstration runs against the **local Firebase Auth Emulator** (project `demo-adhyay-local`). Release builds ignore the emulator by design. A production Firebase project is a pending owner decision. <mark>[Instructor confirmation that the emulator is acceptable for the demonstration]</mark>

### 3.4 Riverpod state management

All application state lives in Riverpod providers, in these layers:

1. infrastructure (API client, auth gateway, storage);
2. repositories;
3. data providers (`FutureProvider` per book, chapter, page or result);
4. controllers (`Notifier`s for the teacher, a practice attempt, downloads and settings);
5. screens, which `watch` state and call controller methods.

Widgets keep only short-lived UI state, such as a text field.

A single `sessionOwnerProvider` (the signed-in UID) is watched by every learner-scoped provider. When the account changes, all of them rebuild empty, so one learner's state can never appear for another. The full plan is in `docs/state-management.md`.

## 4. Data model

![Entity-relationship diagram generated from the migrated SQLAlchemy models (`python -m contracts.er_diagram`).](figures/er-diagram.png){.wide}

**There is no `users` table.** Identity is the Firebase UID from a verified token, stored as `owner_uid` on every learner-owned row and used in every query.

| Group | Tables | Purpose |
|---|---|---|
| Source content | `grades`, `source_revisions`, `source_chapters`, `source_pages`, `source_blocks` | A book revision is immutable. Pages carry the printed page label and the text source (PDF text, OCR or authored). Blocks are the citable spans |
| Tutor | `tutor_sessions`, `tutor_turns` | A session is pinned to a revision and its chapters; turns store the verified answer and its event stream |
| Practice and progress | `practice_questions`, `practice_assessments`, `practice_attempts`, `practice_answers`, `learning_events` | Questions cite a source block. Answers are graded and stored once. Events are deduplicated by a client event ID |
| Spending control | `provider_spend` | Monthly ledger for paid model calls. The worst-case cost is reserved before each call; the tutor fails closed when the cap would be exceeded |

**Why this schema.** Answers and questions must point at an exact, unchanging page span, so content is versioned by revision and citations point to blocks. Learner records join to content by revision, which keeps old answers valid when a new revision is imported.

Alembic migrations (`0001`–`0006`) build the schema. A test fails if the diagram drifts from the models.

## 5. UI/UX: the Aurora Forest design system

The visual identity, Aurora Forest, pairs a forest-green ground and a soft aurora backdrop with frosted-glass panels, so the textbook page stays the focus. Every value is exported from the running theme (`docs/design/figma/tokens/aurora-forest.tokens.json`).

**Colour:**

| Token | Day | Night | Use |
|---|---|---|---|
| canvas / surface | `#E7F0EA` / `#F7FBF8` | `#06120E` / `#0D2219` | Backgrounds |
| textPrimary | `#0D241B` | `#EEF6F0` | Body text |
| action | `#0A5A40` | `#86E3BE` | Primary actions, selected navigation |
| accent | `#E2B45C` | `#E9C57E` | Highlights and progress |
| signal | `#8A4B00` | `#E9C57E` | Citation marks [n] |

**Typography:**

- Anek Bangla for headings;
- Inter with Noto Sans Bengali for the interface;
- Tiro Bangla for textbook passages, so a book still reads like a book.

**Form:**

- Glass panels with a thin rim group related content; the original page and the answer stay opaque for reading.
- Buttons are at least 52 px tall; tap targets are at least 48 px.

**Accessibility:**

- Every text and boundary colour pair is tested: 4.5:1 for text and 3:1 for edges.
- Icons and colour repeat text; they never carry meaning alone.
- Reduced-motion settings remove animation.

**Responsive layout:** one column on phones, and a navigation rail with two columns at 840 dp and wider. On a tablet, for example, the AI Teacher shows the answer beside its sources.


**Design file.** The Figma file is built by the team from the Figma-ready package in `docs/design/figma/`: tokens exported from the running theme, a design specification, 74 reviewed screen renders and seven annotated design decisions. Link: <mark>[Figma View link]</mark>

## 6. Feature implementation

### 6.1 Textbook reader and printed page numbers

The reader shows a section's text beside the original PDF page.

- The PDF is cached under its SHA-256 checksum and verified before display.
- Pages are rendered natively (PDFKit on iOS, PdfRenderer on Android), with pinch-to-zoom.
- Every page record carries its **printed page label**, the number printed on the paper page. Citations and requests such as "page 10" use that label, not the PDF index. For example, demonstration page "D-8" is PDF page 2.

### 6.2 Offline downloads

A learner can download a book revision whose rights allow it. One request returns every record, checksummed, with each citation re-verified against its page text; the PDF goes into the same verified cache.

- Downloads are stored per learner and removed at sign-out.
- With no connection, the downloaded copy opens and is labelled as offline.

**Verified on device:** with the API process stopped, a fresh app process opened the downloaded book and its original page, on both the Android emulator and the iPhone simulator.

### 6.3 AI Teacher and the retrieval (RAG) pipeline

1. **Scope.** A tutor session is fixed on the server to a grade, book, revision and chapters. The question can only be answered from that scope.
2. **Page routing.** A request for a printed page number routes directly to that page.
3. **Hybrid retrieval.**
   - BM25 over raw words plus Bangla stems.
   - Banglish words also search the in-scope Bangla words they spell, matched by romanisation and phonetic folding.
   - Dense vectors in Qdrant. The demonstration uses a free local hash embedder; paid embeddings were never activated.
   - The rankings are fused by reciprocal rank.
4. **Evidence gate.**
   - A question is answered only if enough of its topic words appear **in one passage**: at least 75%, and every topic for two- and three-topic questions.
   - Comparisons need both items in one sentence.
   - Conflicting measurements are refused.
   - English science terms inside Banglish are mapped only through terminology the source itself names. Pairs are learned from aligned titles, definitions and loanwords in the parallel English and Bangla books (52 terms).
5. **Generation.**
   - The **demonstration tutor** quotes the retrieved passages word for word and is labelled "Prepared demonstration answer, not generated live".
   - The **OpenAI tutor** runs only on the server, with the key in a git-ignored environment file, strict JSON output and `store: false`. A spend ledger reserves the worst-case cost before each call and halts on unknown usage.

![Academic-demo release build on the Android 16 emulator (4 Dec 2026): an answer labelled as a prepared demonstration answer, with numbered sources; the cited page with its highlighted passage and the exact-quote check; an honest refusal for an off-book question.](figures/teacher-android.png)

### 6.4 Citation verification

After generation, and before anything is shown:

- each citation's quoted span must match its page text exactly;
- numbers must come from the page or be recomputed correctly, and units and formulas are checked;
- claims about page navigation must match the page.

Any failure produces a refusal, never an unverified answer. On the cited page, the app states what the check proves: "The quote matches this page's text exactly. This checks the wording, not whether the answer is right."

### 6.5 Practice Arena

Practice sets are drawn from a self-authored demonstration question bank. Each question cites a source block.

**The answer key never reaches the device before submission.** The server grades, stores the answers once (submission is idempotent; other learners get 404), and returns explanations with verified citations.

Results show the score as text and as a decorative diamond tally, with history and retry.

### 6.6 Learning progress

The server records two events:

- a chapter was opened (once per session);
- a chapter was completed (marked by the learner).

Events are queued on the device while offline and sent in order later.

The progress screen shows continue-reading, completed chapters, recent scores, and chapters to revise (latest practice below 60%). It is labelled as counts, not mastery: six demonstration questions cannot support a mastery estimate, so the mastery endpoint deliberately returns 503.

### 6.7 Camera and photo questions

The AI Teacher's camera button opens the native camera or photo library through `image_picker`. The photo is downscaled and stored only on the device, labelled "awaiting AI image support". **Nothing is uploaded, and the app does not interpret photos.** Analysing photos without evaluation would contradict the project's citation principle.

**Verified on simulators:** the permission prompt, and the explanation shown when camera access is denied. **A real camera capture has not been verified on a physical phone.**

![Academic-demo release build on the Android 16 emulator: reader, server-graded result, learning progress and the Home screen in dark mode.](figures/features-android.png)

## 7. Native device features (outline §2.5)

| Feature | Implementation | Evidence |
|---|---|---|
| Local storage and offline caching | `shared_preferences` (class choice, queued events); per-learner offline book store; SHA-256-verified PDF cache | Offline reading with the API stopped (Android and iOS) |
| Camera and image picker | `image_picker` for camera or library; preview, retake, save on device | Photo screen on both platforms; denied-permission path on iOS |
| Deep linking (additional) | `adhyay://app/<tab>` | Used to open tabs during device checks |

## 8. AI feature evaluation (outline §5)

### 8.1 Recorded live evaluation (2026-11-28)

A controlled evaluation used the real OpenAI Responses API (`gpt-5.4-mini`) on the two self-authored demonstration books:

| Measure | Result |
|---|---|
| Real API calls | 30 |
| Expected behaviours on the 25-question demonstration script | 25/25 (24 judged satisfactory; one explanation limited by its source) |
| Off-topic cases | Refused before any model call, at no cost |

No NCTB content was sent. This is **recorded evidence**: the demonstration build does not call the model. A larger, frozen evaluation followed (§8.3).

### 8.2 Banglish and mixed-script retrieval

Questions were evaluated on self-authored sets that were **frozen and hashed before each change**, with separate development and held-out sets.

| Frozen set | Supported questions kept | Unsupported questions refused |
|---|---|---|
| Final held-out set (22 supported / 20 unsupported) | 6 | 20 (all) |
| Earlier held-out set (23 / 22) | 12 | 22 (all) |
| Instructor demonstration script (21 / 4) | 21 | 4 (all) |

**No unsupported question was accepted on any set.** About three in four valid Banglish questions in the final set are still refused. That is the safe failure, but a real limitation.

The questions, labels and terminology review were prepared by the development team, not independently validated. A teacher review form is prepared; no completed teacher review is recorded in the project as of 4 December 2026.

### 8.3 Claim verification and live evaluation (QA-01-R4/R5)

Before a generated sentence is shown it passes rights and citation checks, deterministic rules (numbers, negation, opposites, order, roles) and a semantic check by `gpt-5.4-mini` that must quote its supporting sentence verbatim; a rule contradiction is final and a failed check never counts as support. Calibrated on development data, then frozen and run once:

| Evaluation | Result |
|---|---|
| Frozen benchmark, 175 self-authored claims | 0/83 contradicted and 0/25 unsupported accepted; 58/67 supported accepted |
| Live end-to-end, 30 questions | 16 AI explanations and 3 textbook excerpts, all correct; 8 correct and 3 unnecessary refusals; 0 unsupported sentences, 0 fabricated citations |

Live answers are spending-limited and fall back to the textbook's own words. These results were produced and re-checked by the same AI-assisted process that built the system and are **not yet independently reviewed**; live generation stays off in the demonstration until they are.

## 9. Security and privacy

- **Secrets:**
  - No secrets in source control: `.env`, keystores and `key.properties` are git-ignored.
  - The OpenAI key exists only on the server.
- **Network:** release builds accept only an `https://` API origin and ignore the Auth Emulator.
- **Authorisation:** every request is checked server-side against the verified Firebase UID; another learner's resource returns 404. Firestore and Storage are not used, so there are no Firebase Security Rules to write; the backend enforces access instead. <mark>[Instructor confirmation that this satisfies outline §2.9]</mark>
- **Validation:** inputs are validated on the client (form validators) and on the server (Pydantic models). Passwords are handled entirely by Firebase Authentication.
- **Privacy:**
  - Photos never leave the device.
  - Answer generation uses `store: false`.
  - No student personal data is sent to the model.
- **Copyright:**
  - NCTB textbooks are processed locally (OCR) but hidden from students, and never sent to OpenAI, until NCTB grants permission.
  - A permission request letter is drafted. No NCTB permission is recorded in the project: NCTB books stay hidden and are never sent to an AI provider.

## 10. Implementation methodology

Development proceeded in phases:

| Phase | Work |
|---|---|
| 0 | Contract-first API (OpenAPI), the reader, and the authentication foundation |
| A–B | Ingestion, the OCR quality gate and the hybrid retrieval pipeline. Then a capped live evaluation (B2), Banglish remediation with frozen evaluations (B3), and submission preparation (B4) |
| UI | The Aurora Forest redesign, with golden tests |
| QA-01, R1–R5 | Engineering and security audit, remediation, hybrid claim verification and the frozen evaluation (§8.3) |
| E-01–E-03 | Review package and trace fixes; runtime spending ledger and labelled answer states; academic-demo release build, demo stability and release material |

Practices throughout:

- conventional commit messages;
- feature branches;
- automated tests at every step;
- evaluation datasets frozen before changes;
- a separate spending ledger for any paid call.

**Review history.** The QA-01 to R5 audits and Phases E-01 to E-03 were carried out with an AI coding assistant (Claude). They are recorded self-checks, **not independent reviews**; an independent review of the evaluation and the runtime controls is pending.

As of 4 December 2026 the GitHub repository (private) has `main` and `dev` branches; the full history is on `dev`, and one pull request (`dev` → `main`) is open without a review. Later quality and evaluation work is on local feature branches that have not been pushed, and no pull request has yet been reviewed by a teammate. <mark>[Team: add your task-tracking practice and any reviews completed since.]</mark>

## 11. Testing

| Suite | Scope | Result (4 Dec 2026, commit `f1d588c`) |
|---|---|---|
| Backend (pytest) | Contract, authentication, isolation, idempotency, SSE replay, grounding and citations, claim verification, practice, progress, retrieval, Banglish, the runtime spending ledger and fallback, trace integrity | **840 passed** |
| Flutter (`flutter test`) | Repositories, controllers, layering, contrast, accessibility, large text, offline reading, practice, photo, answer states in English and Bangla, build isolation, 75 golden images | **703 passed**, 4 opt-in live tests skipped |
| Static analysis (`flutter analyze`, ruff) | Whole code base | No issues |
| Offline evaluation evidence check | Every saved R5 count recomputed; 920 stored verifier replies replayed | **61/61**, 920/920 |
| Release artefact on the Android 16 emulator | Academic-demo build (release mode, debug-signed TEST build): test sign-in, catalogue, reader, original page, AI Teacher answer and refusal, cited page, practice, result, progress, profile, dark mode, offline error | **Passed**; the normal release build refused the test sign-in |
| Earlier integration runs (28 Nov) | Sign-in to password reset, download, offline reading, tablet teacher | Passed on the Android 16 emulator and iPhone 17 and iPad Pro 13" simulators |

**Single-command runs:** `flutter test` (app) and `uv run pytest` (backend). The testing report and evidence are in `docs/testing.md`.

**Emulator and simulator only:** no physical phone or tablet has been tested. <mark>[Add physical-device results after rehearsal]</mark>

## 12. Challenges and solutions

1. **Printed page numbers versus PDF pages.** Students quote the printed number, which differs from the PDF index. Solution: page labels are detected from the top, bottom or margin of the page at import, stored per page, and used for routing and citations.
2. **Bangla OCR quality in scanned books.**
   - Solution: Bangla-only Tesseract models for books with Bangla digits, a danda correction limited to Bangla context, and a quality gate.
   - 614 low-confidence pages are excluded from evidence until reviewed.
   - On a six-sample reference, character error fell from 6.41% to 5.10%.
3. **Banglish without hallucination.** Loose spelling matches can attach a question to the wrong passage. Solution:
   - per-passage topic coverage;
   - bounded spelling variants;
   - English terms mapped only through terminology the source names;
   - every change measured on frozen held-out sets.

   An earlier stricter rule had lost three valid mixed-script questions. The cause was traced to function words and paraphrased verbs, and fixed.
4. **Reliable streaming on mobile networks.** Server-sent events with sequence IDs and replay, plus idempotency keys, let the app resume after a backend restart without duplicate answers. This is verified by the device journey.
5. **Honest demonstration.** Prepared answers are always labelled. A test fails if any interface string implies NCTB coverage.

## 13. Individual contributions

<mark>[Each member: list what you designed, built, tested or documented, with commit links from your own GitHub account. Do not list work you did not do.]</mark>

| Member | Contributions | Commits / PRs |
|---|---|---|
| <mark>[Name]</mark> | <mark>[…]</mark> | <mark>[links]</mark> |

## 14. Known limitations

- **Content and NCTB:** all books, questions and evaluations are self-authored demonstrations; NCTB permission is still pending, so NCTB books stay hidden.
- **Evaluation coverage:** the verification sets (175 claims) and the live run (30 questions) are small and project-written; no teacher or independent review yet.
- **Retrieval:** an out-of-scope question can still surface an unrelated passage through shared words (for example, "Why is the sky blue?" shows the water-cycle page); it is labelled as the book's words, not an answer.
- **Verification:** the rules still reject some correct sentences (Bangla number words, synonyms); these fall back to textbook excerpts. Many valid Banglish questions are refused.
- **Practice:** questions exist only for the Water changes demonstration book.
- **Live AI:** implemented, evaluated (§8.3) and spending-limited, but off until an independent review approves it.
- **Infrastructure and devices:** no AI for photos; no production Firebase or HTTPS deployment; the team-signed academic-demo APK is tested on an emulator only, not yet on a physical phone.

## 15. Future work

NCTB books after written permission; teacher-reviewed evaluation sets; production Firebase, HTTPS and a Play Store release; on-device OCR for photos; spaced revision.

## 16. Conclusion

Adhyay AI shows that a mobile tutor can be useful without guessing: answers stay inside the student's book, cite the printed page, and are verified before display. When evidence is missing, the honest answer is "your book doesn't answer this".

On emulators and simulators the app meets the course's engineering requirements (authentication, Riverpod, two native features, tests, accessible layouts, a documented data model); the Figma file, signed APK, contributions and a physical-device demonstration depend on the team.

## References

1. East Delta University, *CSE 464 Mobile App Development: Project Course Outline*, Fall 2026.
2. Flutter, Riverpod, go_router, Dio, image_picker, shared_preferences; Firebase Authentication.
3. FastAPI, Pydantic, SQLAlchemy 2, Alembic, PostgreSQL 16, Qdrant, Tesseract, OpenAI API.
4. Robertson and Zaragoza, "The Probabilistic Relevance Framework: BM25 and Beyond" (2009).
5. Cormack et al., "Reciprocal Rank Fusion Outperforms Condorcet…", SIGIR 2009.
6. Fonts (SIL OFL 1.1): Anek Bangla, Inter, Noto Sans Bengali, Tiro Bangla.
