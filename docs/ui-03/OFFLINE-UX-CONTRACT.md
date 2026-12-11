# Offline library UX contract

The original account-scoped repository and rights ledger remain authoritative. UI does not create a new authorization cache.

| UI state | Underlying evidence |
|---|---|
| Download offered | Exact current book revision supports copies in the existing model; the operation checks the server again before starting and immediately before atomic publication. |
| Downloading | In-progress record from `offlineDownloadsProvider`, with accessible work status and actual done/total when known. |
| Downloaded | The current listing has a verified entry for this exact book and revision. Success is never inferred from a completed bar, previous `AsyncValue` data or an older revision. |
| Offline reading | The repository returned a trusted offline copy after a response-less failure, with the real download date. An HTTP refusal cannot select this state. |
| Revalidation required | The installation-bound ledger reports lost trust. No unverified title or reading action is projected from storage. |
| Failure or damaged | Real operation error or verified listing indicator, with retry and no optimistic success. |
| Withdrawal pending | Ledger tombstone recorded; cleanup is not yet confirmed. No protected identifiers are exposed by the generic library notice. |
| Access withdrawn | Confirmed ledger withdrawal, shown without the previous title when the catalogue no longer authorizes it. |
| Online only | Current rights do not permit a local copy; no Download action. |

Older downloaded revisions are never substituted for the current one. Existing removal controls remain. Device backup exclusion, missing-ledger fail-closed behavior, verified deletion, per-revision race protection, and the documented bounds of genuine offline use are unchanged.
