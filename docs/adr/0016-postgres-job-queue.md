# ADR 0016: Background work runs from a PostgreSQL job table

- Date: 2026-12-24 (Asia/Dhaka)
- Status: Proposed (W00). Revised on 24 December 2026 after the independent audit. Needs a person's acceptance and the owner's agreement.
- Context: [04 System architecture](../web-v3/04-SYSTEM-ARCHITECTURE.md), [15 Operations](../web-v3/15-DEPLOYMENT-AND-OPERATIONS.md).

## Context

Several workloads must not run inside learner requests: book ingestion and OCR, reindexing, question generation and checking, evaluation runs, report exports, and account deletion. Today they run as command-line tools. They are infrequent (minutes to hours apart), long-running, and already read and write PostgreSQL.

## Decision

1. Add a `jobs` table: kind, arguments (validated JSON), status, attempts, run-after time, lease owner and lease expiry, result summary, error code, created by.
2. Workers claim jobs with `SELECT ... FOR UPDATE SKIP LOCKED`, hold a lease, and renew it while running. An expired lease makes the job claimable again. Every job handler is idempotent.
3. Workers are the same Python codebase started with a different entry point, one job at a time per worker by default, because most jobs use the shared inference service.
   **Account deletion has its own worker.** Jobs carry a `queue` name, `privacy` or `default`. One worker process serves only `privacy` (deletion, export, withdrawal of consent), so a long OCR or indexing job can never delay a person's deletion request. It needs no models and little memory.
4. Job arguments never contain textbook passages or learner free text; they reference IDs.

## Alternatives considered

| Option | Why not |
|---|---|
| Celery or RQ with Redis | Adds Redis and a second source of truth for job state; no measured throughput need |
| A managed cloud queue | Ties the design to one provider before a hosting decision |
| Keep command-line tools only | No retries, no visibility, no way to start work from an admin screen |

## Consequences

- Job throughput is bounded by PostgreSQL, which is far above the expected rate.
- Job state is backed up and restored with everything else.

## Verification

- With the default worker busy on a job that never ends, an account deletion still completes (test).
- Tests for claim, lease expiry, retry with backoff, idempotent re-run and cancellation.
- Reconsider when the job table exceeds a sustained rate that measurably loads the database (threshold set in W10 from monitoring).
