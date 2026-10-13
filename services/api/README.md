# Adhyay API — phase-zero mock only

This is a runnable **local contract mock**, not the production backend. It contains no Firebase SDK, PostgreSQL persistence, Qdrant retrieval or OpenAI calls. The v1 proposal remains unfrozen pending interface review; production implementation has not begun. Do not deploy this server or use real tokens/student data with it.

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

State is single-process/in-memory, idempotency is process-lifetime and capped at 500 accepted keyed operations, and catalog data is synthetic. There are no signed uploads, real auth, provider budgets, durable events, database transactions, migrations, production CORS/hosting settings or live model operations. Run only on loopback; mobile emulator access requires an explicitly chosen local development arrangement. The API spec includes future production error shapes that cannot all be exercised against this mock (e.g. revoked Firebase tokens or expired durable streams).
