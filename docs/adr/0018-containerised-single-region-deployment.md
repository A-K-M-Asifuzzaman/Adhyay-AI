# ADR 0018: Containerised modular monolith, single region, no orchestrator

- Date: 2026-12-24 (Asia/Dhaka)
- Status: Proposed (W00). Revised on 24 December 2026 after the independent audit. Needs a person's acceptance and the owner's hosting decision.
- Context: [15 Deployment and operations](../web-v3/15-DEPLOYMENT-AND-OPERATIONS.md), [12 Performance](../web-v3/12-PERFORMANCE-AND-SCALABILITY.md).

## Context

The system is one API, one web server, one worker type, one inference service, PostgreSQL, Qdrant and a blob store. Expected load for the pilot and first release is tens to low hundreds of concurrently active learners ([12](../web-v3/12-PERFORMANCE-AND-SCALABILITY.md#capacity-targets)). The team is small. No hosting provider has been chosen.

## Decision

1. Every service ships as a container image built reproducibly in CI from pinned lockfiles, scanned before release, and tagged by commit. Images install production dependencies only. Pillow is imported by the page-reading code but is declared as a development dependency on `dev`; it must become a production dependency before the first image is built, and CI runs the service's import check inside the image.
2. Production runs on **Docker Compose on one or two hosts** (application host; a GPU or high-memory host for inference if needed), behind the reverse proxy from [ADR 0010](0010-same-origin-api-routing.md). PostgreSQL is a managed service where the chosen provider offers one in or near Bangladesh; otherwise a container with streaming backups.
3. Environments: `local`, `staging` (same images, synthetic data only), `production`. Configuration only through environment variables and secret files, validated at start-up (the existing `Settings` model). That includes the model address and service secret from [ADR 0017](0017-model-provider-independence.md) and the trusted proxy address from [ADR 0010](0010-same-origin-api-routing.md).
4. Deployment is a scripted pull-and-restart with health and readiness checks, and rollback by redeploying the previous tag. Database migrations are backward compatible for one release so that rollback does not need a down-migration.
5. Hosting region and provider are owner decisions, made against latency to Bangladesh, data-protection terms, cost and support.

## Alternatives considered

| Option | Why not |
|---|---|
| Kubernetes | Operational load out of proportion to two hosts |
| Serverless functions | Long-lived SSE streams and multi-gigabyte models fit poorly; cold starts |
| Platform-as-a-service for everything | Viable for web and API; the inference service and Qdrant usually are not. Remains an option per container |

## Consequences

- Horizontal scaling means more API workers on the same host first, then a second application host behind the proxy. The inference service scales separately.
- No automatic failover between hosts in 3.0. The recovery objectives in [15](../web-v3/15-DEPLOYMENT-AND-OPERATIONS.md) reflect that.

## Verification

- Staging is rebuilt from scratch from images and a backup at least once per phase from W10; the time taken is recorded against the recovery objective.
