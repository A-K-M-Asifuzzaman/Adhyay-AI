# Architecture decision records

Each record states one decision, the alternatives considered and how the decision will be checked. A record is never rewritten after acceptance; a later record supersedes or amends it.

| ADR | Decision | Status |
|---|---|---|
| [0001](0001-foundation.md) | Backend foundation and interface boundary | Proposed (historical) |
| [0002](0002-live-api-foundation.md) | Live API on PostgreSQL | Accepted |
| [0003](0003-openai-provider.md) | OpenAI as primary embedding and generation provider | Accepted; see 0017 |
| [0004](0004-rag-pipeline.md) | Ingestion, hybrid retrieval and generation | Accepted |
| [0005](0005-source-rights-and-attribution.md) | Conditional source rights and attribution | Accepted |
| [0006](0006-revocation-and-local-copies.md) | Revocation of sessions, local copies and citations | Accepted |
| [0007](0007-withdrawal-coordinator-and-answer-freshness.md) | Withdrawal coordinator and answer freshness | Accepted |
| [0008](0008-installation-bound-trust-and-access-deadlines.md) | Installation-bound trust and access deadlines | Accepted |
| [0009](0009-web-frontend-nextjs.md) | Native web frontend in Next.js beside the Flutter app | Proposed (W00) |
| [0010](0010-same-origin-api-routing.md) | One origin for web and API, no CORS | Proposed (W00) |
| [0011](0011-browser-authentication.md) | Firebase ID tokens in the Authorization header; no auth cookies | Proposed (W00) |
| [0012](0012-progressive-verified-tutor-streaming.md) | Emit tutor progress early; show only verified sentences | Proposed (W00) |
| [0013](0013-server-side-roles-and-cohort-authorisation.md) | Roles, cohorts and consent decided on the server | Proposed (W00) |
| [0014](0014-official-textbooks-on-the-web.md) | Delivery paths for official textbooks in a browser | Proposed (W00) |
| [0015](0015-contract-first-typescript-client.md) | Generated TypeScript types from the OpenAPI contract | Proposed (W00) |
| [0016](0016-postgres-job-queue.md) | PostgreSQL job table for background work | Proposed (W00) |
| [0017](0017-model-provider-independence.md) | Provider interfaces and a separate inference service | Proposed (W00); amends 0003 only if accepted by the owner |
| [0018](0018-containerised-single-region-deployment.md) | Containerised modular monolith, single region | Proposed (W00) |

The [review packet](REVIEW-PACKET-0009-0018.md) lists trade-offs, risks, feasibility evidence and open questions for the independent reviewer.

Records 0009 to 0018 were written in W00 for the web platform described in [`docs/web-v3/`](../web-v3/README.md).
