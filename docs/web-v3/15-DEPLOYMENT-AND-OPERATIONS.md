# 15 Deployment and operations

Nothing in this document is deployed during W00. It defines how W10 and W11 will run the platform. Hosting provider and region are owner decisions ([ADR 0018](../adr/0018-containerised-single-region-deployment.md)).

## Environments

| Environment | Purpose | Data | Auth |
|---|---|---|---|
| Local | Development | Synthetic accounts, self-authored books | Firebase Auth Emulator |
| CI | Automated tests | Disposable databases per run | Auth Emulator |
| Staging | Release candidates, end-to-end and load tests, DAST | Synthetic only; never a copy of production learner data | Separate Firebase project |
| Production | Learners | Real | Production Firebase project |

Staging uses the same images as production. Configuration differs only through environment variables, validated at start-up by the existing `Settings` model, which already refuses inconsistent combinations (for example emulator settings outside emulator mode).

## Delivery pipeline

```mermaid
flowchart LR
  PR["Pull request"] --> CI["CI: lint, types, unit, contract,<br/>component, visual, e2e smoke,<br/>a11y, security headers, bundle budgets"]
  CI --> REV["Review (required)"]
  REV --> DEV["Merge to dev"]
  DEV --> IMG["Build images, SBOM,<br/>vulnerability scan, tag by commit"]
  IMG --> STG["Deploy to staging"]
  STG --> GATE["Nightly e2e, load, DAST,<br/>AI evaluation (dev sets)"]
  GATE --> REL["Release PR dev → main<br/>with evaluation report"]
  REL --> PROD["Deploy to production<br/>(manual approval)"]
```

Rules:

- `dev` and `main` are protected: required checks, at least one approving review, no force-push. Today neither branch is protected; enabling it is an owner action listed in the [closure](PHASE-W00-CLOSURE.md).
- Every release has a changelog, the contract version, the migration list and the evaluation report of the pipeline it ships.
- Database migrations run before the new application version starts, and are backward compatible with the previous version.
- **Rollback:** redeploy the previous image tag. Because migrations are backward compatible for one release, rollback needs no database change. A model or pipeline rollback is a configuration change back to the previous accepted pipeline version.

## Configuration and secrets

- Secrets come from the host's secret store or files mounted at runtime; never from images or the repository.
- The web bundle contains no secret; a CI check scans the built output for key patterns.
- Provider keys are scoped to the minimum permissions and rotated on a schedule and after any suspected exposure.
- Repository protections to enable (owner action): secret scanning, push protection, Dependabot alerts.

## Observability

| Signal | What | Where it starts |
|---|---|---|
| Logs | JSON, allowlisted fields only: request ID, method, route template, status, duration, error type; never bodies, tokens, questions, answers or passages | Exists in the API; the web server and worker follow the same rule |
| Request timing | `Server-Timing` with queue and retrieval durations | Exists; extended with generation and verification stages in W04 |
| Metrics | Request rate, error rate and latency by route; tutor stage latencies; queue depth and 429 rate; time to first event and first verified sentence; job queue depth and age; database pool use; inference service latency and memory; Web Vitals (aggregate) | W10 |
| Traces | Across proxy, API, worker and inference service, sampled; no content in spans | W10, only where it answers a question metrics cannot |
| AI quality signals | Share of answers that are verified explanations, extracts and refusals; sentences removed by verification; student reports of wrong answers | W04 onward |
| AI usage and cost | Tokens and requests per provider, per day and per answer; ledger reservations and refusals; cost per successful answer | Spend ledger exists; dashboard in W10. Figures stay in the operations console and owner reports, not in the repository |
| Audit | `audit_events` | W08 |

## Service levels for the pilot [T]

| Objective | Target |
|---|---|
| Availability of sign-in, reader and practice | 99.5 % per month |
| Availability of the AI Teacher (answer or honest fallback) | 99 % per month |
| Answer latency | Budgets in [12](12-PERFORMANCE-AND-SCALABILITY.md#budgets) |
| Support response to a safeguarding report | Same day |
| Support response to a wrong-answer report | Two working days |

Alerts fire on error budget burn rate, not on single errors, plus immediate alerts for: authentication failures spiking, cross-user access denials spiking, spend ledger near its cap, backup failure, certificate expiry.

## Backup and recovery [T]

| Data | Method | Recovery point objective | Recovery time objective |
|---|---|---|---|
| PostgreSQL | Continuous WAL archiving plus daily base backups, encrypted, in a second location | 15 minutes | 4 hours |
| Blob store (content) | Versioned object storage or daily sync to a second location | 24 hours (rebuildable from sources) | 8 hours |
| Blob store (uploads) | Not backed up (short-lived by design) | n/a | n/a |
| Qdrant | Rebuilt from PostgreSQL and the blob store; snapshots to shorten rebuild | n/a | 8 hours |
| Firebase accounts | Provider-managed; periodic export of user records for recovery planning **[review]** | Provider | Provider |
| Configuration | In the deployment repository (no secrets) | Every change | 1 hour |

A restore drill into a fresh environment runs before the pilot and every quarter after, timed against the objectives. Backups are deleted on the same schedule as the data they hold, so account deletion is not undone by a restore: the deletion tombstones are re-applied after any restore.

## Incident response

| Severity | Examples | Response |
|---|---|---|
| S1 | Learner data exposed to another person; account takeover at scale; harmful content shown to a child; rights holder demands takedown | Page the on-call owner immediately; contain (disable the feature or the affected content); preserve evidence; notify as legally required **[review]**; post-incident review within five working days |
| S2 | AI Teacher unavailable; wrong answers reported in a pattern; spend cap reached | Respond within one hour in service hours; fall back to extracts or disable the AI Teacher with a clear message |
| S3 | Single wrong answer report; minor UI defect | Triage within two working days |

Safeguarding incidents (a child discloses harm, or the system shows unsafe content) follow the safeguarding policy, which names the responsible person and the escalation path **[review]**. Engineering provides the reporting channel, the evidence (without exposing more data than needed) and the ability to disable features quickly.

## Support

- In-product "Report a problem" on every answer and every screen, carrying the request ID and nothing else unless the user adds it.
- A published contact for schools, guardians and rights holders.
- Runbooks written in W10: deploy, rollback, restore, rotate keys, disable the AI Teacher, revoke a grant, delete an account on request, export a user's data, respond to a takedown, respond to a data breach.

## Model operations

- Each pipeline version (retrieval spec, generator, verifier, thresholds) is named and recorded with every answer.
- Promotion of a new version needs its evaluation report ([13](13-TESTING-AND-AI-EVALUATION.md#cadence)) and owner approval.
- Rollback is a configuration change to the previous version.
- Paid providers are off unless an approved cap is configured; the ledger fails closed.
