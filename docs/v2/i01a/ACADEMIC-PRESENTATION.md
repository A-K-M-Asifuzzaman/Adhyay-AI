# Academic Project Presentation & Live Demonstration Plan (I-01A)

**Scope:** Five-presenter academic project defense for **Adhyay AI V2** (Classes 6–10 Bangladeshi curriculum).
**Boundary:** **Excludes AppLink** (keep AppLink strictly in the separate AppQuest hackathon track; see [HACKATHON-DEMO.md](HACKATHON-DEMO.md)). Every capability shown must reflect verified system behavior, with explicit separation between the real 160-book NCTB library and the self-authored demonstration practice bank.

---

## Pre-Presentation Readiness Checklist

1. External SSD `/Volumes/ssd(mac)2` connected; run `scripts/ops/check_services.sh` → `exit 0`.
2. Run `scripts/ops/start_integration_stack.sh` → confirms `:9099` (Auth Emulator), `:8000` (demo practice API on `adhyay_i01a_live`), and `:8301` (real NCTB library API on `adhyay_i01a_library_test`, read-only Qdrant `65,116` points green).
3. Run one warm-up AI Teacher query on `:8301` before presenting (idle first-turn latency ~1.6 s; avoid background CPU/GPU workloads during the defense).
4. Keep the integrated Flutter build (`integration/i01a` once authorized) connected to `:8301` for NCTB textbooks and AI Teacher, and clearly identify `:8000` / demonstration-bank screens when demonstrating Practice, Exams, Planner, Flashcards, and Analytics.

---

## Five-Presenter Structure

### Presenter 1 — Project Overview & System Architecture
- **Problem statement:** Bangladeshi Classes 6–10 students face hallucinating generic chatbots, language friction across Bangla/English/Banglish, and disconnected textbook reading vs. practice tools.
- **Core thesis:** *"Learn from the page, not from guesses"* — source-grounded tutoring, verified textbook citations, learner-scoped privacy, and Bengali-first UX.
- **Architecture walkthrough:** Flutter Aurora 3.0 client ↔ FastAPI `/v1` API ↔ PostgreSQL 16 (relational curriculum, grants, conversations, study state) + Qdrant (vector retrieval) + local open-weights models + Firebase Auth (emulator locally).
- **Honest scope statement:** Highlight what runs 100% locally with zero paid external LLM API calls, and state clearly that practice/exams currently use a self-authored demonstration bank while NCTB question banks are a planned reviewed phase (Q-01).

### Presenter 2 — NCTB Dataset & Document-Processing Pipeline
- **Corpus scale (`docs/v2/i01a/textbook-availability.json`):**
  - **162** unique official 2026 NCTB PDFs (264 catalogue listings across Classes 6–10).
  - **160** processed and indexed (`89,384` structured text blocks in PostgreSQL; `65,116` verified passage vectors in Qdrant, `status: green`).
  - **2** books kept as `official_link` only (Class 6 Sanskrit and Class 9–10 History of Bangladesh & World Civilization) because the safety gate rejects interactive PDF form content.
- **Learner-scoped library & provenance:** Official PDF downloaded and SHA-256 hashed on-device; server grants access only when the fingerprint matches; wrong hashes refused (`404`/`409`); personal local PDFs never uploaded.
- **Honest data limitation:** Arabic-script OCR in Islamic Studies remains weak; no claims of 100% OCR perfection.

### Presenter 3 — Advanced AI/ML & Grounded RAG Architecture
- **Local three-stage pipeline (zero external textbook transmission):**
  1. Multilingual embeddings: `Qwen3-Embedding-0.6B` (pinned local snapshot) + Qdrant retrieval.
  2. Cross-encoder reranking: `BAAI/bge-reranker-v2-m3` (pinned local snapshot).
  3. Natural-language entailment verification: `mDeBERTa-v3-base-xnli-multilingual-nli-2mil7` (pinned local snapshot).
- **Zero-hallucination verification guarantee:** Every displayed claim and learning-mode item is verified against exact textbook excerpts (`verified_excerpt`), or the system abstains honestly (`not_found`/`unsupported`).
- **8 Differentiated Learning Modes (`R-02`/`R-03`):** Explain, Explain Simply, Deep Learning, Step-by-Step (plus deterministic mathematics solver), Guide Me (progressive hints withholding the answer until asked), Summarize, Test Me (fill-in-the-blank + graded reply), and Correct My Understanding.
- **Honest evaluation & limits:** Share R-03 holdout accuracy (50/65 frozen; 51/65 with `s031` errata note in `docs/v2/r03/ERRATA.md`), known limits (false-premise substitutions, negation scope), and 20-learner p95 GPU reranker saturation (7.4 s burst / 8.3 s sustained vs 6 s target — queued for P-01).

### Presenter 4 — Backend, Databases & Personalized Learning Algorithms
- **FastAPI `/v1` & OpenAPI contract:** Additive contract (`contracts/openapi.yaml`), strict envelope/error schema, idempotency keys, SSE turn streaming (`start → retrieving → verifying → answering → citation → delta → complete`).
- **Linear PostgreSQL schema (`0001–0020`):** Migration round-trip safety, R-03 conversation persistence/rename/delete, per-answer feedback upsert (`POST/DELETE /v1/feedback`), and server-side turn cancellation (`POST .../cancel` returning `409 cancelled`).
- **Security & learner isolation:** Strict per-learner scoping (`404` on any cross-learner session, turn, feedback, or cancel probe — verified across two independent test learners); instant revocation enforcement (`403`/`404`).
- **Personalized study algorithms (currently exercised on the demonstration question bank):**
  - FSRS spaced-repetition flashcard scheduling.
  - Probabilistic mastery estimation (explicitly distinguishing insufficient evidence from low mastery).
  - Adaptive daily/weekly study planner with skip/reschedule/overflow handling.
  - Server-authoritative timed examination state.
  - **Explicit caveat:** `adhyay_i01a_library_test` currently has **0** NCTB practice questions (`adhyay_i01a_live` has 6 demonstration items); reviewed NCTB question banks are planned in Q-01.

### Presenter 5 — Flutter Aurora 3.0 Application, Live Demo & Verification
- **Aurora 3.0 Design System (`0a89830`, U-01 through U-02E):** Deep Forest / Emerald / Soft Ivory / Midnight palette, bilingual `Inter` + `Hind Siliguri` + `TiroBangla` typography, 5-tab adaptive shell (bottom bar on phones, navigation rail on tablets), reduced-motion and lightweight Android support, and 22/23 active screens migrated.
- **Live Demonstration Sequence (prioritizing real NCTB textbooks):**
  1. **Launch, Auth & Onboarding:** Show Aurora 3.0 launch reveal, Sign-in (EN/BN switch), and 4-step guided curriculum setup.
  2. **Real NCTB Library & Reader:** Browse Classes 6–10 official catalogue → open Class 7 English *Science* → navigate chapters and read textbook pages → tap **Ask AI Teacher**.
  3. **English Grounded Answer & Citation Navigation:** Ask *"What is global warming?"* → inspect verified citation → open exact textbook source page → return to conversation.
  4. **Contextual Follow-up & Multi-Part Retrieval:** Follow up with *"Explain that more simply"* (same page, `explain_simply`), then ask *"What is global warming and which diseases of plants are caused by fungi?"* (cites both page 175 and page 8).
  5. **Bangla, Banglish & Learning Modes:** On Class 9 Bangla *Chemistry* ask *"অবস্থান্তর মৌল কাকে বলে?"* and Banglish *"obosthantor moul kake bole?"*; demonstrate **Test Me** (*"অবস্থান্তর মৌল নিয়ে আমার পরীক্ষা নাও।"* + graded reply), **Guide Me** (hints first, answer only on request), and **Correct My Understanding** (*"আমার মনে হয় নিউট্রন ধনাত্মক আধানযুক্ত।"*).
  6. **Deterministic Math Solver:** Solve `2x + 5 = 17` step-by-step (`x = 6`) with exact engine verification.
  7. **Practice, Exams, Planner, Flashcards & Analytics (explicitly labeled Demonstration Bank):** Show Practice Arena, interactive grading & explanation, study planner, FSRS flashcards, and analytics dashboard — explicitly stating these run on the self-authored demonstration question bank rather than NCTB items.
  8. **Profile, Accessibility & Privacy:** Show Bangla Dark Mode, reader typography sync, revocable online voice consent, and clean sign-out isolation.
- **Verification Evidence Summary:**
  - Backend: 1,134 pytest tests (plus 136 targeted re-verified on I-01A closure), Ruff clean, linear migrations `0001–0020`, `38/38` live NCTB API checks passing.
  - Frontend: `flutter analyze` 0 issues, `578` non-golden Flutter tests + `66/66` visual goldens + `4/4` live-backend Flutter HTTP tests passing.
  - Non-mutating `git merge-tree` confirms 0 file conflicts across Backend (`e9f02e6`), UI (`0a89830`), and NCTB (`e9a5ae5`).
