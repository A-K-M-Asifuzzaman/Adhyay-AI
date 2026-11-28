# Adhyay AI (অধ্যায় AI)

Curriculum-grounded learning for NCTB Classes 6–10: read the textbook page, ask an AI teacher that cites that page, open the exact original page behind every answer.

CSE 464 Mobile App Development project, East Delta University. Flutter app + FastAPI backend in one repository.

| Daylight Scholar | Night Sky |
|---|---|
| <img src="docs/screenshots/phase-0e/ios/05-answer.png" width="240" alt="AI teacher answer with cited sources, light theme"> | <img src="docs/screenshots/phase-0e/android/05-answer.png" width="240" alt="AI teacher answer with cited sources, dark theme"> |

## What works today

| Area | Status |
|---|---|
| Sign up, sign in, sign out, password reset (Firebase Auth) | Working against the **local Firebase Auth Emulator**. No production Firebase project is configured yet |
| Session persistence | Verified across a real app restart on iOS and Android emulators |
| Class, medium and subject choice; book, chapter and section reader | Working against the FastAPI catalogue (one self-authored demonstration book) |
| AI Teacher with cited sources, honest abstention, Stop, retry, stream recovery | Working with a **deterministic extractive tutor**, clearly labelled. No OpenAI model is called yet |
| Exact original PDF page, verified checksum, zoom with sharp native rendering | Working (PDFKit on iOS, PdfRenderer on Android) |
| Learner isolation between accounts | Working; independently security-reviewed (Phase 0H) |
| Bangla and English interface, light/dark, large text, tablet/landscape | Working; accessibility and layout tests |
| Offline reading | Download a rights-permitted book revision (verified records + PDF); read it with no connection; per-learner, removed at sign-out |
| Practice Arena | Self-authored **demonstration** questions, graded on the server (no answer key on the device before submitting), explanations with source pages, history, retry |
| Learning progress | Server-recorded reading and practice: continue reading, completed chapters, recent scores, sections to revise. Counts only, no mastery estimate |
| Photo questions | Native camera or library; photos stay on the device, labelled **awaiting AI image support** — nothing is uploaded or analysed |
| AI Teacher with a real language model (OpenAI) | Built server-side (hybrid retrieval, evidence gate, citation and number verification, capped spend ledger) and **evaluated once** in Phase B2: 30 calls, $0.023668, 25/25 expected behaviours ([report](docs/rag/PHASE-B2-LIVE-EVALUATION.md)). **Not used live in the demo**: no further spend is authorised |
| Banglish and mixed-script questions | Measured on frozen self-authored sets: refusal of unsupported questions is strong, but many valid Banglish questions are still refused ([B3-R2 report](docs/rag/PHASE-B3-R2-FINAL-REPORT.md)) |
| NCTB textbooks for learners, AI image understanding, production deployment, signed release APK | **Not done**: permission, owner decisions and keys are pending ([manual actions](docs/MANUAL-ACTIONS.md)) |

All book content is **self-authored demonstration material, not NCTB textbooks**. No NCTB document is in this repository.

Course documents: [`docs/phase-b2/`](docs/phase-b2/) (architecture, ER diagram, state management, testing report, screen inventory, release build). API behaviour: [`contracts/INTEGRATION-CONTRACT.md`](contracts/INTEGRATION-CONTRACT.md); schema: [`contracts/openapi.yaml`](contracts/openapi.yaml).

## Tech stack

Flutter 3.44 / Dart 3.12 · Riverpod 3 · go_router 18 · Dio 5 · firebase_auth 7 · FastAPI · PostgreSQL 16 · SQLAlchemy 2 / Alembic · firebase-admin 7 · Python 3.12 (uv).

## Run locally

**Quick demo:** `scripts/demo/start-demo.sh` sets up and starts the free local demo (Auth Emulator plus the API in fallback mode); `scripts/demo/stop-demo.sh` stops it. See [`docs/demo/README.md`](docs/demo/README.md). The full manual setup follows.

Prerequisites: Python 3.12 with [uv](https://docs.astral.sh/uv/), PostgreSQL 16, Firebase CLI (Auth Emulator), Flutter 3.44 (Xcode for iOS, Android SDK for Android).

```sh
uv sync --locked

# 1. Auth Emulator (loopback only, demo project)
firebase emulators:start --only auth --project demo-adhyay-local --config firebase.json

# 2. Database (once) and API
createdb adhyay_live
ADHYAY_DATABASE_URL=postgresql+psycopg:///adhyay_live uv run python -m alembic upgrade head
ADHYAY_ENV=development ADHYAY_DEMO_ENABLED=true ADHYAY_DATABASE_URL=postgresql+psycopg:///adhyay_live \
  uv run python -m services.api.seed_demo   # demo book + self-authored practice questions
ADHYAY_ENV=development ADHYAY_DEMO_ENABLED=true ADHYAY_AUTH_MODE=firebase_emulator \
  ADHYAY_FIREBASE_PROJECT_ID=demo-adhyay-local FIREBASE_AUTH_EMULATOR_HOST=127.0.0.1:9099 \
  ADHYAY_DATABASE_URL=postgresql+psycopg:///adhyay_live \
  uv run uvicorn services.api.app:create_app --factory --host 127.0.0.1 --port 8000 --no-proxy-headers

# 3. App (Android: adb reverse tcp:8000 tcp:8000 && adb reverse tcp:9099 tcp:9099)
cd apps/mobile && flutter run \
  --dart-define=ADHYAY_DATA_SOURCE=api \
  --dart-define=ADHYAY_AUTH_EMULATOR=127.0.0.1:9099 \
  --dart-define=ADHYAY_EDITION_ID=demo-original-2026
```

`flutter run` without defines opens the bundled offline demonstration book (no sign-in). The backend only accepts loopback callers with emulator tokens; never expose it on a network.

## Test

```sh
ADHYAY_TEST_DATABASE_URL=postgresql+psycopg:///adhyay_test uv run python -m pytest -q   # backend (PostgreSQL)
cd apps/mobile && flutter analyze && flutter test                                         # app: unit, widget, goldens, security
flutter test test/live --dart-define=ADHYAY_LIVE=true                                     # against the running local stack
tool/capture_screenshots.sh <device> out integration_test/backend_journey_test.dart \
  --dart-define=ADHYAY_DATA_SOURCE=api --dart-define=ADHYAY_AUTH_EMULATOR=127.0.0.1:9099 \
  --dart-define=ADHYAY_EDITION_ID=demo-original-2026                                      # full device journey
```

## Layout

- `apps/mobile/` — Flutter app (feature folders under `lib/features`, shared core under `lib/core`).
- `services/api/` — FastAPI service, Alembic migrations, tests; `services/api/fixtures/` holds the demonstration PDF.
- `contracts/` — generated OpenAPI and examples. `docs/` — ADRs, phase handoffs, audits' evidence, screenshots.

## CSE 464 submission (Phase B4)

| Item | Where |
|---|---|
| Compliance matrix (outline section by section) | [`docs/course/compliance-matrix.md`](docs/course/compliance-matrix.md) |
| Architecture, API, ER diagram, state management | [`ARCHITECTURE`](docs/architecture/README.md) · [`API`](docs/api.md) · [`ER`](docs/data-model.md) · [`State`](docs/state-management.md) |
| Testing | [`docs/testing.md`](docs/testing.md) · `flutter test` · `uv run pytest` |
| Design (Figma-ready package) | [`docs/design/figma/`](docs/design/figma/README.md). **Figma View link: _[team to add after building the file]_** |
| Release APK | [`docs/release/android.md`](docs/release/android.md). **Signed APK download: _[team to add after signing with the owner key]_** |
| Demo and presentation | [`DEMO-RUNBOOK`](docs/demo/runbook.md) · [`PRESENTATION`](docs/course/presentation.md) · [`INSTRUCTOR-QA`](docs/course/viva-qa.md) |

### Team

| Name | Role | GitHub |
|---|---|---|
| _[member]_ | _[role]_ | _[profile]_ |

## Contributions and AI assistance

Git history records what was actually done; team contributions and reviews required by the course are added by the team.

## Third-party notices

Inter, Noto Sans Bengali and Tiro Bangla are licensed under the SIL Open Font License 1.1 and bundled in `apps/mobile/assets/fonts/` with their licence texts. Dependencies are pinned in `uv.lock` and `apps/mobile/pubspec.lock`.
