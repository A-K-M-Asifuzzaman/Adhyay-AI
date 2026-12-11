# ADR 0002: Live API foundation on PostgreSQL

Date: 2026-10-15 (Asia/Dhaka)
Status: Accepted for S1. The backend stack (FastAPI + PostgreSQL) still awaits instructor confirmation against the CSE 464 outline.
Contract: `1.0.0-draft.1`, unchanged.

## Context

ADR 0001 left a contract mock with in-memory state. S1 needs a real service that persists to PostgreSQL and can grow slice by slice, without breaking the contract or deleting the mock that its 47 tests describe.

## Decisions

1. **Two apps, one contract.** `services/api/mock.py` stays as the fixture server. `services/api/app.py` is the live service. Both register routes from `contracts.build.OPERATIONS` and serve the same `document()`, so the live OpenAPI is byte-identical to `contracts/openapi.yaml`, and a test enforces this.
2. **Explicit unavailability.** A contract operation without a live implementation answers `503 capability_disabled` after authentication. It never returns fixture data. S1 implements only `listGrades`.
3. **Fail-closed identity seam.** `identity.current_principal` takes a `TokenVerifier` callable. S2 supplies Firebase Admin verification. With no verifier configured, authenticated routes return `503 dependency_unavailable`. Tests inject a clearly named test double.
4. **Persistence.** We use synchronous SQLAlchemy 2.0 with psycopg 3, one transaction per request (commit on success, rollback on error), and a constraint naming convention. Alembic owns the schema. A test checks that models and migrations don't drift, and another rehearses upgrade → downgrade → upgrade against real PostgreSQL.
5. **Grades table.** Revision `0001` creates `grades(id, numeric_grade)` with a 6–10 check and uniqueness, seeded with the class range only. Wire IDs (`grade-6`) match the existing fixtures. Textbook, edition and chapter data arrive in S3, from authorized sources only.
6. **Operations.** `/health` is liveness. `/ready` checks database reachability and that the schema is at this build's Alembic head. Both are operational endpoints outside the versioned `/v1` contract.
7. **Errors and logs.** Every failure, including unknown routes and crashes, uses the v1 error envelope with a request ID. Rejected input is never echoed. Logs are one JSON object per line from an allowlist: request ID, method, route template, status and duration. Headers, bodies, query strings and concrete object IDs are never logged. Production logs record exception types only, and production hides `/docs` and `/openapi.json`.
8. **Settings.** Settings are typed from `ADHYAY_*` environment variables using the existing Pydantic dependency. The database URL is a `SecretStr`.

## Dependencies added

`sqlalchemy==2.0.54`, `alembic==1.20.0`, `psycopg[binary]==3.3.6`. They are pinned exactly and locked in `uv.lock`.

## Limits

Offset cursors are acceptable for the five-row grades list only. Larger lists need keyset cursors. There is no idempotency ledger, user table or rate limiting yet; those arrive with the slices that need them (S2/S6).
