# Adhyay AI (অধ্যায় AI)

Curriculum-grounded learning for NCTB Classes 6–10: read the textbook page, ask an AI teacher that cites that page, practise, and see progress built from real answers.

| Daylight Scholar | Night Sky |
|---|---|
| <img src="docs/screenshots/s1/light-home.png" width="260" alt="Home screen, light theme"> | <img src="docs/screenshots/s1/dark-home.png" width="260" alt="Home screen, dark theme"> |

## Backend integration (Phase 0E)

The backend now supports the self-authored demonstration reader/tutor with explicit Firebase
Auth Emulator authentication, durable idempotent turns and canonical PDF/source verification.
Start with [the canonical integration contract](contracts/INTEGRATION-CONTRACT.md) and
[the measured backend handoff](docs/phase-0e/BACKEND-HANDOFF.md). No live OpenAI inference or
Flutter-to-backend device integration is claimed. The S1 snapshot and commands below are historical;
the Phase 0E handoff supersedes their identity/demo setup.

## S1 foundation snapshot

| Area | Status |
|---|---|
| Flutter app: app shell (four tabs since Phase 0C), light/dark design system, English/Bangla, typed API client | Working. Tests pass; checked on the iOS 26 simulator; Android debug APK builds |
| Phase 0C reader-to-evidence journey (Living Atlas): chapter, reader, AI teacher, cited evidence, original PDF page | Working on a self-authored demonstration book and a deterministic demonstration tutor (no live AI). Tests pass; checked on the iOS 26.5 simulator and an Android 16 emulator |
| FastAPI live service on PostgreSQL with Alembic migrations, health/readiness, error envelope | Working. Tests run against real PostgreSQL 16 |
| `GET /v1/catalog/grades` (Classes 6–10) | Implemented. Requires identity verification, which arrives in S2 |
| Firebase sign-in and token verification | Not started (S2). Authenticated routes fail closed |
| Textbook catalogue, reader, cited tutor, quizzes, progress | Not started. The app shows explicit empty states |
| Contract mock (`services/api/mock.py`) | Kept as the fixture server for the v1 contract |

There are no NCTB documents, pages or answer keys in this repository. Nothing in the app is sample curriculum content. The FastAPI + PostgreSQL backend stack still awaits instructor confirmation against the CSE 464 outline.

## Run locally

Prerequisites: Python 3.12, [uv](https://docs.astral.sh/uv/), PostgreSQL 16, and Flutter 3.44 (with Xcode for iOS and the Android SDK for Android). Docker is not required.

```sh
# Backend
createdb adhyay_dev && createdb adhyay_test
cp .env.example .env && set -a && . ./.env && set +a
uv sync --locked
make migrate && make api        # http://127.0.0.1:8000  (/health, /ready, /docs)

# Mobile (second terminal)
cd apps/mobile
flutter pub get
flutter run
```

## Test

```sh
make check && make test                 # ruff + 89 backend tests (contract + PostgreSQL)
cd apps/mobile && flutter analyze && flutter test
flutter test integration_test -d <device-id>   # on-device journey
```

CI (`.github/workflows/ci.yml`) runs the same checks with a PostgreSQL 16 service.

## Layout

- `apps/mobile/`: Flutter app. See `apps/mobile/README.md`.
- `services/api/`: live FastAPI service (`app.py`), contract mock (`mock.py`), Pydantic wire types, Alembic migrations and tests. See `services/api/README.md`.
- `services/ingestion/`: documented future ingestion boundary. No pipeline yet.
- `contracts/`: OpenAPI v1 (`1.0.0-draft.1`, generated from the wire types), synthetic fixtures and wire rules.
- `docs/adr/`: technical decisions. `docs/screenshots/`: real simulator captures.
- `stackhawk.yml`: HawkScan DAST configuration for the live API.

## Recovery and contributions

The backend contract foundation was recovered from a surviving file snapshot after its referenced Git metadata became unavailable. The local history records recovery work and does not recreate historical authorship. Team contributions, reviews and course deliverables are documented from actual evidence as work proceeds.

## Third-party notices

- Inter, © The Inter Project Authors, and Noto Sans Bengali, © The Noto Project Authors. Both are licensed under the SIL Open Font License 1.1 and bundled in `apps/mobile/assets/fonts/` with their licence texts.
- Package dependencies and versions are listed in `uv.lock` and `apps/mobile/pubspec.lock`.
