# Adhyay AI: final presentation (CSE 464)

**Format:** 16 slides, about 15 minutes, plus a 10-minute live demo and Q&A. Each slide has its on-screen content and speaker notes.

**Honesty rules for the whole talk:**

- All book content shown is **self-authored demonstration material, not NCTB**.
- Answers in the live demo are **prepared excerpts from the deterministic tutor**, labelled in the app. They are not new AI generation.
- Real OpenAI calls happened only in **recorded, capped evaluations**: 28 Nov 2026 (30 calls), and QA-01-R5 on 4 Dec 2026 (verifier benchmark plus 30 live end-to-end questions). Live generation is **off** in the demo unless it has been independently reviewed and explicitly activated.
- The QA-01-R5 results were produced and checked by the same AI-assisted engineering process that built the system. They are **not** an independent verification.

Figures: [evaluation](../evaluation/README.md) and [testing](../testing.md).

---

### 1. Title

**Adhyay AI (অধ্যায়)**, read your textbook, ask with citations. CSE 464 Mobile App Development, East Delta University, Fall 2026. Team: *[names and roles]*.

*Notes:* one sentence on what the app does. Name the team.

### 2. The problem

- Bangladesh secondary students (Classes 6–10) learn from NCTB textbooks, often without a tutor at home.
- General chatbots answer confidently from the internet, not from the student's book, and invent facts.
- Many students type Bangla in Latin letters (Banglish) or mix English science words into Bangla.

*Notes:* the risk is a wrong answer that sounds right. The student cannot check it.

### 3. Why Adhyay exists

**Learn from the page, not from guesses.**

- Every answer cites the exact printed page of the student's own book.
- If the book does not say it, Adhyay says so.

### 4. Objectives and target learners

| Objective | Measure in this project |
|---|---|
| Grounded answers with citations | Citation verifier: every quoted span must match the page |
| Honest abstention | Off-topic and unsupported questions refused before generation |
| Bangla, English and Banglish | Separate evaluation sets per script |
| Works offline for reading | Downloaded book readable with no backend |
| Accessible on cheap phones | 320 dp, 200% text, dark mode, screen reader |

**Learners:** Class 6–10 students, Bangla and English medium.

### 5. Jamdani design

- Named after Bangladesh's woven muslin: an indigo ground, marigold threads, and diamond motifs as progress knots.
- A signature "cut paper" surface (ink outline and hard shadow), used only for what a screen is about.
- Typography:
  - Anek Bangla for headings;
  - Inter and Noto Sans Bengali for the interface;
  - Tiro Bangla for textbook passages.
- Contrast is verified by tests (4.5:1 for text, 3:1 for edges); every motif is decorative and repeated as text.

*Show:* `docs/design/figma/screens/06-teacher/teacher-answer__390-light.png` and the dark variant. Figma file: *[View link once built]*.

### 6. Flutter architecture

- Feature-first layout:
  - `lib/features/{account, curriculum, home, reader, tutor, practice}`;
  - `lib/core/{api, auth, content, photo, progress, settings}`.
- **Riverpod 3** throughout, with providers for repositories, controllers and settings; no app-wide `setState`.
- **go_router** with an auth redirect; deep links `adhyay://app/<tab>`.
- **Dio** client: ID-token interceptor, idempotency keys, a typed `ApiException`, and HTTPS enforced in release.

*Diagram:* `docs/architecture/README.md`.

### 7. Backend and authentication

- **Firebase Authentication** (email and password, password reset, persistent session) handles identity.
- A **FastAPI + PostgreSQL** backend verifies the Firebase ID token on every request (Firebase Admin).
- Learner isolation: every row is keyed by the verified UID, never by a client-sent ID. Reviewed in Phase 0H.
- The demo uses the **Firebase Auth Emulator**. A production Firebase project is an owner decision.

### 8. PDF integrity and offline reading

- The original PDF page is shown beside the text. Its SHA-256 checksum is verified before display.
- Citations use the **printed page number** (top or bottom of the page), not the PDF index.
- Download a book: verified records plus the PDF, stored per learner, readable offline, and removed at sign-out.

### 9. AI Teacher architecture

```
Question → scope (class, book, chapters) → hybrid retrieval → evidence gate
         → [enough evidence?] —no→ honest refusal (no model call)
                               —yes→ tutor (OpenAI Responses API, strict JSON) → claim, number
                                     and citation verification → stream to the app (SSE)
```

- The OpenAI key lives only on the server; requests use `store: false`.
- A spending ledger reserves the worst case before each call and fails closed.

### 10. Hybrid retrieval and citation verification

- BM25 (with Bangla stems) plus dense vectors (Qdrant), fused by reciprocal rank (RRF).
- **Evidence gate:** at least 75% of the question's topics must appear in **one** passage; comparisons need both items in one sentence.
- **Verifier:** each cited span must match the page text exactly, and arithmetic is recomputed, so an invented number or a wrong sum is rejected.
- **Semantic check (QA-01-R4/R5):** after the rules, `gpt-5.4-mini` judges each generated sentence against its cited excerpt and must quote the supporting sentence word for word. A rule contradiction is final; a failed or missing check never counts as support.
- **Frozen benchmark (175 self-authored claims, run once):** 0/83 contradictions and 0/25 unsupported claims accepted; 58/67 correct claims accepted.
- **Live end-to-end (30 questions):** 16 AI answers and 3 textbook-excerpt answers, all correct; 8 correct refusals; 3 unnecessary refusals; 0 unsupported sentences shown; 0 fabricated citations.

### 11. Banglish evaluation (honest numbers)

All sets are self-authored and frozen before scoring.

| Frozen set | B2 baseline kept / refused | Final kept / refused |
|---|---|---|
| B3-R2 final set (22 supported / 20 unsupported) | 3 / 18 | **6 / 20** |
| B3 remediation held-out set (23 / 22) | 12 / 21 | **12 / 22** |
| Instructor demo script | 25/25 | **25/25** |

- The bilingual terminology was learned from the parallel English and Bangla demo books. Only pairs the source names itself (title, definition or loanword) are used: 52 terms.
- **Limitation:** about 3 of 4 supported Banglish questions in the final set are still refused. Refusal is the safe failure.

### 12. Security and privacy

- No secrets in Git; `.env` and keystores are git-ignored, and the OpenAI key is server-only.
- Release builds refuse plain `http://` and ignore the Auth Emulator.
- Inputs are validated on the client and server; passwords are handled by Firebase Auth.
- Photos stay on the device; nothing is uploaded or analysed.
- NCTB textbooks stay hidden and are never sent to OpenAI until permission is granted.

### 13. Testing

- **Backend:** 460 pytest tests, all passing.
- **Flutter:** 335 unit, widget and golden tests passing, plus 3 opt-in live tests (skipped).
- **Device journeys** on the Android 16 emulator and iOS simulators (iPhone and iPad).
- Goldens at 320 dp at 200% text, 390 light and dark, landscape, and tablet.
- Retrieval evaluations with frozen, hashed datasets.

### 14. Live demo

See `docs/demo/runbook.md`: 16 steps, about 10 minutes, on the Android emulator, with the iPad for the tablet layout.

### 15. Limitations (say them plainly)

- All demo content is self-authored; **NCTB integration waits for NCTB's written permission**.
- Live answers in the demo are **prepared excerpts**. Real OpenAI generation was evaluated once (recorded on 2026-11-28) and is not run live.
- Banglish recall is limited; many valid Banglish questions are refused.
- Photos are not understood by AI yet.
- No production deployment, production Firebase or signed store release. **General production reliability is not established.**
- Testing used emulators and simulators only; there were no physical-device runs.

### 16. Future work

- NCTB books after permission: OCR (already done locally for 162 PDFs), verified printed pages, then indexing.
- Teacher-reviewed terminology and evaluation sets.
- Production Firebase and an HTTPS API; a signed Play Store build.
- Image questions with on-device OCR, after evaluation.
