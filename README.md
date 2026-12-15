<div align="center">

<img src="docs/design/store/icon-512.png" width="96" alt="Adhyay app icon">

# Adhyay AI · অধ্যায়

**Read your textbook. Ask with citations.**

A Flutter learning app for Class 6–10 students in Bangladesh. The AI Teacher answers only from the student's own book, cites the exact printed page, and says so honestly when the book does not have the answer.

[![CI](https://github.com/A-K-M-Asifuzzaman/Adhyay-AI/actions/workflows/ci.yml/badge.svg)](https://github.com/A-K-M-Asifuzzaman/Adhyay-AI/actions/workflows/ci.yml)
![Flutter](https://img.shields.io/badge/Flutter-3.44-02569B?logo=flutter)
![Dart](https://img.shields.io/badge/Dart-3.12-0175C2?logo=dart)
![FastAPI](https://img.shields.io/badge/FastAPI-0.141-009688?logo=fastapi)
![PostgreSQL](https://img.shields.io/badge/PostgreSQL-16-4169E1?logo=postgresql)
![Firebase Auth](https://img.shields.io/badge/Firebase-Auth-FFCA28?logo=firebase)

<img src="docs/media/walkthrough.gif" width="300" alt="Animated walkthrough: sign in, choose a class, read, ask the AI Teacher, open the cited page, refusal, practice, results, progress, offline reading, photo question">

</div>

---

## 15 December academic showcase

| | Current candidate | Fallback |
|---|---|---|
| API | port 8311, `ADHYAY_TUTOR=local_llm` | port 8303, `ADHYAY_TUTOR=demo` |
| AI Teacher | explanation written by a model running on the Mac, with a labelled textbook extract when it cannot be verified | textbook extracts only |
| Code | `d8aa410` app, accepted with the backend at `6981fc0` ([Android acceptance](docs/v2/flagship/ANDROID-ACCEPTANCE.md)) | branch `release/demo-2026-12-15` ([stage runbook](docs/v2/d01/DEMO-RUNBOOK.md), [rehearsal](docs/v2/d04/RELEASE-REHEARSAL.md)) |

- Both run on the presentation Mac with local Firebase Auth on 9099. No hosted model is used.
- The Android APKs are debug-signed academic TEST builds, held by the presenters.
- Backend changes made after `6981fc0` (claim checking, question numbers, reading a question part from a page) have automated tests but were **not re-tested on an Android device**.
- The official catalogue lists 160 textbooks. The device downloads the chosen file from NCTB and checks its digest. Use only the labelled, self-authored Water changes demonstration book for practice.
- AppLink provider acceptance is pending.

## Contents

- [Download](#download)
- [Features](#features)
- [Architecture](#architecture)
- [Tech stack](#tech-stack)
- [Getting started](#getting-started)
- [Testing](#testing)
- [Project structure](#project-structure)
- [Design](#design)
- [Documentation](#documentation)
- [Team](#team)
- [Known issues and roadmap](#known-issues-and-roadmap)

## Download

- **Android APK:** see the [Releases](https://github.com/A-K-M-Asifuzzaman/Adhyay-AI/releases) page. How to build and verify a signed release is in [docs/release/signing.md](docs/release/signing.md).
- **iOS:** build from source (see [Getting started](#getting-started)); verified on the iOS 26 simulator.

## Features

| | Feature | What it does |
|---|---|---|
| 🔐 | **Authentication** | Sign-up, sign-in, sign-out and password reset with Firebase Authentication. The session survives app restarts, and failed sign-ins show plain-language errors |
| 📚 | **Textbook reader** | Pick a class, medium and subject, then read a section beside the original PDF page, with pinch-to-zoom and native rendering |
| 🧑‍🏫 | **AI Teacher** | Ask in English, বাংলা or Banglish. Answers cite the **printed** page number, every quotation is checked against the page, and off-book questions are refused |
| 💬 | **Follow-ups** | "Explain it more simply" and similar keep the context of the last answer |
| 🔢 | **Maths** | Typed problems are solved step by step, with interactive visualisations. Questions can be asked by page and number |
| 📄 | **Citation navigation** | Tap a source to open the exact original page, with the quoted span highlighted |
| 📝 | **Practice Arena** | Chapter quizzes graded **on the server** (no answer key on the device), with explanations linked to source pages, history and retry |
| 📈 | **Learning progress** | Continue reading, completed chapters, recent scores and chapters to revise |
| 📥 | **Offline reading** | Download a book: verified records plus the PDF, readable with no connection and removed at sign-out |
| 📷 | **Photo questions** | Capture or pick a photo of a question; it is stored only on the device |
| 🌗 | **Accessible by design** | Light and dark themes, Bangla and English, phone, tablet and landscape layouts, 200% text, screen-reader labels, reduced motion |

<table>
<tr>
<td align="center"><img src="docs/screenshots/android/journey/01-sign-in.png" width="180"><br><sub>Sign in</sub></td>
<td align="center"><img src="docs/screenshots/android/home.png" width="180"><br><sub>Home · Learning Atlas</sub></td>
<td align="center"><img src="docs/screenshots/android/journey/04-reader.png" width="180"><br><sub>Reader</sub></td>
<td align="center"><img src="docs/screenshots/android/journey/05-answer.png" width="180"><br><sub>AI Teacher answer</sub></td>
</tr>
<tr>
<td align="center"><img src="docs/screenshots/android/journey/06-verified-source-pdf.png" width="180"><br><sub>Cited original page</sub></td>
<td align="center"><img src="docs/screenshots/android/journey/08-unsupported.png" width="180"><br><sub>Honest refusal</sub></td>
<td align="center"><img src="docs/screenshots/ios/features/04-question.png" width="180"><br><sub>Practice question</sub></td>
<td align="center"><img src="docs/screenshots/ios/features/07-result.png" width="180"><br><sub>Server-graded result</sub></td>
</tr>
<tr>
<td align="center"><img src="docs/screenshots/ios/features/08-progress.png" width="180"><br><sub>Progress</sub></td>
<td align="center"><img src="docs/screenshots/ios/features/02-downloaded.png" width="180"><br><sub>Offline download</sub></td>
<td align="center"><img src="docs/screenshots/ios/features/09-photo.png" width="180"><br><sub>Photo question</sub></td>
<td align="center"><img src="docs/screenshots/android/large-text/teacher.png" width="180"><br><sub>200% text, small phone</sub></td>
</tr>
</table>

<p align="center"><img src="docs/screenshots/ipad/tablet-02-answer-beside-sources.png" width="520" alt="Tablet layout: answer beside its sources"><br><sub>Tablet: the answer beside its verified sources</sub></p>

> The bundled books are **self-authored demonstration content, not NCTB textbooks**, and the app labels them that way. Bundled examples have prepared answers.

## Asking about a textbook exercise

On a scanned maths page, ask by page, question and part:

```text
page 51 1 no question 1 solve      → page 51, question 1, part 1
page 51 question 1                 → asks which part
```

The server finds the question on the page image, reads only the requested part with the local model, applies the instruction printed above it, and shows **what it read** so you can compare it with your book. The reading is marked provisional.

Tested on page 51 of the Class 9–10 Mathematics book (English version). It handles instructions to square, cube, factorise, expand, simplify or solve. Word problems, proofs, figures and the Bangla version are not verified.

## Architecture

The illustrations below describe earlier configurations: they do not show the local generation model or page reading. The presentation runs retrieval, generation and claim checking on the Mac (PostgreSQL, Qdrant, local embedding, reranking and entailment models, and Qwen 3.5 2B through Ollama). The course report requires separate drawings by team members.

<p align="center"><img src="docs/media/architecture.svg" alt="Animated system architecture" width="900"></p>

```mermaid
flowchart LR
    subgraph Device["📱 Flutter app (Android · iOS)"]
        UI["Screens<br/>features/*/presentation"] --> State["Riverpod providers<br/>& controllers"]
        State --> Repo["Repositories<br/>Content · Tutor · Practice · Progress"]
        Repo --> Api["Dio ApiClient<br/>ID-token interceptor"]
        Repo --> Offline["Offline library<br/>SHA-256 PDF cache"]
        State --> Photo["Photo store<br/>(device only)"]
    end
    Device -- "email / password" --> Auth["🔐 Firebase Authentication"]
    Api -- "HTTPS + Bearer ID token" --> Server
    subgraph Server["⚙️ FastAPI service"]
        Routes["/v1 routes"] --> Verify["Firebase Admin<br/>token check"]
        Routes --> RAG["Hybrid retrieval<br/>→ evidence gate"]
        RAG --> Tutor["Tutor"]
        Tutor --> Checker["Citation & number<br/>verifier"]
        Checker --> SSE["SSE stream"]
        Routes --> Practice["Practice grading<br/>& progress"]
    end
    Routes --> DB[("PostgreSQL 16")]
    RAG --> Vec[("Qdrant + BM25")]
    Tutor -. "server-side key<br/>capped spend" .-> LLM["OpenAI Responses API"]
```

### How the AI Teacher answers

<p align="center"><img src="docs/media/ai-teacher-pipeline.svg" alt="Animated AI Teacher pipeline" width="900"></p>

```mermaid
sequenceDiagram
    autonumber
    actor S as Student
    participant A as Flutter app
    participant F as FastAPI
    participant R as Retriever
    participant T as Tutor
    participant V as Verifier
    S->>A: "rongdhonu kivabe toiri hoy?"
    A->>F: POST /v1/tutor/sessions/{id}/turns (ID token, Idempotency-Key)
    F->>F: Verify Firebase token · fix scope (book, revision, chapters)
    F->>R: Hybrid search (BM25 + Bangla stems + Banglish + vectors)
    R-->>F: Ranked passages
    alt Evidence covers the question in one passage
        F->>T: Passages + question
        T-->>F: Answer with claims and citations
        F->>V: Check every quote, number and page claim
        V-->>F: Verified answer
        F-->>A: SSE: start → stage → delta → citation → complete
        A-->>S: Answer with [n] marks and source cards
    else Not in the book
        F-->>A: SSE: unsupported (no model call)
        A-->>S: "Your book doesn't answer this"
    end
```

### Data model

```mermaid
erDiagram
    grades ||--o{ source_revisions : has
    source_revisions ||--o{ source_chapters : contains
    source_revisions ||--o{ source_pages : contains
    source_chapters ||--o{ source_pages : groups
    source_pages ||--o{ source_blocks : "citable spans"
    source_revisions ||--o{ tutor_sessions : scopes
    tutor_sessions ||--o{ tutor_turns : records
    source_revisions ||--o{ practice_questions : "bank"
    source_blocks ||--o{ practice_questions : cites
    source_revisions ||--o{ practice_assessments : samples
    practice_assessments ||--o{ practice_attempts : "taken as"
    practice_attempts ||--o{ practice_answers : stores
    practice_questions ||--o{ practice_answers : answers
    source_chapters ||--o{ learning_events : tracks
    source_revisions {
        string id PK
        string book_id
        string pdf_sha256
        string text_source
    }
    source_pages {
        string id PK
        string printed_page_label
        text original_text
    }
    tutor_turns {
        string id PK
        string owner_uid
        json response
    }
    practice_attempts {
        string id PK
        string owner_uid
        int correct_count
    }
```

There is no `users` table. Every learner-owned row stores the **verified Firebase UID** (`owner_uid`), and every query filters by it. The full diagram, generated from the migrated models, is in [docs/data-model.md](docs/data-model.md).

### State management (Riverpod)

```mermaid
flowchart TB
    W["Screens (ConsumerWidget)<br/>ref.watch · call notifier methods"] --> C["Controllers (Notifier)<br/>teacher · attempt · downloads · settings"]
    C --> D["Data providers (FutureProvider)<br/>book · chapters · page · result · progress"]
    D --> R["Repositories (Provider)<br/>content · tutor · practice · offline · photos"]
    R --> I["Infrastructure<br/>apiClient · authGateway · storage · PDF renderer"]
    O(["sessionOwnerProvider<br/>signed-in UID"]) -. "watched by every learner-scoped provider" .-> C
    O -.-> R
```

When the signed-in account changes, every learner-scoped provider rebuilds empty, so one learner's state can never appear for another. See [docs/state-management.md](docs/state-management.md).

### User journey

```mermaid
flowchart LR
    SI([Sign in]) --> CH[Choose class,<br/>medium, subject] --> H[Home]
    H --> L[Learn] --> RD[Reader] <--> PG[Original page]
    H --> AT[AI Teacher]
    RD --> AT
    AT -->|cited answer| SC[Source card] --> PG
    AT -->|off-book| NO[Honest refusal]
    AT --> PH[Photo question]
    H --> PR[Practice] --> Q[Questions] --> RS[Server-graded result] --> PG
    H --> PO[Progress]
    L --> DL[Download] --> OF[Read offline]
```

### Practice attempt lifecycle

```mermaid
stateDiagram-v2
    [*] --> Created: POST /v1/assessments
    Created --> InProgress: POST /v1/attempts
    InProgress --> InProgress: answer questions (kept on device)
    InProgress --> Submitted: POST /v1/attempts/{id}/submit
    Submitted --> Graded: server grades once (idempotent)
    Graded --> [*]: result + explanations with sources
```

## Tech stack

| Layer | Technology |
|---|---|
| Mobile | Flutter 3.44 · Dart 3.12 · Material 3 |
| State and navigation | flutter_riverpod 3.5.0 · go_router 18 |
| Networking | Dio 5 (ID-token interceptor, typed errors, HTTPS in production, loopback exception in academic demo) |
| Authentication | Firebase Authentication (firebase_auth 7.0.1); Firebase Auth Emulator for local development |
| Device | image_picker (camera and library) · shared_preferences · path_provider · native PDF rendering (PDFKit / PdfRenderer) |
| Backend | Python 3.12 · FastAPI 0.141 · Pydantic 2.13 · Uvicorn 0.37 · firebase-admin 7.7 |
| Data | PostgreSQL 16 · SQLAlchemy 2.0 · Alembic 1.20 |
| Retrieval | BM25 with Bangla stemming and Banglish expansion · Qdrant 1.20 (Docker on the presentation Mac) · reciprocal-rank fusion |
| Local generation and page reading | Qwen 3.5 2B through Ollama · Tesseract (page layout) · mDeBERTa NLI (claim checking) |
| Optional hosted generation, not used in the showcase | OpenAI Responses API (server-side key, strict JSON, `store: false`, capped spend ledger) |
| Contract | OpenAPI 3.1, generated from the wire types ([contracts/openapi.yaml](contracts/openapi.yaml)) |
| CI | GitHub Actions: backend tests on PostgreSQL, Flutter analyze and test, golden tests |

## Getting started

### Prerequisites

- Flutter 3.44 (Xcode for iOS; Android SDK for Android)
- For the local AI Teacher and page reading: Ollama, Tesseract (English and Bangla data), `pdftoppm`, the local models and a Qdrant collection
- Python 3.12 with [uv](https://docs.astral.sh/uv/)
- PostgreSQL 16
- Firebase CLI (for the local Auth Emulator)

### Standalone demo with bundled books

Use this on a separate development machine. On the prepared presentation Mac, use the stage runbook above and preserve the existing services.

```sh
git clone https://github.com/A-K-M-Asifuzzaman/Adhyay-AI.git && cd Adhyay-AI
uv sync --locked
scripts/demo/start-demo.sh          # database, demo books, Auth Emulator and API on :8000
cd apps/mobile && flutter run \
  --dart-define=ADHYAY_DATA_SOURCE=api \
  --dart-define=ADHYAY_AUTH_EMULATOR=127.0.0.1:9099 \
  --dart-define=ADHYAY_EDITION_ID=demo-original-2026
```

- **Android emulator or phone:** run `adb reverse tcp:8000 tcp:8000 && adb reverse tcp:9099 tcp:9099` first.
- **Stop everything:** `scripts/demo/stop-demo.sh`.
- **No backend:** `flutter run` with no defines opens the bundled offline demonstration book.

### Firebase configuration

Development uses the **Firebase Auth Emulator** (project `demo-adhyay-local`, [firebase.json](firebase.json)), so no `google-services.json` or `GoogleService-Info.plist` is needed. Production builds ignore the emulator and require an `https://` API origin.

Secrets (for example the server's model key) belong in a local `.env` (template: [.env.example](.env.example)) and are never committed.

<details>
<summary>Manual backend setup</summary>

```sh
firebase emulators:start --only auth --project demo-adhyay-local --config firebase.json

createdb adhyay_live
ADHYAY_DATABASE_URL=postgresql+psycopg:///adhyay_live uv run python -m alembic upgrade head
ADHYAY_ENV=development ADHYAY_DEMO_ENABLED=true ADHYAY_DATABASE_URL=postgresql+psycopg:///adhyay_live \
  uv run python -m services.api.seed_demo
ADHYAY_ENV=development ADHYAY_DEMO_ENABLED=true ADHYAY_AUTH_MODE=firebase_emulator \
  ADHYAY_FIREBASE_PROJECT_ID=demo-adhyay-local FIREBASE_AUTH_EMULATOR_HOST=127.0.0.1:9099 \
  ADHYAY_DATABASE_URL=postgresql+psycopg:///adhyay_live \
  uv run uvicorn services.api.app:create_app --factory --host 127.0.0.1 --port 8000 --no-proxy-headers
```

The development backend accepts only loopback callers with emulator tokens. Do not expose it on a network.

</details>

## Testing

```sh
ADHYAY_TEST_DATABASE_URL=postgresql+psycopg:///adhyay_test uv run pytest -q   # backend: 1455 tests
cd apps/mobile && flutter analyze && flutter test                               # app: 671 non-golden tests (4 skipped)
```

| Suite | Coverage |
|---|---|
| Backend (pytest) | Contract, authentication, learner isolation, idempotency, SSE replay, citation and number verification, practice grading, progress, retrieval, Banglish, spending controls |
| Flutter unit and widget | Repositories, controllers, layering rule, contrast, accessibility guidelines, large text, offline reading, practice, photo, interface wording |
| Golden tests | 82 images (baselines currently fail on the Linux CI runner): 320 dp at 200% text, 390 dp light and dark, 700×450 landscape, tablet |
| Integration (`integration_test/`) | Full journeys on the Android emulator and iOS simulators, including offline reading with the API stopped and a tablet layout |

Details and device results: [docs/testing.md](docs/testing.md).

## Project structure

```text
Adhyay-AI/
├── apps/mobile/                 Flutter app
│   ├── lib/app/                 composition root: router, shell, Jamdani theme
│   ├── lib/core/                api, auth, content, offline, photo, progress, settings
│   ├── lib/features/            account · curriculum · home · reader · tutor · practice
│   ├── lib/shared/widgets/      reusable components (HeroPanel, DemoNotice, states…)
│   ├── test/                    unit, widget, golden, architecture and security tests
│   └── integration_test/        on-device journeys
├── services/api/                FastAPI service, retrieval, grounding, migrations, tests
├── services/ingestion/          book import, OCR quality gate, evaluations, tooling
├── contracts/                   OpenAPI 3.1, examples, ER-diagram generator
├── scripts/demo/                reproducible local demo start/stop
└── docs/                        architecture, API, data model, design, release, testing, report
```

A feature never imports another feature. This rule is enforced by `test/architecture/layering_test.dart`.

## Design

The **Jamdani** design system is named after Bangladesh's hand-woven muslin: an indigo ground, marigold accents, and diamond motifs that mark progress.

- **Typography:** Anek Bangla for headings, Inter and Noto Sans Bengali for the interface, Tiro Bangla for textbook passages.
- **Contrast:** every colour pair is checked by a test (4.5:1 for text, 3:1 for edges).
- **Design files:**
  - [design system](docs/design/JAMDANI.md);
  - [Figma package](docs/design/figma/README.md): tokens, components, 66 screens, annotations;
  - [store assets](docs/design/store/).

**Figma prototype:** _link to be added_

## Documentation

| Topic | Link |
|---|---|
| Architecture | [docs/architecture](docs/architecture/README.md) · [mobile app](docs/architecture/mobile.md) · [decision records](docs/adr/) |
| API | [docs/api.md](docs/api.md) · [integration contract](contracts/INTEGRATION-CONTRACT.md) |
| Data model and state | [docs/data-model.md](docs/data-model.md) · [docs/state-management.md](docs/state-management.md) · [screens](docs/screens.md) |
| Demo | [docs/demo](docs/demo/README.md) · [runbook](docs/demo/runbook.md) · [device checklist](docs/demo/physical-device-checklist.md) |
| Release | [Android build](docs/release/android.md) · [signing](docs/release/signing.md) · [release checklist](docs/release/checklist.md) |
| AI evaluation | [docs/evaluation](docs/evaluation/README.md) |
| Course | [compliance matrix](docs/course/compliance-matrix.md) · [presentation](docs/course/presentation.md) · [viva Q&A](docs/course/viva-qa.md) · [final report](docs/report/) |
| Contributing | [CONTRIBUTING.md](CONTRIBUTING.md) |

## Team

CSE 464 Mobile App Development · East Delta University · Fall 2026

| Name | Role | GitHub |
|---|---|---|
| Asif Zaman | Backend and retrieval (self-reported) | [A-K-M-Asifuzzaman](https://github.com/A-K-M-Asifuzzaman) |
| Four other members | Individual contributions pending verification | Profiles pending |

## Known issues and roadmap

**Known issues:**

- Official textbook practice remains disabled pending documented permission.
- Many valid Banglish questions are still refused; refusing is the safe failure.
- A generated answer is often not verifiable on official books, so the labelled textbook extract is shown.
- On the presentation Mac, a tutor turn took 8 to 42 seconds at Android acceptance; the server limit is 45 seconds.
- Reading scanned maths is limited to the case described above.
- Photos are stored, not yet understood.
- Development sign-in uses the Firebase Auth Emulator; a production Firebase project and an HTTPS deployment are still needed.
- Device testing so far used emulators and simulators.
- Golden tests fail on CI.

**Roadmap:**

- Review textbook practice only after documented permission.
- A teacher-reviewed terminology list and evaluation sets.
- Production Firebase, HTTPS deployment and a Play Store release.
- Faster tutor turns and wider scanned-exercise coverage.
- On-device text recognition for photo questions.
- Spaced revision.

## Acknowledgements

Fonts (SIL Open Font License 1.1, bundled with their licences in `apps/mobile/assets/fonts/`): Anek Bangla, Inter, Noto Sans Bengali, Tiro Bangla. Dependencies are pinned in `uv.lock` and `apps/mobile/pubspec.lock`.
