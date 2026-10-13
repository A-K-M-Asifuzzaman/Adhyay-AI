# Adhyay AI

Curriculum-grounded learning for NCTB Classes 6–10.

## Current status

This checkout preserves an existing **local contract mock and proposed API**, not a production educational service. It includes typed schemas, OpenAPI generation, synthetic fixtures and regression tests. All mock responses are identified as mock. Authentication is synthetic, storage is in-memory, and restarting loses state. Do not deploy this mock or use real student data or Firebase tokens with it.

Flutter, production Firebase verification, PostgreSQL persistence/migrations, textbook ingestion, live AI retrieval, real PDF citations and release builds are not implemented here. There are no verified NCTB documents or pages. No working APK, iOS build or Figma prototype is claimed.

## Run locally

Prerequisites: Python 3.12 and uv. Dependencies are pinned in `uv.lock`.

```sh
uv sync --locked
uv run pytest -q
uv run ruff check services contracts
uv run ruff format --check services contracts
uv run uvicorn services.api.mock:create_app --factory --host 127.0.0.1 --port 8000
```

The loopback mock serves `/health`, `/docs` and `/openapi.json`. `/health` explicitly returns `production_ready: false`. See `services/api/README.md` for synthetic identities and examples.

## Layout

- `services/api/`: mock app, Pydantic wire types and tests.
- `services/ingestion/`: documented future ingestion boundary; no ingestion pipeline.
- `contracts/`: proposed OpenAPI generator, synthetic fixtures and draft interface rules.
- `docs/adr/`: technical decisions and implementation limitations.

The API draft is not frozen. See `contracts/README.md`; contract agreement and production verification precede client integration. Generate contract/examples with `make contract`, then verify with `make test` and `make check`.

## Recovery and contributions

This foundation was recovered from a surviving file snapshot after its referenced Git metadata became unavailable. The new local history records recovery work; it does not recreate historical authorship or earlier commits. Team contributions and course deliverables must be documented from actual evidence as work proceeds.

Dependencies and upstream documentation are listed in the lockfile and technical ADR. No textbook content, third-party application template or production dataset is included.
