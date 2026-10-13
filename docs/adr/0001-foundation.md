# ADR 0001: Proposed backend foundation and interface boundary

Date: 2026-10-14 (Asia/Dhaka)
Status: Proposed; interface not frozen
Contract: `1.0.0-draft.1`

## Context

An existing file snapshot contains a typed contract proposal, synthetic fixtures and an in-memory FastAPI mock. Its original Git object database is unavailable in the checked locations. This checkout preserves the product source using new, truthful recovery commits. It does not reproduce historical commits or certify a production service.

## Proposed decisions

1. Firebase owns login, reset and token issuance. A future FastAPI backend verifies ID tokens and enforces role/object scope. The mock accepts only documented synthetic identities and must not be used with real user data.
2. PostgreSQL is the intended authority for profiles, curriculum metadata, attempts, final scores, idempotency and learning evidence. No ORM, connection or migration is implemented. Retrieval indexes are derived state.
3. Keep the existing API envelope and `/v1/catalog/*` routes while reviewing identifiers, edition discovery, publication states and client null/error behavior. Avoid a duplicate endpoint namespace.
4. Keep the proposed POST-to-create-turn plus authenticated GET SSE transport until the client/server review resolves replay, retention, cancellation and terminal semantics. Streaming fixture text is not a real tutor response.
5. Official source artifacts need approved origin, edition, digest, measured page count and rights. PDF indices are zero-based and distinct from printed labels. Citation offsets refer to original Unicode code points, with hashes over exact UTF-8 bytes. An excerpt match alone does not prove answer correctness.
6. Model/provider credentials remain server-side. No provider, OCR, embedding, hosting or other paid operation is performed by this foundation.
7. The first retrieval slice uses a bounded approved corpus with scoped evidence and honest abstention. Hybrid search, reranking and optional orchestration follow measured need; none exists yet.
8. Question versions and scoring belong to server-owned deterministic assessment logic. Future submission requires database transactions, durable idempotency and unique learning-evidence events. In-memory fixture replay does not prove PostgreSQL concurrency safety.
9. Image uploads remain disabled until ownership, consent, validation, storage and retention are implemented. No signed upload URL is issued by the mock.
10. Retain Python 3.12, the existing uv lockfile, generated OpenAPI consistency checks and regression tests. Dependency upgrades require a separate justified change.

## Limits and first slice

The mock is single-process, loses all state on restart and caps accepted idempotent operations at 500. Curriculum content is synthetic, PDF locators are unavailable, and there is no live educational evaluation.

The next proposed slice is verified identity plus a persistent, permission-checked grade/edition/subject/book/chapter catalogue. It depends on a reviewed contract, approved identity/database configuration and legitimate curriculum metadata. The current foundation does not implement that slice, Flutter or release artifacts.

## References

- Firebase token verification: https://firebase.google.com/docs/auth/admin/verify-id-tokens
- Firebase session revocation: https://firebase.google.com/docs/auth/admin/manage-sessions
- PostgreSQL transactions and locking: https://www.postgresql.org/docs/current/explicit-locking.html
- Alembic migration workflow: https://alembic.sqlalchemy.org/en/latest/tutorial.html

These inform proposed implementation; they do not establish that integrations exist.
