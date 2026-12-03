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
- Real generation was evaluated once, on 2026-11-28 (30 calls), and recorded in [`docs/evaluation/README.md`](../evaluation/README.md). No further calls were authorised for the demo.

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
- A standalone release also needs a production Firebase project and an HTTPS API; the demo build is a labelled profile build against the local backend.

## Process

**How did you work with Git?**

- Feature branches and conventional commits, with an `integration/unified` integration branch.
- Feature branches, conventional commits and reviewed pull requests into `dev` and `main` ([CONTRIBUTING.md](../../CONTRIBUTING.md)).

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
