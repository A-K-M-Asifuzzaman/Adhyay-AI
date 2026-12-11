# Likely instructor questions, with prepared answers

Each answer points to the evidence. "We" means the team. Every member should be able to explain the code they wrote (course §10.1).

## Stack and architecture

**Why Flutter?**

- One codebase for Android and iOS, compiled to native ARM.
- It is the course's recommended track.
- Good Bangla text shaping and accessibility support.

**Why Riverpod, not Provider or BLoC?**

- Compile-safe dependency injection.
- Providers can be overridden in tests: every repository has a fake in `test/`.
- Lifecycles tied to scope.
- We use it consistently and never mix patterns. See `docs/state-management.md`.

**The outline recommends Firestore. Why FastAPI and PostgreSQL?**

- The AI Teacher needs server-side logic that must not run on the device: retrieval, citation verification, spending control, and the secret OpenAI key.
- §2.4 allows "Firebase + a REST API backend for teams needing complex server-side logic". We use Firebase for authentication and FastAPI for everything else.
- Relational integrity suits our data (books → revisions → chapters → pages → evidence blocks; learner → sessions → turns), and Alembic migrations keep the schema reviewable. See the ER diagram.
- *Confirm with the instructor that FastAPI counts as the "REST API backend" option.* The outline names Node.js or Django as examples.

**Where are the Firebase Security Rules (§2.9)?**

- We do not use Firestore or Firebase Storage, so there are no rules to write.
- Instead, the backend verifies the Firebase ID token on every request and scopes every query by the verified UID.
- Cross-learner access is tested (`services/api/tests/test_live.py`, the isolation tests, and the Phase 0H review).

**Why go_router?**

- Declarative routes, an auth redirect in one place, and deep links (`adhyay://app/...`).

## AI Teacher

**Which model, and why?**

- `gpt-5.4-mini` through the OpenAI Responses API, with a strict JSON schema, `store: false`, and low reasoning effort.
- It is fast: median about 1.6 s.
- Strict JSON lets the server verify every claim before showing it.

**Why not call OpenAI from the app?**

- The key would leak with the APK. The course says the same: app → backend → LLM API (§5.3).

**What stops it hallucinating?**

1. **Retrieval within the student's own book and chapters only.**
2. **An evidence gate before any model call:** if the passage does not cover the question, we refuse without calling the model.
3. **Verification after generation:**
   - every cited span must match the page text exactly;
   - numbers must come from the page or be recomputed correctly;
   - otherwise the answer is rejected.

**How is a generated sentence checked before it is shown? (QA-01-R4/R5)**

- Four layers:
  - A: rights, citation and revision checks;
  - B: deterministic rules for numbers, units, negation, opposites, order and roles;
  - C: a sentence copied whole from the cited excerpt is accepted at once;
  - D: a semantic check by `gpt-5.4-mini` with a strict schema. It must quote the supporting excerpt sentence verbatim, or it counts as no support.
- The hybrid rule is asymmetric:
  - a rule contradiction is final;
  - the semantic check can veto a rule acceptance;
  - the semantic check can rescue only a wording mismatch, never a structural overreach such as an added cause, condition or "all".
- If any generated sentence fails, the learner sees the textbook's own excerpts instead, or an honest "not found".

**How do you know it works? What are the limits?**

- Development data was used for calibration. The configuration was then frozen and hashed, and a separate 175-case set was run exactly once:
  - 0/83 contradictions and 0/25 unsupported claims accepted;
  - 58/67 correct claims accepted.
- Live end-to-end on 30 questions:
  - 0 unsupported sentences shown and 0 fabricated citations;
  - 19 of 22 answerable questions got a useful answer.
- Limits:
  - small, self-authored test sets written by the project;
  - the rules wrongly reject some Bangla number words and synonyms;
  - the evaluation was not independently reviewed at the time of writing.

**Why hybrid retrieval?**

- BM25 catches exact terms, including Bangla stems and Banglish spelling expansion. Dense vectors catch paraphrase.
- Reciprocal-rank fusion is simple and robust.
- In the demo the dense side uses a free local hash embedder; paid embeddings were never activated.

**Why Qdrant?**

- Embedded mode needs no server for the demo, and the same API scales to a server later.

**How did you measure Banglish quality?**

- Self-authored question sets, **frozen and hashed before each change**, with separate development and held-out sets.
- Metrics: supported retention, unsupported rejection, MRR, nDCG, citation validity and latency.
- Final set: 6/22 supported kept (B2 baseline 3/22) and 20/20 unsupported refused.
- **Not teacher-validated yet:** the review form is in `docs/evaluation/terminology-review-form.md`.

**Is the demo AI live?**

- **No.** The demo uses the deterministic tutor, which quotes the retrieved passages and is labelled "Prepared demonstration answer, not generated live".
- Real generation was evaluated in two recorded, capped runs: 28 Nov 2026 (30 calls, [`docs/evaluation/README.md`](../evaluation/README.md)) and QA-01-R5 on 4 Dec 2026 (frozen benchmark plus 30 live questions, `docs/qa-01-r5/`).
- Live mode is built and spending-limited, but it is **off** until an independent review approves it and the owner activates it.

**Why are NCTB books not shown?**

- Their pages say "All rights reserved". We drafted a permission request (`docs/rag/NCTB-PERMISSION-REQUEST.md`).
- The 162 PDFs are processed locally but hidden from learners, and never sent to OpenAI.

## Mobile requirements

**Which native features (§2.5)?**

1. **Local storage and offline caching:** downloaded books are readable with no backend, as shown in the demo.
2. **Camera and image picker** (`image_picker`), with system permission prompts and a denied-state explanation.

We also use deep linking (`adhyay://app/<tab>`).

**Does the photo feature use AI?**

- No. The photo stays on the device and is labelled "awaiting AI image support". We did not claim image understanding without evaluating it.

**Responsive and accessible?**

- Golden tests at 320 dp with 200% text, at 390 light and dark, in landscape, and on tablet.
- Contrast tests, 48 dp tap targets, and semantic labels.
- Reduced motion is honoured.

**Release APK?**

- The build refuses to produce a "release" without the owner's key (`android/key.properties`). A debug-signed release build is possible only with an explicit test flag and is labelled TEST.
- A signed APK needs the team's own key (`docs/release/android.md`).
- A release build accepts only an HTTPS API and ignores the Auth Emulator, so it runs the bundled demonstration book. The classroom demo uses a **debug** APK against the local backend through `adb reverse` ([`docs/release/INSTRUCTOR-BUILDS.md`](../release/INSTRUCTOR-BUILDS.md)).

## Process

**How did you work with Git?**

- Feature branches and conventional commits; the full history is on `dev` and one `dev → main` pull request is open.
- The intended flow is reviewed pull requests into `dev` ([CONTRIBUTING.md](../../CONTRIBUTING.md)). **Be honest:** say how many reviewed pull requests actually exist on the day.

**How should each member prepare for the viva?**

- Each member must be able to explain the parts they present. Prepare by reading:
  - `docs/architecture/README.md`;
  - the module you own;
  - its tests.

**Biggest technical challenges (report §7.4 asks for 3):**

1. Printed-page citations versus PDF page index (page labels, `route_to_page`).
2. Bangla OCR quality on scanned NCTB books (Tesseract `ben`, a quality gate, and 614 pages flagged for review).
3. Banglish retrieval without hallucination: frozen evaluations, a per-passage evidence gate, and source-verified terminology.
4. Streaming answers safely: SSE with idempotency keys and recovery after the backend restarts.

## More likely questions (Phase E-02)

**Draw the architecture in one sentence.**

- Flutter app → HTTPS/JSON API (FastAPI) → PostgreSQL for books, rights, sessions, practice and the spend ledger.
- Retrieval runs in the API (BM25 plus vectors). Only the API holds the OpenAI key.
- Firebase Authentication issues identities; the API verifies every token.

**What is RAG here, step by step?**

1. Scope: the learner's book and chapters only.
2. Retrieve passages by hybrid search (4 in live mode, as evaluated; the classroom demo uses 2).
3. Evidence gate: no matching passage means no model call.
4. The model writes at most 4 short claims, each citing passage IDs.
5. Each claim is checked (rules, then the semantic check).
6. Only claims that pass are shown, with numbered citations to the printed page.

**What exactly does "checked" mean? Is the answer guaranteed correct?**

- No guarantee. Each sentence passed deterministic checks, and a model check that had to quote its supporting sentence verbatim. Checks can miss mistakes, which is why every claim links to its page.
- The app says "checked against the cited pages", never "verified correct".

**What happens when the AI cannot answer safely?**

- Five labelled states:
  - A, a checked AI explanation;
  - B, the textbook's own words;
  - C, not found;
  - D, AI temporarily unavailable;
  - E, usage limit reached.
- Budget, limits, provider errors, timeouts and truncated replies all end in B, D or E, never in an error message.

**How do you stop a bill running away?**

- A PostgreSQL ledger reserves each answer's worst case before any call, under one lock. It enforces total, monthly, per-learner (24 h), daily-attempt and concurrency limits.
- If the ledger is unreachable, nothing is sent.
- The provider dashboard is only a backup alert.

**Can a student bypass the limits by opening new sessions?**

- No. The spending session is defined on the server: the authenticated learner over the last 24 hours, measured by database time.

**How is the database designed?**

- PostgreSQL with Alembic migrations, 18 tables in five groups:
  - curriculum and sources (revisions, chapters, pages, blocks);
  - rights (grants, reviews);
  - tutor (sessions, turns, issued citations);
  - practice and progress;
  - spending (`provider_spend`, `ai_spend`).
- The ER diagram is generated from the models, and a test fails if it drifts.

**How do you know a learner can't read another learner's data?**

- Every query is scoped by the verified Firebase UID, never by a client-sent ID; another learner's object returns 404.
- Isolation tests check it (for example `test_learners_cannot_access_each_others_objects`).

**What is a "grant" and why does it matter?**

- A recorded permission per book and use: local processing, student display, redistribution, and third-party AI with named processors.
- No grant means the feature is off for that book. Grants are re-checked after an answer is generated, before it is stored or shown.

**How do you defend against prompt injection from a textbook page?**

- Excerpts are sent as data, with instructions to ignore any instructions inside them.
- Output is schema-validated, every citation must exist, and every claim is checked. Text inside a page cannot make an unsupported claim appear.

**Why are retries switched off for live answers?**

- A retried call can be billed twice, and the textbook answer is always available. The learner can press Try again: the idempotency key returns the saved answer instead of asking twice.

**How did you evaluate it, and who checked the evaluation?**

- The configuration was calibrated on development sets, frozen with hashes, and a separate 175-claim set was run once. Then 30 live questions were run end to end.
- Everything was re-derived offline afterwards.
- **It was built and checked by the same AI-assisted process; an independent review is still pending.** Say so plainly.

**What are the main limitations?**

- Self-authored test content only, with small samples.
- Some correct Bangla answers fall back to excerpts (number words, synonyms).
- Hash-embedder retrieval misses some paraphrases.
- No physical-device test yet, and no production Firebase or HTTPS deployment.

**What would you do with one more month?**

- Independent review and activation.
- Number-word and synonym handling in Bangla, evaluated on a fresh held-out set.
- A real embedder.
- Production Firebase and HTTPS, then NCTB books once permission is granted.

