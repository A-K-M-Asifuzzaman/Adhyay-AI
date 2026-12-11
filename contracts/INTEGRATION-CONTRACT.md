# Phase 0E canonical integration contract

Contract-first baseline on backend `574161c`, Flutter `ba5a442`, S1 `67e4aa8`. This is the binding implementation boundary for this phase; the Flutter client is reviewed against it before adapting. No claim of bilateral sign-off is made. Contract version remains `1.0.0-draft.1`; S1 routes/envelopes remain unchanged. Backend-owned hardening is implemented after this document's first local commit.

## Environment and identity

API origin: macOS/iOS `http://127.0.0.1:8000`; Android use `adb reverse tcp:8000 tcp:8000` and the same origin (also reverse Auth port 9099). Do not bind to public interfaces to support unsigned development tokens. `ADHYAY_DATABASE_URL` selects the dedicated PostgreSQL database, `ADHYAY_ENV=development`, `ADHYAY_DEMO_ENABLED=true` enables original demo content, not authentication bypass.

Phase 0E adds explicit identity configuration: `ADHYAY_AUTH_MODE=firebase_emulator`, `ADHYAY_FIREBASE_PROJECT_ID=demo-adhyay-local`, `FIREBASE_AUTH_EMULATOR_HOST=127.0.0.1:9099`. Emulator mode requires explicitly selected development/test environment, a `demo-` project, loopback emulator address, and loopback callers (forwarded headers never grant access). Tokens come from the actual local Firebase Auth Emulator at runtime. Unsigned emulator tokens are development-only: claim validation and emulator account lookup reject missing/deleted/disabled/expired/wrong-project identities; these tokens are forgeable by local processes and provide no production security. No fixed demo bearer is a legitimate live-auth test.

Production `ADHYAY_AUTH_MODE=firebase` uses Firebase Admin verification: RS256 signature, expiration, issuer, audience, subject, current user/revocation state. Ambient emulator configuration must cause startup failure in production/signed mode. Google application-default credentials stay outside source/mobile. Unconfigured auth fails closed. Injected test verifiers remain an automated-test seam, not device integration. Error 401 means invalid/missing identity; 403 means an explicitly forbidden environment/access; foreign-owned session/turn IDs use 404 to avoid enumeration. JSON user IDs never establish ownership.

## Exact existing routes

Every `/v1` request, including PDF and SSE, carries `Authorization: Bearer <runtime ID token>`. `/health` and `/ready` are process/database checks, not proof of authentication. All JSON uses `{status, request_id, contract_version, data}` or `{status, request_id, contract_version, error:{code,message,retryable}}`.

| Method/path | Selection and result |
|---|---|
| GET `/v1/catalog/grades` | `cursor=0`, `limit=20` defaults; `{items:[{id,grade}],next_cursor}`; grades 6–10 |
| GET `/v1/catalog/subjects` | Required `grade`, `medium` (`bangla`/`english`), `edition_id`; `{items:[{id,title,provenance_status}],next_cursor}` |
| GET `/v1/catalog/books` | Same required selectors; Book includes `id,subject_id,title,edition_id,edition_year,grades,medium,track,revision_id,source_sha256,pdf_page_count,provenance_status,rights_status,ingestion_status,origin_url` |
| GET `/v1/catalog/books/{book_id}/chapters` | Optional `revision_id`; return chapter `id,book_id,title,order,mapping_status,revision_id` |
| GET `/v1/catalog/chapters/{chapter_id}/sections` | Optional `revision_id`; section `id,chapter_id,title,source_page_ids,revision_id,blocks` |
| GET `/v1/catalog/pages/{page_id}` | Optional `revision_id`; full SourcePage below |
| GET `/v1/catalog/citations/{citation_id}` | Optional `revision_id`; canonical Citation below. When the book permits excerpts only, 404 unless the citation was issued to this learner in a stored answer (`issued_citations`). An excerpts-only book is served only under the holder's stated per-answer limit, aggregate allowance and period (no default); the allowance is counted per file across its revisions |
| Practice (`/v1/assessments`, `/v1/attempts…`) | Shown only while the book is visible with whole pages permitted, checked on every route including cached replays; 404 otherwise. Results carry today's attribution; a quote longer than today's excerpt limit is refused. History keeps scores; chapter titles only while practice may be shown |
| GET `/v1/catalog/revisions/{revision_id}/availability` | `{revision_id, available, offline_copy}` for this learner now; unknown and hidden revisions both read `false, false`. The app withdraws a download only on this explicit answer |
| GET `/v1/catalog/books/{book_id}/source.pdf` | **Required** `revision_id`; original `application/pdf`, `X-Source-SHA256`; same auth/error JSON as other routes |
| POST `/v1/tutor/sessions` | Required Idempotency-Key; `{scope,mode:"explain"}` →201 `{id,scope,mode}` |
| POST `/v1/tutor/sessions/{session_id}/turns` | Required Idempotency-Key; `{question,language:"en"|"bn",allow_broader_scope:false}` →202 `{id,session_id,state:"completed",events_path}` |
| GET `/v1/tutor/turns/{turn_id}/events` | `Last-Event-ID` optional nonnegative integer; authenticated SSE replay |
| GET `/v1/capabilities` | Reader/tutor on only for demo; assessments/analytics/uploads/JEV off |

Pagination is `cursor` decimal offset and `limit` 1–100; follow next_cursor. There is no edition-discovery endpoint, subject query on books, glossary endpoint or structured figure/table/equation schema in this slice. Filter by returned subject_id; do not invent selectors. Empty grade/medium/edition combinations return empty lists, never arbitrary substitution. Pin returned revision explicitly thereafter. Omission is legacy-compatible only when exactly one approved revision exists; ambiguity returns 409 version_mismatch. Stale/foreign source IDs return 404. IDs match `^[A-Za-z0-9_.:-]+$`, length 1–128.

## Approved fixture and structured reader

Canonical context: grade **6**, medium **english**, track `general_secondary`, edition `demo-original-2026`, book `demo-water`, revision `demo-water-r1`, chapter `demo-r1-changes`. Original PDF is `services/api/fixtures/water-demo-r1.pdf`; it is self-authored DEMONSTRATION CONTENT, not NCTB. Serve content from this backend; do not copy Flutter's different photosynthesis corpus over it. `language=en` enables known reviewed demo questions; `bn` honestly abstains even if the UI locale is Bangla.

Section blocks: `{id,order,kind,text,source_page_id,span_start,span_end,citation_id}`. Only `heading`, `paragraph`, `pdf_fallback` exist. Preserve server order and exact source spans. Figures/tables/unsupported layouts stay on the original PDF. No invented coordinates or mathematical semantics.

## Source identity and verification

SourcePage includes `id,book_id,edition_id,revision_id,source_kind,pdf_page_index,printed_page_label,original_text,text_sha256,source_sha256,origin_url,provenance_status,extraction_method,extraction_confidence,representation,pdf_asset_path,offset_unit`.

Citation includes `id,source_chunk_id,source_page_id,book_id,edition_id,revision_id,source_sha256,page_text_sha256,pdf_page_index,printed_page_label,span_start,span_end,quote,verification_status,pdf_asset_path,offset_unit,highlight_mode`. Retain every field. Source IDs are revision-scoped and server-generated. No caller/model may assert verification. The authenticated canonical source/chunk, full lineage, original PDF checksum/text, exact half-open Unicode **code-point** span and quote are checked before `verified_excerpt`. `mock` is demonstration provenance, not real curriculum approval. `verified_excerpt` is an exact excerpt, not an educational correctness certificate. The only highlight mode is `text_span_beside_pdf`.

Index 0 maps printed **D-7**; index 1 maps **D-8**. Open the zero-based physical index. The printed label is an authored source-record label, not the PDF page number. PDF bytes must hash to source_sha256 on download **and cache reuse**. Resolve citation book/revision, never activeBook. Mismatch/unavailable content must not produce a matched/verified UI. Only authenticated learners can read this shared approved demo catalogue; sessions/turns are private to verified UID. No per-student content entitlement exists yet.

## Idempotency, persistence and streaming

Both POSTs require `Idempotency-Key`: 8–128 characters `[A-Za-z0-9_.:-]+`. Create one key for each logical user action and retain it across transport retries/token refresh. Session keys are scoped to UID+session-create; turn keys to owned session+turn-create. Different users may reuse a string. Different sessions may use the same turn key. Same scope/key/body replays the original response and request_id; conflicting body gives 409. Optional-field defaults are normalized by schema; chapter list order is significant. PostgreSQL transaction/advisory lock and unique constraints enforce consistency. No migration or key-expiry job is planned.

Turn generation is synchronous, deterministic and verified before the 202 acceptance; the complete finite event log is saved atomically. This is not live token generation. SSE is a read-only replay: sequence/id 1..N, start → retrieving → verifying → citation(s) → answering → delta → complete. All frames contain `{status,contract_version,request_id,sequence,turn_id,event,data}`; the frame event name/id match JSON event/sequence. request_id identifies the accepted POST, not the GET; events_path and accepted response bind session/turn. No separate session_id field is added to events.

Unknown/bn questions emit unsupported complete with empty claims/citations. Provider failure/timeout before acceptance is a normal 503/504 JSON envelope, with no saved turn/events. This implementation does not emit runtime SSE error events/heartbeats or support a cancel endpoint. A failed persisted-event verification returns JSON 503 **before streaming**, never stale verified content. Revoked revision returns 404. Error-event DTO remains reserved from S1.

Disconnecting GET stops delivery but cannot undo accepted turn. Reconnect to the same path with Last-Event-ID of last fully processed frame; ignore duplicate sequence IDs. Cursor N returns an empty 200 stream; cursor>N returns 409; invalid cursor 422. Replay revalidates canonical evidence. A POST cancelled before commit rolls back; if commit/response delivery is ambiguous, retry the same key/body to learn the durable result. Never create a new POST merely because its stream failed. GET timeouts/offline errors can retry same URL/cursor; POST retries retain key/body. No promise of resumable unfinished generation or background jobs.

## Errors, isolation and offline behavior

401 unauthenticated (WWW-Authenticate Bearer), 403 forbidden, 404 not_found, 409 conflict/version_mismatch, 422 validation_error, 429 quota_exceeded (Retry-After), 503 capability_disabled/dependency_unavailable, 504 timeout. Retryable is true only for 429/503/504; lost transport delivery also requires same-key recovery. Decode JSON errors even on PDF/SSE routes. Respect quotas and backoff; do not loop on 401/404/409/422. Client refreshes once where appropriate.

Server UID comes solely from verified bearer. Every tutor operation filters ownership; JSON fields cannot override it. Flutter must scope private caches/sessions/drafts by UID+source revision and clear/cancel on logout/change. Do not log tokens/questions. No server offline inference, reader package/sync, or account deletion interface exists; show honest offline/retry, and keep bundled demo labelled separately.

## Compatibility and scope

No endpoint rename, removed field, new required JSON field or OpenAPI version change is planned. Explicit environment auth modes and rejection of emulator variables in signed/production configurations are intentional startup-security restrictions. The old public-string demo entrypoint is retired; it now refuses startup and directs callers to the Auth Emulator. Production/development reject injected test verifiers; only env=test permits them. This intentionally removes an insecure development shortcut without changing HTTP routes. Existing injected test identities remain tests only. Any further incompatible change must be recorded here before consumption.

Machine-readable requests: `requests.json`; captured actual Phase 0C responses/events in `examples/` (IDs in these captures are examples, not reusable sessions). OpenAPI: `contracts/openapi.yaml` (JSON-serialised, valid YAML 1.2), generated from contracts/build.py and schemas.py; the running service serves the identical document at `/openapi.json` outside production, and tests assert all three are equal. The separate 19-case `audit-requirements.json` maps every failed audit assertion; D01 missing auth, D10 privacy, D12 zoom/accessibility are additional review findings, not invented twentieth assertions.

OpenAI remains the future backend-only provider: text-embedding-3-large quality candidate vs text-embedding-3-small bounded benchmark, Qdrant/BM25 hybrid retrieval, Responses API, citation verification, rate limits and per-request usage metering. This phase uses deterministic responses with zero-token usage. No external experiment, voice/video, media/3D or cloud deployment.

References: [Firebase Auth Emulator](https://firebase.google.com/docs/emulator-suite/connect_auth), [Firebase ID-token verification](https://firebase.google.com/docs/auth/admin/verify-id-tokens). Runtime details and measured tests will be in BACKEND-HANDOFF.md after implementation.
