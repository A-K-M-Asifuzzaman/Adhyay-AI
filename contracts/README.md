# Adhyay v1 contract proposal

**Version: `1.0.0-draft.1`. Status: PROVISIONAL, NOT FROZEN.**

`openapi.yaml` is generated from `services/api/schemas.py` and the operation definitions in `contracts/build.py`. It uses JSON serialization, which is valid YAML 1.2. Regenerate with `uv run python -m contracts.build`; CI checks for drift. `uv run python -m contracts.seed` regenerates the synthetic examples. All example responses and SSE events carry `status: mock`. Request examples are plain request bodies, not mock curriculum seeds.

The draft must be reconciled with the selected product scope and reviewed by the mobile owner before production implementation. See `docs/adr/0001-foundation.md` for technical decisions and limits.

## Wire rules

- Responses: `{status, request_id, contract_version, data}`; errors replace `data` with `{code, message, retryable}`. `status` indicates mock/live execution, not correctness. A live response may contain unverified evidence or an abstention.
- IDs are opaque, case-sensitive strings; do not parse a grade or page from an ID. Joint grade 9–10 books use one book/edition with `grades: [9, 10]`, not duplicate documents.
- Lists use `items`, `next_cursor` and optional `limit` (1–100). Treat cursors as opaque. The mock's cursor happens to be an integer offset; production will need stable scoped cursors.
- Book/subject discovery requires grade, medium and edition. Tutor scopes require grade, medium, track, edition, book and 1–3 explicit chapter IDs. Production must verify those relationships, not just field types.
- Source offsets are half-open Unicode code-point offsets into **original** page text. Dart UTF-16 indices must be converted before slicing. SHA-256 is over exact UTF-8 bytes; no normalization before citation verification. PDF index is zero-based; printed labels are optional and independently validated. The synthetic fixture has no PDF and both locators remain null.
- A `verified_excerpt` citation establishes an exact source match only. It is not a factual entailment or answer-quality verdict. `support_status` separates excerpt-only support from human review. Display limitations and abstention states.
- Use `Idempotency-Key` for documented POSTs. Scope it by authenticated UID, operation and resource. Repeated key + canonical body returns the original status/body; changed input returns 409. Production must retain keys for at least 24 hours and use transactional uniqueness; the mock keeps them until restart only.
- SSE is `POST /v1/tutor/sessions/{id}/turns` followed by bearer-authenticated `GET /v1/tutor/turns/{id}/events`. Each frame has `id`, `event`, and `data` containing the complete typed event. Seven event names: start/status/delta/citation/quiz_prompt/complete/error. Exactly one terminal complete/error. Deltas are provisional; render the complete payload as authoritative. Error events terminate a started stream; errors before headers use the standard JSON error envelope.
- Reconnect with `Last-Event-ID`; emit only subsequent sequence numbers. A future cursor is 409, invalid cursor is 422, expired replay is 410 (with `not_found` code). A stream GET never creates a turn or invokes a provider. UI deduplicates by turn ID + sequence.
- Never send answer keys in assessment creation/read responses. Submission validates item/option membership and owns score authority. Evidence-free mastery returns null, not a percentage. Mock mastery remains marked mock after scoring.
- `PATCH /v1/me`: omitted/null fields leave values unchanged in this draft. UID and role cannot be patched. Ownership failures return 404 to avoid confirming another student's records; role failures use 403.
- Retry 401 only after obtaining a fresh token; do not automatically duplicate a costly POST with a new key. 429 may carry `Retry-After`. Feature flags are authoritative; disabled operations return 503 with `capability_disabled`.

## Mock-only controls

See `services/api/README.md`. Mock bearer tokens and `X-Mock-Scenario` are development controls and are **not** part of production Firebase authentication. No real student data belongs in this server. `examples/upload.json` describes a future wire shape, not an available upload service.

## Phase 0C extension

The S1 fixtures above remain unchanged. The PostgreSQL-backed development demonstration uses different, revision-scoped original content and real PDF bytes. Its additive wire fields, one binary route, explicit activation requirements, captured examples and limitations are documented in `contracts/INTEGRATION-CONTRACT.md`. The original in-memory contract mock is not the Phase 0C service. The shared contract remains provisional.

## Phase F-01 library extension

`GET /v1/catalog/editions` returns academic years and edition identifiers with learner-visible revisions. Filter the existing book and subject lists by the chosen edition.

`GET /v1/catalog/books/{book_id}/page-search` takes an exact `revision_id`, a literal phrase `q`, and normal pagination fields. It returns the canonical section and page IDs and printed page label. Access requires full-page rights for that exact revision. No quotes are returned from search. Learners with excerpt-only access cannot use it as a phrase-membership check.

An optional `page_id` in a tutor session scope constrains retrieval and replay to a single authorized page within the existing selected chapter set. Omitted page IDs keep the previous chapter semantics and idempotency fingerprint. Flutter opens an editable question from selected text and submits only on the learner's explicit action.
