# 06 API contracts

The authoritative contract is [`contracts/openapi.yaml`](../../contracts/openapi.yaml), generated from the backend by `python -m contracts.build`. CI fails if the committed file differs from a fresh build. [`docs/api.md`](../api.md) describes the conventions. This document records what the web needs from the contract and what 3.0 adds.

## Current contract

| Property | Value |
|---|---|
| Version | OpenAPI 3.1.0, contract `1.0.0-draft.1` |
| Operations | 65, all with an `operationId` [M] |
| Schemas | 174 component schemas [M]. 68 contain a union (67 `anyOf`, one `oneOf` with a discriminator); all but one only say that a field may be null |
| Security | Every operation requires `FirebaseBearer` (Firebase ID token) |
| Errors | One `ErrorResponse` shape with `request_id`, `status`, `code`, `message`; never echoes input |
| Idempotency | `Idempotency-Key` on creating writes (turns, attempts, submissions, feedback) |
| Streaming | `readTurnEvents` returns `text/event-stream`; events typed in `x-event-schema` (`start`, `status`, `delta`, `citation`, `quiz_prompt`, `complete`, `error`) |
| Unbuilt operations | Answer 503 `capability_disabled`, never mock data |

Operations by area: profile and capabilities (3), catalogue and reader (11), tutor (9), practice (7), learning and plan (9), notes (4), flashcards (8), uploads, feedback and photo (5), maths (1), SMS/USSD link (4), official books and library (3), source PDF (1).

## How the web calls it

| Concern | Rule |
|---|---|
| Base path | `/api` on the web origin; the proxy strips it ([ADR 0010](../adr/0010-same-origin-api-routing.md)) |
| Types | Generated from the contract ([ADR 0015](../adr/0015-contract-first-typescript-client.md)) |
| Auth | `Authorization: Bearer <Firebase ID token>`; refreshed when under five minutes from expiry |
| Retries | Only for idempotent operations (GET, and writes with an `Idempotency-Key`), with exponential backoff and jitter, at most three attempts, never on 4xx except 429 |
| 429 | Honour `Retry-After` |
| Request ID | Sent as `X-Request-ID` when the client has one (for support tickets), always read from the response |
| SSE | `fetch` with a streaming body, not `EventSource`, because `EventSource` cannot send the `Authorization` header. On disconnect, reconnect with `Last-Event-ID` |
| Timeouts | Client-side timeout per operation class ([12](12-PERFORMANCE-AND-SCALABILITY.md#budgets)); streams have an idle timeout, not a total one |

## Additions for 3.0

All additive. Names follow the existing style. Each is specified in full (schemas, errors, examples) in the phase that builds it, and lands in `contracts/build.py` first.

| Area | Operations | Phase |
|---|---|---|
| Public catalogue | `listPublicBooks` (no auth; titles, classes, availability only; no text) | W02 |
| Account | `deleteAccount` (starts the deletion job), `revokeSessions` (sign out everywhere), `exportAccount` | W02, W10 |
| Annotations | `listAnnotations`, `createAnnotation`, `updateAnnotation`, `deleteAnnotation` (with `version` for conflict detection) | W03 |
| Reader | `searchChapter`; `getPageLayout` (block geometry) | W03 |
| Tutor | none new; the existing `status` stages are sent earlier ([ADR 0012](../adr/0012-progressive-verified-tutor-streaming.md)); `citation` event gains an optional `reason` (why this passage) | W04 |
| Uploads | `createImageQuestion` (consent flag, returns transcription candidates), `confirmTranscription` | W05 |
| Practice | `listAssignedPractice`, timed-test start and resume operations | W06 |
| Learning | `listConcepts`, `getConceptGraph`, `getMisconceptions` | W07 |
| Organisations | `createCohort`, `listCohorts`, `createInvitation`, `acceptInvitation`, `leaveCohort`, `listMembers` | W08 |
| Teacher | `getCohortSummary`, `getCohortMastery`, `getCohortMisconceptions`, `createAssignment`, `listAssignments`, `getAssignmentResults`, `createTeacherFeedback`, `exportCohortReport` | W08 |
| Consent | `listConsents`, `giveConsent`, `withdrawConsent`, `linkGuardian` | W02 (model), W08 (UI) |
| Admin | content review queue operations, grant management, user lookup and disable, evaluation run listing, job listing | W08 |
| Audit | `listAuditEvents` (platform admin only) | W08 |

### Rules for new operations

- Every operation names its required role. The generator emits it as an `x-required-role` extension so the web can hide controls the user cannot use; the server still decides.
- Cross-user reads by teachers and schools return aggregates only, and no operation returns another person's conversations ([ADR 0013](../adr/0013-server-side-roles-and-cohort-authorisation.md)).
- Lists are paginated with an opaque cursor and a maximum page size.
- No operation returns an answer key, a grant's evidence reference or another user's free text unless that is its documented purpose and the caller's role allows it.
- Errors use the existing codes. Two codes are added: `consent_required` and `role_required`.

## Versioning

- Additive changes (new operations, new optional fields, new enum values that every released client already tolerates) keep the major version. The current Flutter app does not tolerate a new `status` stage: it shows it as "Starting". A new stage therefore waits until a released app handles unknown stages, and is recorded in the contract changelog.
- A breaking change needs a new path version (`/v2/...`) served alongside `/v1` until the Flutter app has a release that no longer uses the old one.
- The contract version moves from `1.0.0-draft.1` to `1.0.0` when W02 lands; from then a changelog records every contract change.

## Contract tests

- Existing: schema validation, drift, and API tests that assert responses against the contract.
- Added in W01: the web's generated types compile against the committed contract; a recorded SSE fixture parses with the typed reader.
- Added in W02: a test that lists every operation and fails if one lacks a role declaration or an authorisation test.
