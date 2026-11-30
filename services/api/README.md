# Adhyay API

This directory holds two apps that share one contract (`contracts/openapi.yaml`, `1.0.0-draft.1`):

- **`app.py` — live service (S1 foundation).** It runs on PostgreSQL with Alembic migrations, typed settings, the JSON error envelope and allowlisted JSON logs. By default only `GET /v1/catalog/grades` is enabled. Phase 0C adds an explicitly enabled local demonstration reader/tutor slice; see the root `README.md` (Getting started). Other operations answer `503 capability_disabled`. Phase 0E wires the official Firebase Admin verifier and a restricted, real local Auth Emulator path. Unconfigured identity remains fail-closed; public synthetic bearers are not accepted by the live service. See `docs/adr/0002-live-api-foundation.md`.
- **`mock.py` — contract fixture server.** It is described below. All of its data is synthetic and every response is marked `mock`.

## Live service

Prerequisites: Python 3.12, uv and a local PostgreSQL 16 with databases `adhyay_dev` and `adhyay_test` (`createdb adhyay_dev && createdb adhyay_test`). Docker is not required.

```sh
cp .env.example .env && set -a && . ./.env && set +a
uv sync --locked
make migrate          # alembic upgrade head on ADHYAY_DATABASE_URL
make test             # contract + live tests; live tests use ADHYAY_TEST_DATABASE_URL
make api              # http://127.0.0.1:8000
```

- `GET /health` reports liveness only and does not touch the database.
- `GET /ready` returns 200 only when the database is reachable and the schema is at the Alembic head this build expects. Otherwise it returns 503 with `migrations: pending` or `database: unreachable`.
- `/docs` and `/openapi.json` are served outside `ADHYAY_ENV=production`.

New migration: `uv run alembic revision -m "..."`. Then write the upgrade and downgrade by hand and keep the models in step. A test fails if models and migrations drift.

# Contract mock

## Run and verify

Python 3.12 and uv are required. From this worktree:

```sh
uv sync --locked
uv run pytest -q
uv run ruff check services contracts
uv run ruff format --check services contracts
uv run uvicorn services.api.mock:create_app --factory --host 127.0.0.1 --port 8000
```

Swagger: `http://127.0.0.1:8000/docs`. OpenAPI: `/openapi.json`. Liveness: `/health`, which explicitly reports `production_ready: false`.

Only these synthetic bearer values are accepted: `mock-student-a`, `mock-student-b`. They are publicly documented fixture identifiers, not secrets. Every response carries `X-Data-Status: mock`; JSON envelopes/events also carry `status: mock`. The two users have isolated in-memory records. Restarting erases all state. Production token verification cannot be inferred from mock tests.

## Minimal demo

1. GET `/v1/me` and `/v1/catalog/grades` with `Authorization: Bearer mock-student-a`.
2. GET `/v1/catalog/books?grade=6&medium=bangla&edition_id=mock-edition-2026`.
3. POST `/v1/tutor/sessions` with `contracts/examples/request-createSession.json`, bearer header and a unique `Idempotency-Key` (8–128 safe characters).
4. POST `/v1/tutor/sessions/{returned-id}/turns` with `request-createTurn.json`. Set `X-Mock-Scenario: grounded`, `abstain`, or `error` to choose a synthetic stream scenario. Unknown questions still select a fixture; this is not a teacher.
5. GET the returned `events_path`; reconnect with `Last-Event-ID: 1` to skip the first event. Follow the citation to `/v1/catalog/pages/mock-page`; compare the exact original-text span.
6. POST `/v1/assessments` with `request-createAssessment.json` (the mock has exactly one item), then POST `/v1/attempts` using the returned assessment ID. POST `/v1/attempts/{returned-id}/submit` with `request-submitAttempt.json`.
7. GET `/v1/learning/mastery`. Its synthetic estimate changes once per submitted attempt. Replaying the same submission key returns the original response without another observation.

Never display the mock source as an official book or its example as an NCTB answer. Fixture IDs in static JSON are examples; use IDs returned by creation endpoints for private resources.

## Limitations

State is single-process/in-memory, idempotency is process-lifetime and capped at 500 accepted keyed operations, and catalog data is synthetic. There are no signed uploads, real auth, provider usage caps, durable events, database transactions, migrations, production CORS/hosting settings or live model operations. Run only on loopback; mobile emulator access requires an explicitly chosen local development arrangement. The API spec includes future production error shapes that cannot all be exercised against this mock (e.g. revoked Firebase tokens or expired durable streams).
