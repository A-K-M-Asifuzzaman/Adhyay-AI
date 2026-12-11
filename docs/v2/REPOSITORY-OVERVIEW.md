# Adhyay AI (অধ্যায়) — V2 Repository Overview & Architecture Guide

> **Core Thesis:** *"Learn from the page, not from guesses."*
> Adhyay AI is a curriculum-grounded, Bengali-first educational AI platform for Bangladeshi students in **Classes 6–10**, combining official 2026 NCTB textbooks, local multilingual retrieval-augmented generation with strict excerpt verification, a deterministic mathematics engine, personalized learning tools, and the Aurora 3.0 Flutter interface.

---

## 1. Implementation & Verification Matrix (Honest Status)

| Capability | Status | Verification Basis |
|---|---|---|
| **Official 2026 NCTB Corpus & Indexing** | **Completed** (`feature/n01-nctb-corpus`, `e9a5ae5`) | 162 unique official PDFs (264 listings), **160** processed (`89,384` PostgreSQL blocks, `65,116` green Qdrant vectors); 2 safety-refused link-only (interactive PDF form gate). |
| **Grounded AI Teacher & 8 Learning Modes (R-01–R-03)** | **Completed on backend** (`feature/v2-next-phase`) | 1,134 backend tests + 136 I-01A targeted closure tests + **38/38** live NCTB API checks (`scripts/eval/i01a_live_api.py`). R-03 holdout: 50/65 frozen (51/65 with `s031` errata). |
| **Conversations, History, Feedback & Server Cancel (R-03)** | **Completed on backend; UI wiring pending** | Verified via `test_r03_conversations.py` & live API 38/38; Flutter UI integration spec ready in `docs/v2/r03/FRONTEND-INTEGRATION.md`. |
| **Aurora 3.0 Flutter Application (U-01–U-02E)** | **Completed (fixture-tested)** (`feature/aurora-v3-ui`, `0a89830`) | `flutter analyze` 0 issues; **578** non-golden regression tests; **66/66** visual goldens; **4/4** live-backend Flutter HTTP tests against demo stack. 22/23 active screens migrated (`ConnectScreen` intentionally preserved). |
| **Practice, Timed Exams, Planner, Flashcards, Notes, Analytics** | **Working on self-authored demonstration bank only** | **NCTB library database currently has 0 practice questions** (`adhyay_i01a_library_test`: 0 vs `adhyay_i01a_live`: 6 demo questions). Reviewed NCTB question bank is planned (Q-01). |
| **Combined Unified Application (Backend + UI + NCTB)** | **Pending owner approval** (`integration/i01a`) | Non-mutating `git merge-tree` confirms **0 file conflicts** and linear migrations `0001–0020`; live UI-driven journeys (`docs/v2/i01a/LIVE-E2E-TEST-PLAN.md`) run after branch creation. |
| **AppLink SMS / USSD Omnichannel (H-01)** | **Provider-blocked (`H01C_PROVIDER_BLOCKED`)** (`feature/appquest-omnichannel-learning`, `9b90107`) | API credentials accepted (`subscription/query-base` → `S1000`), but subscriber registration fails on AppLink's side (`E1951`, escalated). **SMS and USSD are NOT operational.** Outbound sending stays off. |

---

## 2. Complete Technology Stack

- **Mobile Client (`apps/mobile/`)**: Flutter 3.44 / Dart 3.12, Riverpod state management, GoRouter stateful 5-tab shell, Dio HTTP client with Firebase ID-token interceptor, bundled `Inter`, `Hind Siliguri`, `Noto Sans Bengali`, and `TiroBangla` fonts, local PDF rendering & SHA-256 verification, on-device photo capture & OCR, local speech/TTS controls.
- **Backend API (`services/api/`)**: FastAPI 0.141 (Python 3.12), SQLAlchemy + Alembic (linear migrations `0001–0020`), Pydantic v2, SSE turn streaming, deterministic SymPy/exact math solver, FSRS spaced-repetition scheduler, mastery & study-plan engines.
- **Data Stores**: PostgreSQL 16 (relational curriculum, learner-scoped grants, conversations, feedback, practice & study state) + Qdrant (`adhyay-qdrant` Docker container with persistent volume holding `65,116` real textbook vectors and `65,648` evaluation vectors).
- **Local Open-Weights AI/ML Pipeline (Zero External Textbook Transmission)**:
  - Embedding: `Qwen/Qwen3-Embedding-0.6B` (pinned snapshot `97b0c614...`)
  - Reranker: `BAAI/bge-reranker-v2-m3` (pinned snapshot `953dc6f6...`)
  - Entailment / Verification: `MoritzLaurer/mDeBERTa-v3-base-xnli-multilingual-nli-2mil7` (pinned snapshot `b5113eb3...`)
- **Authentication**: Firebase Authentication (local Firebase Auth Emulator on `:9099` for development/integration).

---

## 3. System Architecture & Data Pipelines

### High-Level Architecture
1. **Flutter Aurora 3.0 Client** communicates over HTTPS/HTTP with `Authorization: Bearer <Firebase ID Token>` and `Idempotency-Key` headers.
2. **FastAPI `/v1` Service** verifies tokens, enforces per-learner book grants and isolation (`404` on any cross-learner ID), streams grounded tutor turns over SSE (`start → retrieving → verifying → answering → citation → delta → complete`), grades assessments server-side, and manages FSRS flashcards, study plans, and notes.
3. **NCTB Document-Processing Pipeline**: Official 2026 PDFs are inspected through a safety gate (rejecting interactive form PDFs), segmented into chapter/page/block records (`89,384` blocks), hashed (SHA-256 for on-device learner library verification), and embedded into Qdrant (`65,116` points). Personal learner PDFs remain strictly on-device and are never uploaded.
4. **Advanced Multilingual RAG & Verification**:
   - Hybrid/multilingual retrieval across English, Bangla, and Banglish queries, with multi-part question decomposition and length-sorted reranking.
   - Strict excerpt verification (`verified_excerpt`): claims and learning-mode items must trace directly to exact textbook sentences or deterministic math engine steps; unsupported queries trigger honest abstention (`not_found` / `unsupported`).

---

## 4. AI Teacher Capabilities & 8 Learning Modes

Advertised dynamically via `GET /v1/capabilities` → `data.tutor_modes`:
1. **`explain`** — Verified textbook excerpts with exact printed-page citations.
2. **`explain_simply`** — Simplest defining sentence plus example sentence when present on the page.
3. **`deep_dive`** — Full informative explanation with cause/effect labels and neighbouring page blocks.
4. **`step_by_step`** — Deterministic math engine steps and exact answer, or ordered passage steps for text.
5. **`guide_me`** — Progressive hints (`reveal: "on_request"`) withholding the full answer until requested.
6. **`summarize`** — Concise key sentences per verified source as revision notes.
7. **`test_me`** — Fill-in-the-blank check cut from the textbook sentence (`reveal: "after_attempt"`), grading the learner's reply via `follow_up_to`.
8. **`correct_understanding`** — Evaluates a learner's statement (`disagree` / `support` / `not_directly_stated`) against the exact textbook sentence.

Additional R-03 backend services (documented in `docs/v2/r03/FRONTEND-INTEGRATION.md`):
- Contextual follow-ups over prior verified evidence (`follow_up_to`).
- Learner-scoped conversation history (`GET /v1/tutor/sessions`), scope restoration (`GET .../sessions/{id}`), rename (`PATCH`), and irreversible delete (`DELETE`).
- Per-answer feedback upsert & delete (`POST/DELETE /v1/feedback`).
- Server-side turn cancellation (`POST /v1/tutor/sessions/{id}/cancel`, returning `409 cancelled` and preserving learner draft).

---

## 5. Aurora 3.0 Flutter Application Features (U-01–U-02E)

- **Design System (`apps/mobile/lib/design/aurora/`)**: Deep Forest (`#092E28`), Emerald (`#10B981`), Lime (`#BDEB75`), Soft Ivory (`#F6F8F3`), Midnight (`#101815`), Violet (`#8B7CF6`), Amber (`#F5BE62`); accessible light/dark themes; bilingual `Inter` + `Hind Siliguri` + `TiroBangla` typography; reduced-motion & lightweight modes.
- **5-Tab Adaptive Shell (`U-02A`)**: `Home | Learn | AI Teacher (featured center) | Practice | Profile` with bottom navigation on phones and persistent navigation rail on tablets.
- **Core Workspaces**:
  - **Home (`U-01`)**: Personalized greeting, continue learning, study plan, mastery overview, quick AI Teacher & Snap & Solve access.
  - **AI Teacher (`U-02B`)**: Curriculum-grounded conversation UI, expandable evidence cards & `SourcePageScreen`, guided `PhotoQuestionScreen` (Snap & Solve), deterministic `MathSolverScreen`.
  - **NCTB Library & Reader (`U-02C`)**: Learn dashboard, Classes 6–10 official catalogue, My Library, private local PDF import, chapter journey (`AtlasMap`), immersive `ReaderScreen` with split-pane tablet TOC and Reader-to-AI Teacher handoff.
  - **Practice Arena & Study Suite (`U-02D`)**: Interactive MCQ/T-F/Fill/Short/Numeric practice, server-authoritative timed exams, mistake review, `AuroraChartContainer` analytics & mastery insights, daily/weekly study planner, FSRS flashcards, and offset-preserving notes & highlights (currently exercised on the self-authored demonstration bank).
  - **Launch, Auth, Onboarding & Profile (`U-02E`)**: Bilingual launch reveal, email/password sign-in/registration/recovery, 4-step progressive onboarding (`/profile/onboarding`), and 6-section Student Profile & Settings hub with strict `signOutAndForget` learner isolation.

---

## 6. Branch Responsibilities & Worktree Map

| Branch | Worktree | Responsibility |
|---|---|---|
| `main` / `dev` | Remote baseline | Protected baseline (`origin/dev` at `2150c28`, `origin/main` at `5740ffa`). Unfinished work is never merged into `main`. |
| `feature/n01-nctb-corpus` | `Adhyay-AI-n01` | NCTB 2026 PDF corpus pipeline, SHA-256 registry, Qdrant embedding & index verification (`e9a5ae5`). |
| `feature/v2-next-phase` | `Adhyay-AI-next` | Advanced RAG (R-01–R-03), learning modes, conversation/feedback/cancel APIs, I-01A integration readiness & ops scripts. |
| `feature/aurora-v3-ui` | `Adhyay-AI-ui` | Aurora 3.0 design system, 5-tab shell, and U-01 through U-02E Flutter screens, tests, goldens & motion captures (`0a89830`). |
| `feature/appquest-omnichannel-learning` | `Adhyay-AI-v2` | AppLink SMS/USSD integration, callback edge, and H-01B/H-01C provider escalation evidence (`9b90107`, provider-blocked). |
| `feature/phase-e-03-academic-release` | `Adhyay-AI-phase-e03` | Protected RC3 academic instructor demonstration release (`7f1dcae`). |

---

## 7. Installation, Development Environment & External Assets

External assets intentionally excluded from Git (see `docs/v2/i01a/STARTUP.md` for exact paths and commands):
- **PostgreSQL 16 cluster** (`v2-f02`, port `55480`) + disposable integration databases (`adhyay_i01a_live`, `adhyay_i01a_library_test`, carrying `COMMENT ON DATABASE ... IS 'adhyay-disposable-test-database'`).
- **Qdrant Docker container** (`adhyay-qdrant` on `127.0.0.1:6333`) with persistent named volume (`65,116` library points, `65,648` fixture points).
- **Pinned Hugging Face / local model snapshots** (`Qwen3-Embedding-0.6B`, `BAAI/bge-reranker-v2-m3`, `mDeBERTa-v3-base-xnli-multilingual-nli-2mil7`) stored under `~/Library/Application Support/Adhyay/models/` and `~/.cache/huggingface/hub/`.
- **NCTB PDF blob store** (`n01-library/blobs`, verified by `docs/v2/nctb/nctb-corpus-registry-2026.json`) and private Firebase/AppLink credentials (mode 600 outside Git).

### Quick Health Check & Local Integration Startup
```sh
# 1. Read-only health check (starts/stops nothing; exit 0 when all services & Qdrant counts are healthy)
scripts/ops/check_services.sh

# 2. Start isolated integration stack (Auth Emulator :9099, Demo API :8000, NCTB Library API :8301)
scripts/ops/start_integration_stack.sh
```

---

## 8. Testing Instructions

```sh
# Backend lint, formatting & regression suite (disposable test database required)
ruff check services scripts
ADHYAY_TEST_DATABASE_URL=postgresql+psycopg:///adhyay_next_test pytest -q

# Live NCTB library API verification (38 checks, two emulator learners)
python -m scripts.eval.i01a_live_api --api http://127.0.0.1:8301 \
  --database adhyay_i01a_library_test --out /tmp/i01a_live.json

# Flutter static analysis, full non-golden suite, and Aurora 3.0 visual goldens
cd apps/mobile
flutter analyze
flutter test -j 1 --exclude-tags golden
flutter test -j 1 test/visual/aurora_v3_u02e_goldens_test.dart \
  test/visual/aurora_v3_u02d_goldens_test.dart \
  test/visual/aurora_v3_u02c_goldens_test.dart \
  test/visual/aurora_v3_u02b_goldens_test.dart \
  test/visual/connect_goldens_test.dart

# Flutter live-backend tests (4 HTTP tests against :8000 + Auth Emulator :9099)
flutter test test/live --dart-define=ADHYAY_LIVE=true --dart-define=ADHYAY_LIVE_DB=adhyay_i01a_live
```

---

## 9. Current Limitations & Development Roadmap

### Known Limitations (Accurately Preserved)
- **Zero NCTB practice questions**: Practice, timed exams, planner, flashcards, and analytics currently operate on the self-authored demonstration bank until the reviewed NCTB question bank (Q-01) is built.
- **20-learner concurrent latency**: p95 is 7.4 s (burst) and 8.3 s (sustained) against the 6 s target due to single-GPU reranker saturation (tracked for P-01); a contested-load 504 timeout was also observed during concurrent heavy evaluation.
- **Single-process turn cancellation**: In-memory cancel tracking requires a shared registry before multi-worker deployment.
- **RAG & OCR edge cases**: False-premise substitutions, negation scope ("cannot with a ruler"), and weak Arabic-script OCR in Islamic Studies.
- **AppLink**: Subscriber registration (`E1951`) is provider-blocked and escalated; SMS and USSD are not live.

### Development Roadmap
1. **I-01A Unified Integration (`integration/i01a`)**: Owner-approved merge of Backend + Aurora 3.0 UI (`0a89830`) + NCTB (`e9a5ae5`), followed by full live UI E2E runs (`docs/v2/i01a/LIVE-E2E-TEST-PLAN.md`).
2. **I-01B AI Teacher Frontend Wiring**: Connect `AuroraLearningModeSelector`, `Answer.study` reveal rules, conversation history/restore/rename/delete, per-answer feedback, and server-side cancel in Flutter.
3. **P-01 Performance & Scale**: Optimize GPU reranker batching/concurrency to bring 20-learner p95 under 6 s and externalize cancellation state.
4. **Q-01 Reviewed NCTB Practice Bank**: Source-grounded, teacher-approved MCQ, T/F, Fill-in-the-blanks, Numerical, and Short-answer banks linked to NCTB revisions.
5. **Future V2 Modules**: Interactive Science Laboratories, Mathematical Playground, Curriculum Knowledge Graph, Gamification Engine, and Teacher Workspace.
