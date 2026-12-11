# ADR 0007: One withdrawal coordinator, explicit excerpt terms and answer freshness

- Date: 2026-11-30 (Asia/Dhaka)
- Status: Accepted. Amends [ADR 0006](0006-revocation-and-local-copies.md) decisions 4, 6 and 7.
- Context: the D-R2.1 second-pass review ([closure report](../phase-d-r2-2/PHASE-D-R2-2-SECURITY-CLOSURE-REPORT.md)).

## Context

The second pass found five problems in ADR 0006's implementation:

1. Two components changed rights state on the device. The catalogue repository wrote tombstones directly, which hid a download from the code that should have deleted it.
2. Deletion was sometimes recorded before it had happened.
3. A display-only re-grant lifted the tombstone.
4. A download could publish after a withdrawal.
5. An excerpts-only book could be served under an engineering default, and AI Teacher answers stayed on screen indefinitely while offline.

## Decision

1. **One owner of withdrawal.** `OfflineLibrary.withdraw` is the only way a local copy stops being usable; the catalogue repository hands refusals to it. It:
   - records the tombstone first;
   - finds the revision's files on disk (records, temporary files, the downloaded PDF and rendering PDFs), not through any filtered listing;
   - deletes them, then confirms on disk.

   `deleted` is recorded only when nothing remains and no download of the revision is still running. Every PDF found for the revision is kept with its tombstone, so a PDF that outlives the record naming it is still deleted.
2. **No restore by display.** A tombstone is lifted only when a new download is authorized by the server for offline use, and only after the old files are confirmed gone. Serving the book online again restores nothing.
3. **Lost trust.** A rights record that is missing next to protected files, unreadable, truncated or in another format makes every downloaded copy unreadable until the server confirms it. A download writes the record before it publishes anything, so a first start is never mistaken for a lost record.
4. **Sign-out.** The folder is closed first, so nothing in it is readable, and the rights record is deleted last. A failure is reported. An unfinished sign-out is completed before the folder can be used again; another account deletes the folder and never reads it.
5. **Race-safe publication.** Publishing a download and purging a withdrawn revision run under a per-revision lock (a chain of futures per revision, so other revisions are not held up). Every withdrawal synchronously bumps a per-revision generation, and a download publishes only under the generation it was authorized with. A superseded download stops early and does not ask the server again.
6. **Explicit excerpt terms (server).** An excerpts-only display grant states the holder's per-answer limit, aggregate allowance and allowance period (`excerpt_allowance_hours`, 1 to 8,784). Missing, invalid or contradictory terms are refused at three points:
   - when a grant is recorded;
   - by a check constraint on new rows (migration 0012);
   - when serving.

   An earlier incomplete grant is kept as evidence but never makes a book visible. There is no default allowance. The allowance is counted per file (book and PDF checksum), the scope a grant covers, across every revision of that file.
7. **Answer freshness.** On every access check (resume, every five minutes, any refusal) the AI Teacher asks the server to replay the stored turn. The replay applies today's terms: expiry, audience, excerpt limits, attribution.
   - The replay replaces the answer on screen.
   - A refusal or server error takes the answer down.
   - A server that cannot be reached takes down any answer quoting an external holder's text. Offline permission for a book never covers AI answers about it.
   - Self-authored demonstration answers stay.
   - A late reply never restores an answer that was replaced or taken down.
8. **Practice follows the same rule.** Stored assessments and results are shown only while the book is visible with whole pages permitted, with today's attribution and excerpt limit; otherwise the response is 404. History keeps scores, not chapter titles.
9. **No device backups of protected copies.** `offline/` is excluded:
   - Android: Auto Backup, cloud backup and device transfer;
   - iOS: `isExcludedFromBackup`, set at start.

## Consequences

- **Online exposure window.** Passive viewing lasts at most one freshness interval plus the request's timeouts (connect 8 s, receive 15 s): about 5 minutes 23 seconds.
- **Offline answers.** An answer quoting external text never survives a refresh that cannot reach the server.
- **Excerpts-only books.** None is available until the holder's limits are recorded in full. Practice is never offered for such a book.
- **Deletion failures.** A file the operating system refuses to delete stays on disk, recorded as pending and never read, until a later attempt succeeds.
- **Old backups.** A backup taken before this change could still restore copies with an older rights record. Such copies are reconciled with the server on the first online session; until then they follow the offline policy.

## Later changes

[ADR 0008](0008-installation-bound-trust-and-access-deadlines.md) binds the rights record to the installation, so restored records are not trusted. It also shortens the freshness interval to 2 minutes with a hard 10-second deadline on every authorization request, and adds app-switcher privacy.
