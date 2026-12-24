# ADR 0015: Generate the web API client from the OpenAPI contract

- Date: 2026-12-24 (Asia/Dhaka)
- Status: Proposed (W00). Awaits the independent architecture review. Implementation in W01.
- Context: [06 API contracts](../web-v3/06-API-CONTRACTS.md), `contracts/build.py`.

## Context

`contracts/openapi.yaml` is generated from the backend's Pydantic schemas and route table, and CI fails if the committed file differs from a fresh build. It has 65 operations, each with an `operationId`, and 174 component schemas [M]. Of these, 68 contain a union: 67 use `anyOf` and one uses `oneOf` with a discriminator. All but one of the unions only say that a field may be null. Tutor stream events are described in a vendor extension, `x-event-schema`, with a discriminator on the `event` field; standard generators ignore vendor extensions.

## Decision

1. Generate **TypeScript types** for every schema and operation from `contracts/openapi.yaml` into `apps/web/src/api/generated/`, and commit the output.
2. Wrap the generated types in a **small hand-written fetch client** (base path `/api`, bearer token, `Idempotency-Key`, request ID propagation, typed errors from `ErrorResponse`). No generated runtime client with its own HTTP stack.
3. Generate a **typed SSE reader** for `readTurnEvents` from the schemas referenced in `x-event-schema`, by a short script in `contracts/` so both clients read the same source.
4. CI regenerates and fails on any difference, like the existing OpenAPI drift check.
5. The generator is chosen in W01 from tools that support OpenAPI 3.1 and produce types only (for example `openapi-typescript`), pinned in the lockfile.

## Alternatives considered

| Option | Why not |
|---|---|
| Hand-written TypeScript types | Drift is certain over 174 schemas |
| A full generated runtime client (axios-based or similar) | Larger bundle and a second HTTP stack; error and retry policy would live in generated code |
| tRPC or GraphQL | Would replace a working, tested contract that the Flutter app also depends on |

## Consequences

- Backend schema changes appear as TypeScript compile errors in the web app, which is the intended effect.
- Additive contract changes need no coordination; breaking changes need a version plan ([06](../web-v3/06-API-CONTRACTS.md#versioning)).

## Verification

- W01 CI job: regenerate, `tsc --noEmit`, and `git diff --exit-code` on the generated folder.
- A unit test parses a recorded event stream fixture with the typed reader and rejects an event whose payload does not match its schema.
