# 04 System architecture

## Summary

Adhyay AI 3.0 is a **modular monolith with a separate browser frontend**. The existing FastAPI service stays the single authority for identity checks, authorisation, rights, grading and AI. A new Next.js application in `apps/web/` renders the interface. A reverse proxy serves both from one origin. Heavy model inference moves out of the API process into one internal inference service when the API runs more than one worker.

Nothing in the target needs microservices, Kubernetes, a message broker or a new backend language. The reasons are in the ADRs linked below.

## Context

```mermaid
flowchart LR
  S[Student] --> W
  T[Teacher] --> W
  A[Admin / reviewer] --> W
  W["Adhyay web<br/>(browser)"] -->|"sign-in"| FA["Firebase Authentication"]
  W -->|"HTTPS, one origin"| P["Reverse proxy"]
  P -->|"everything else"| N["Next.js server<br/>public pages, app shell"]
  P -->|"/api/ (prefix stripped),<br/>/v1/, /health, /applink/"| API["FastAPI API"]
  M["Flutter app (existing)"] -->|"HTTPS, /v1/ and /health"| P
  X["SMS and USSD provider"] -->|"/applink/ (when enabled)"| P
  API --> PG[("PostgreSQL")]
  API --> Q[("Qdrant")]
  API --> B[("Blob store")]
  API --> INF["Inference service<br/>embed · rerank · NLI · OCR · LLM"]
  J["Worker<br/>(same codebase)"] --> PG
  J --> Q
  J --> B
  J --> INF
  W -. "official link only, unless a grant allows more" .-> NCTB["nctb.gov.bd"]
```

The Flutter app keeps working against the same API. Nothing in the web plan changes the mobile contract except additive operations, and the proxy keeps the paths the app uses today ([ADR 0010](../adr/0010-same-origin-api-routing.md)).

## Containers and responsibilities

| Container | Technology | Owns | Does not own |
|---|---|---|---|
| Browser app | React, TypeScript, Next.js client components | Rendering, input, local UI state, offline cache where allowed | Any authorisation decision, any grading, any answer key |
| Next.js server | Next.js App Router, Node, `output: "standalone"` | Static and server-rendered public pages, app shell, fonts, images, security headers for HTML | Learner data. It holds no API secrets and does not call the API with a learner's token |
| Reverse proxy | Caddy or nginx (W10 decides) | TLS, HTTP/2, one origin, path routing, request size limits, SSE without buffering | Business rules |
| API | FastAPI (existing), Uvicorn workers | Contract, identity verification, roles, rights, retrieval, generation, verification, grading, learner model, audit events | Long-running batch work |
| Worker | Same Python codebase, separate process | Ingestion, OCR, indexing, question generation, evaluation runs, exports, data deletion jobs | Serving learner requests |
| Inference service | Python process hosting the embedding, reranker and NLI models; Ollama (or equivalent) for generation | Model execution behind a provider interface (ADR [0017](../adr/0017-model-provider-independence.md)) | Prompts, policy, citation checks (those stay in the API) |
| PostgreSQL 16 | Existing | All relational state, job queue (ADR [0016](../adr/0016-postgres-job-queue.md)), audit log | Vectors |
| Qdrant | Existing | Dense vectors keyed by revision, block and embedding spec | Source of truth for text (PostgreSQL is) |
| Blob store | Local filesystem today, S3-compatible interface later | Source PDFs, page images, exports | Anything a learner can fetch without an API check |

## Backend modules

The backend is already split by module with a dependency test (`services/api/tests/test_architecture.py`). 3.0 keeps those boundaries and adds four modules.

| Module | Files today | 3.0 change |
|---|---|---|
| Identity | `identity.py`, `firebase_identity.py` | Principal gains roles and memberships loaded from PostgreSQL ([0013](../adr/0013-server-side-roles-and-cohort-authorisation.md)) |
| Catalogue and sources | `catalog.py`, `sources.py`, `revision.py`, `nctb_links.py`, `library.py` | Block geometry, concept tags, edition lifecycle states |
| Rights | `rights.py`, `content_policy.py` | Unchanged rules; new audiences (`cohort`, `school`) and the web delivery path ([0014](../adr/0014-official-textbooks-on-the-web.md)) |
| Reader | `reader.py` | Annotations (bookmarks, highlights) |
| Tutor | `tutor.py`, `conversations.py`, `modes.py`, `followups.py`, `turn_admission.py` | Progressive event emission ([0012](../adr/0012-progressive-verified-tutor-streaming.md)) |
| Retrieval | `multilingual_rag.py`, `multilingual_index.py`, `corpus_retrieval.py`, `retrieval.py`, `banglish.py`, `cross_encoder.py` | Structure-aware chunks, contextual retrieval experiments ([07](07-ADVANCED-RAG-ARCHITECTURE.md)) |
| Generation and verification | `generative_teacher.py`, `openai_tutor.py`, `grounding.py`, `claim_check.py`, `entailment.py`, `numeric.py`, `quantities.py`, `semantic_verifier.py` | Provider interface; sentence-level verification pipeline |
| Maths and vision | `math_solver.py`, `visualization.py`, `exercise.py`, `vision_exercise.py`, `study_tools.py` | Image quality gate, confirmation flow, evaluation set |
| Practice | `practice.py`, `practice_bank.py`, `practice_generator.py` | Assignments, timed tests, review workflow |
| Learning | `learning.py`, `progress.py` | Concept graph, misconception tags, model versioning |
| AI spend | `ai_ledger.py` | Unchanged; reports per provider |
| Channel | `applink/` | Unchanged (SMS and USSD) |
| **New:** organisations | | Schools, cohorts, memberships, invitations, consent records |
| **New:** assignments | | Teacher assignments and due dates |
| **New:** audit | | Append-only audit events |
| **New:** jobs | | PostgreSQL-backed job queue and worker entry point |

## Frontend architecture (`apps/web/`)

| Concern | Decision | Reason |
|---|---|---|
| Framework | Next.js App Router, React, TypeScript strict | Public, indexable bilingual pages plus an app shell in one deployable; built-in font and code-splitting pipeline. ADR [0009](../adr/0009-web-frontend-nextjs.md) |
| Rendering | Public pages and the app shell pre-rendered at build time. Authenticated workspace rendered on the client inside that shell | Learner data never passes through the Node server; caching of private data on the server is impossible by construction |
| Mutations | Always the FastAPI API from the browser. No Next.js server actions for learner data | One authority for authorisation and validation |
| API client | Generated from `contracts/openapi.yaml`; typed SSE reader from the contract's `x-event-schema` | ADR [0015](../adr/0015-contract-first-typescript-client.md) |
| Server state | TanStack Query: caching, retries with backoff, request cancellation, offline pause | Replaces hand-written loading and error logic; mirrors what Riverpod does in the app |
| Client state | React state and the URL. The reader location, open citation and filters live in the URL so they survive reload and can be shared with a teacher | No global store until a measured need |
| Authentication | Firebase Web SDK; ID token in the `Authorization` header; no auth cookies in 3.0 | ADR [0011](../adr/0011-browser-authentication.md) |
| PDF | pdf.js in a web worker, with the text layer for selection | Mature, Apache-2.0, works with authenticated fetches |
| Maths | KaTeX rendering to MathML and HTML | Accessible output; no runtime network fetch |
| Internationalisation | Locale in the path (`/bn/...`, `/en/...`), ICU messages | Bookmarkable, indexable per language; same message format as the Flutter ARB files |
| Styling and components | Design tokens as CSS custom properties; accessible headless primitives; choice of library made in W01 against the criteria in [10](10-DESIGN-SYSTEM-STRATEGY.md) | Avoid choosing a component library before the design system exists |
| Offline | Service worker for the app shell; book data only where the grant allows offline copies | ADR [0014](../adr/0014-official-textbooks-on-the-web.md) |
| Testing | Vitest and Testing Library for units; Playwright for journeys, accessibility (axe) and visual checks | [13](13-TESTING-AND-AI-EVALUATION.md) |

Proposed layout, created in W01:

```text
apps/web/
  app/[locale]/(public)/...      landing, about, privacy, catalogue pages
  app/[locale]/(app)/...         student workspace (client-rendered)
  app/[locale]/(teach)/...       teacher workspace (W08)
  app/[locale]/(admin)/...       administration (W08)
  src/api/                       generated client + SSE reader (generated files committed, drift-checked)
  src/design/                    tokens, primitives, patterns
  src/features/<feature>/        one folder per feature; features do not import each other
  src/i18n/                      messages (bn, en)
  tests/                         Vitest; e2e/ for Playwright
```

The "features do not import each other" rule matches the mobile app's `layering_test.dart` and is enforced by a lint rule in W01.

## Key request flows

### Ask the AI Teacher

```mermaid
sequenceDiagram
  autonumber
  participant B as Browser
  participant API as FastAPI
  participant R as Retrieval
  participant I as Inference service
  participant V as Verifier
  B->>API: POST /v1/tutor/sessions/{id}/turns (Bearer, Idempotency-Key)
  API->>API: verify token, owner, scope, rights, admission
  API-->>B: 202 turn_id
  B->>API: GET /v1/tutor/turns/{id}/events (Bearer, Last-Event-ID)
  API-->>B: start, then status: retrieving
  API->>R: scoped hybrid retrieval
  R->>I: embed, rerank
  API-->>B: status: answering
  API->>I: generate (cited passages only)
  loop each sentence
    API->>V: claim check + NLI + numbers
    V-->>API: supported / removed
    API-->>B: delta (verified sentence) + citation
  end
  API-->>B: complete
```

The steps after the `202` describe the target in ADR [0012](../adr/0012-progressive-verified-tutor-streaming.md). Today the API computes the whole answer inside the `POST` and the event stream replays stored events, so the first visible text arrives only when everything is finished.

### Open a cited page

The citation carries `revision_id`, `page_id` and span offsets. The browser loads the page text (`getSourcePage`) and, only if `pdf_download` or a full-page display grant allows it, the page image or PDF. The span is highlighted in the text view in every case and on the page image once block geometry exists ([05](05-DATA-ARCHITECTURE.md#block-geometry-and-document-structure)).

### Teacher views a cohort

The API resolves the teacher's memberships, checks that each student in the cohort has an active membership and a consent record covering the requested data, and returns aggregates computed on the server. Groups of fewer than 10 students are not shown. There is no operation that returns a student's conversations. Every such read writes an audit event.

## The proposed stack, checked against the existing system

| Layer | Proposed | Verdict | Reasoning |
|---|---|---|---|
| Web frontend | Next.js, React, TypeScript | **Adopt, conservatively** | Needed for public bilingual pages and a fast app shell. Used without server actions or server-side learner data ([0009](../adr/0009-web-frontend-nextjs.md)) |
| UI architecture | Reusable accessible component system | **Adopt** | Built on headless primitives in W01 |
| Application backend | Existing FastAPI | **Reuse** | 65 contract operations, 1,455 backend tests [M], rights and verification logic that took months to get right |
| API contracts | OpenAPI with generated TypeScript client | **Adopt** | The contract is already generated from code and drift-checked in CI [M] |
| Authentication | Existing Firebase, hardened for web | **Reuse with changes** | Bearer tokens work unchanged; web adds server-enforced MFA for staff, a session policy and "sign out everywhere" ([0011](../adr/0011-browser-authentication.md)) |
| Relational database | PostgreSQL | **Reuse** | 32 tables, 22 migrations, integrity rules in the database |
| Vector retrieval | Qdrant | **Reuse** | Versioned collections already keyed by embedding spec |
| AI processing | Python | **Reuse** | All model, retrieval and verification code is Python |
| Streaming | Existing SSE | **Reuse protocol, change emission** | Format, replay and ownership checks are sound; emission must become progressive ([0012](../adr/0012-progressive-verified-tutor-streaming.md)) |
| Background processing | Queue only if justified | **PostgreSQL job table** | Workloads are low-rate and already need the database; a broker adds an operational dependency for no measured gain ([0016](../adr/0016-postgres-job-queue.md)) |
| Object storage | Provider-independent | **Adopt an interface** | Today a local directory; an S3-compatible adapter when deployed |
| Deployment | Containers, reproducible | **Adopt** | Docker images and Compose for one host; no orchestrator ([0018](../adr/0018-containerised-single-region-deployment.md)) |
| Testing | Pytest, frontend unit tests, Playwright | **Adopt** | Pytest exists; the web adds Vitest and Playwright |
| Observability | Logs, metrics, tracing where useful | **Adopt in stages** | Structured logs and `Server-Timing` exist. Add metrics in W10. Tracing only across API, worker and inference service, where it answers real questions |

### Not introduced, and what would change that

| Technology | Not now because | Would reconsider when |
|---|---|---|
| Microservices | One team, one deployable is enough; module boundaries are enforced by tests | A module needs an independent release cadence or a different scaling profile that the inference service split does not cover |
| Kubernetes | One or two hosts are enough for the pilot scale in [12](12-PERFORMANCE-AND-SCALABILITY.md) | Sustained load needs more hosts than Compose plus a load balancer handles well |
| Redis | PostgreSQL covers queues, rate counters and idempotency; TanStack Query caches on the client | Measured database load from hot reads or rate limiting |
| Kafka | No event-streaming requirement | Never expected at this scale |
| Rust or Go | No CPU-bound path outside model inference, which is already native code | A profiled hot path that Python cannot meet |
| GraphQL | The REST contract is complete and generated | Never expected |
| Flutter Web | Large initial download, weak text selection and SEO, poor fit for a document reader | Not reconsidered ([0009](../adr/0009-web-frontend-nextjs.md)) |
