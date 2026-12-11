# ADR 0006: Revocation of open sessions, local copies and issued citations

- Date: 2026-11-29 (Asia/Dhaka)
- Status: Accepted. Amends decision 6 and the last consequence of [ADR 0005](0005-source-rights-and-attribution.md).
- Context: the Phase D-R2 audit ([remediation report](../phase-d-r2-1/PHASE-D-R2-1-REMEDIATION-REPORT.md)).

## Context

ADR 0005 made the server the only authority and the app online first. The audit showed that this held for each request but not over time:

- content already open was never asked for again;
- a book that dropped out of the catalogue kept its download;
- a server-sent 504 counted as being offline;
- the index of cached PDFs lived only in memory;
- citation IDs were predictable enough to walk a book under an excerpts-only permission.

## Decision

1. **Access is re-checked while the app is open.** Every catalogue provider watches one epoch. It is bumped:
   - when the app resumes;
   - every `accessFreshness` (5 minutes) while the app stays in the foreground;
   - when the server refuses a revision.

   Bumping refetches the whole chain together. The reader fetches the section it shows from the catalogue on every open; the cached outline is used only for navigation. An answer citing a refused revision is cleared. Only a newly refused revision bumps the epoch, so a repeated refusal cannot loop.
2. **"Offline" means no response arrived.** A downloaded copy is used only when `ApiException.serverUnreachable` is true, which requires a missing status code and a `network` or `timeout` code. Every HTTP response, including 504, is the server's answer.
3. **Downloads are reconciled per revision.** Once per online session, each downloaded revision is checked with `GET /v1/catalog/revisions/{id}/availability`. A copy is withdrawn only on that endpoint's explicit answer for that revision. A filtered listing, a missing response or a server error withdraws nothing. The endpoint gives the same answer for unknown and hidden revisions.
4. **Withdrawal is persistent and recorded first.** A per-account rights ledger (`rights.json` in the learner's folder, written synchronously and atomically) records:
   - withdrawn revisions, before any file is deleted;
   - the revision each cached PDF belongs to.

   A withdrawn revision is never read and its PDFs are never opened, even if deleting the files failed. Pending deletions are retried on start. A tombstone is lifted only when the server serves the revision again and its old files are confirmed gone. An unreadable ledger means lost trust: no downloaded copy is read offline until the server confirms each one again.
5. **Rendering PDFs are per account.** They are kept under the learner's folder (removed at sign-out), not in the shared temporary directory.
6. **Downloads check before they start and before they are published.** A download in progress cannot publish a copy whose revision was withdrawn meanwhile, or whose permission ended.
7. **Citations are issued, not enumerable.** Under an excerpts-only permission, a citation opens only for the learner it was issued to, in a stored answer (`issued_citations`). Each learner has an allowance of quoted characters per file per 24 hours:
   - the grant's `max_total_excerpt_chars` when it states one;
   - otherwise 10 × the per-answer limit (10 × 2,000 when none is stated).

   Quotes the learner already holds cost nothing. Replays show no more than was issued. Whole-page permissions are not metered.
8. **Migrations never broaden.** A downgrade that would make any recorded grant permit more than it does now is refused before anything changes.

## Consequences

- An online learner keeps seeing content for at most one freshness interval after a passive revocation, plus the request time. Any navigation, any refusal and every resume shorten that.
- Reading online costs a few more requests: the section on every open, and a full refresh every five minutes.
- A failed deletion leaves a file on disk that the app will not read; the file is reported, not ignored.
- The default allowance is a project choice, not a rights holder's term. Before any excerpts-only grant is used, the holder's aggregate limit must be recorded in `max_total_excerpt_chars`.
- Still not recallable: copies on a device that never reconnects, text already sent to an AI service, and what learners have already read.

## Later changes

[ADR 0007](0007-withdrawal-coordinator-and-answer-freshness.md) amends decisions 4, 6 and 7:

- one component (`OfflineLibrary.withdraw`) now owns withdrawal, and deletion is confirmed on disk before it is recorded;
- a display-only re-grant restores nothing;
- publication and withdrawal are serialised per revision;
- an excerpts-only grant must state the holder's per-answer limit, aggregate allowance and period, with no default;
- AI Teacher answers are replayed under today's terms on every access check.
