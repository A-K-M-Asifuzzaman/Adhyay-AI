# Phase D-R2 report: correction and addendum (audit finding L4)

Date: 2026-11-29. This addendum corrects the record. The [Phase D-R2 implementation report](../phase-d-r2/PHASE-D-R2-IMPLEMENTATION-REPORT.md) and commit `ca7c195` are left unchanged, as history.

## What was written

- **Report, fix 7:** "An asynchronous cache delete could leave a refused citation's screen waiting." The fix was a synchronous single-file delete.
- **Commit `ca7c195`:** "The asynchronous delete could leave a refused citation's screen waiting; the single file is now removed synchronously, so the refusal is shown only once the copy is gone."

## What actually happened

- The wait happened only in the widget test. It was never observed in the app.
- In a fake-clock widget test (`testWidgets`), asynchronous file I/O started inside the test's zone never completes. `pumpAndSettle` therefore timed out waiting for the refusal screen. This was reproduced again in this phase: a widget test that withdraws a download stalls on the library's asynchronous file reads and deletes, both outside and between `runAsync` calls.
- On a device the same `File.delete` completes normally on the event loop. There was no production deadlock and no screen that waited in the app.

## Why the earlier description was inaccurate

- It read as an app defect ("could leave … waiting"), but it was a property of the test environment.
- It implied that the synchronous delete was needed for correctness. It is harmless: one small file, deleted on the UI isolate. But it was a workaround for the test, not a fix to the app.
- The report implied that withdrawal was covered at widget level. It was covered only indirectly, by the revoked-citation journey. `OfflineLibrary.remove`, the path that deletes downloads, was never run in a widget test.

## Withdrawal and deletion now (Phase D-R2.1)

- **Recorded before deleting.** A withdrawal is first written to the learner's rights ledger (`rights.json`, synchronous and atomic). Only then are the copy's records, its PDF and any cached rendering PDF deleted.
- **Failures are reported.**
  - `OfflineLibrary.withdraw` returns whether everything was deleted, and `remove` throws when a file survives.
  - `PdfCache.evict` returns whether the file is really gone.
  - Nothing swallows a failed deletion as success.
- **A surviving file stays unreadable.**
  - A withdrawn revision is never listed, never read offline, and its PDFs are refused by both caches.
  - Pending deletions are retried on the next start.
  - The tombstone is lifted only when the server serves the revision again **and** the old files are confirmed deleted.
- **Tests.**
  - Filesystem-failure injection in `test/security/rights_matrix_test.dart`: a failed deletion keeps the copy unreadable and is finished on restart; a recorded PDF whose file is missing; an unreadable ledger.
  - `test/features/open_session_test.dart`: "a download the server no longer allows is withdrawn in the running app" runs the withdrawal through the app as shipped (request, decision, deletion, screen), giving real time to file work.

## Remaining limitations

- Widget tests that touch real files must give that work real time (`runAsync`), or use the library's synchronous seams. This is documented in the tests that do it.
- A file the operating system refuses to delete stays on disk, unreadable by the app, until a later start succeeds. Sign-out deletes the learner's whole folder.
- A device that never reconnects keeps its copies. This is the documented offline limit (ADR 0005, ADR 0006).

---

## Correction (Phase D-R2.2, 2026-11-30)

The section "What actually happened" above overstates one point. This correction replaces it; the text above is kept as it was written.

**Inaccurate statement.** "Asynchronous file I/O started inside the test's zone never completes … This was reproduced again in this phase: a widget test that withdraws a download stalls on the library's asynchronous file reads and deletes, both outside and between `runAsync` calls."

**What the evidence shows.**

| Situation | Behaviour |
|---|---|
| Production (a device) | Asynchronous `File` operations complete on the event loop. No hang or deadlock was ever observed in the app, and there is no evidence of one. |
| `testWidgets`, fake clock, only `pump`/`pumpAndSettle` | Real asynchronous file I/O does not complete, because the test never yields to the real event loop. This is what made the D-R2 test time out. |
| `testWidgets` with `tester.runAsync(...)` gaps | The same file I/O completes during the real-time gaps. The committed test `b4f5bb9` relies on this: the library's asynchronous `entries()` reload completes and the label disappears. |
| Dio inside `testWidgets` | Dio schedules fake-clock timers. A zero-duration `tester.pump()` does not fire them; `tester.pump(Duration)` does. |

**Why the earlier claim was wrong.** During D-R2.1, a widget test appeared stuck on file I/O "even between `runAsync` calls". The stall was in fact a Dio request that never left. Its timer was never fired, because the loop pumped only zero-duration frames. With the file work given real time and the fake clock advanced, the same test completed. So the stall was misattributed to file I/O.

**Withdrawal and deletion since D-R2.2.** See [ADR 0007](../adr/0007-withdrawal-coordinator-and-answer-freshness.md). One component owns withdrawal. Deletion is confirmed on disk before it is recorded. A display-only re-grant restores nothing.
