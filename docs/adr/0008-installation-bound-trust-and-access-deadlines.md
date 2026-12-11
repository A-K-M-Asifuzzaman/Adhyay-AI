# ADR 0008: Installation-bound trust, access deadlines and app-switcher privacy

- Date: 2026-11-30 (Asia/Dhaka)
- Status: Accepted. Builds on [ADR 0007](0007-withdrawal-coordinator-and-answer-freshness.md).
- Context: [Phase D-R2.3 report](../phase-d-r2-3/PHASE-D-R2-3-FINAL-HARDENING-REPORT.md).

## Context

ADR 0007 left three gaps:

- Downloads restored from a device backup taken before backups were excluded came back with their old rights record and were trusted until the first online check.
- Content on screen could stay up to five minutes after access ended, and longer if a request hung.
- The operating system's app-switcher snapshot could show textbook content.

## Decision

1. **Installation-bound trust.** At first start the app creates a random installation identifier and keeps it where no backup reaches:
   - Android: the app's no-backup directory;
   - iOS: a folder marked excluded from backup.

   The rights record stores that identifier and the learner's folder. A record whose identifier or folder differs is lost trust: a restore, a device transfer, another account, or a record written before records were bound. All its downloaded copies stay unreadable, offline included, until the server confirms each for offline use again. Tombstones in such a record are kept.

   An identifier that cannot be stored is replaced on each run, which fails closed. Detection needs no platform restore signal, because the identifier itself is never backed up.
2. **Shorter, bounded freshness.**
   - The access check runs every `accessFreshness`: 120 seconds by default, set at build time between 30 and 300 seconds.
   - Every authorization request (catalogue reads, the active book, the AI Teacher's replay) has a hard end-to-end `accessDeadline` of 10 seconds. Past it, the request counts as unreachable.
   - The replay completes as soon as its final event arrives, without waiting for the stream's connection to close.
3. **App-switcher privacy.**
   - **In the app:** an opaque cover showing only the app's name replaces every screen while the app is inactive, hidden or paused. It is excluded from accessibility and input. On return it stays until the access check has answered, or the deadline has passed.
   - **Android 13 and later:** the Recents snapshot is disabled with `setRecentsScreenshotEnabled(false)`.
   - **iOS:** the scene delegate covers the window when the scene resigns active, before the switcher snapshot is taken.
   - **Screenshots are not blocked:** `FLAG_SECURE` is not used. Blocking screenshots is a separate decision.

## Consequences

- **Worst-case exposure:**
  - content left open while the server answers: one interval (measured 120 s);
  - a hanging request: interval plus deadline (measured 129 s for an answer; the reader hides content as soon as a check starts);
  - on resume: covered until checked (measured 10 s against a hanging server).
- **Re-confirmation after upgrade:** existing installations re-confirm their downloads once, online, after updating, because their records are not yet bound.
- **Android before 13:** the Recents snapshot depends on the in-app cover being drawn in time, which is not guaranteed.
- **Detection limits.** Restoring both the identifier and the record (for example by copying the device's whole data directory) is not detected. Neither is a device-level copy on a rooted or jailbroken device.
