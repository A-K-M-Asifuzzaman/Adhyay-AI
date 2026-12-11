# Phase D-R2.1 report: corrections

Date: 2026-11-30. These corrections come from the second-pass review of D-R2.1. The [remediation report](PHASE-D-R2-1-REMEDIATION-REPORT.md) is unchanged as a historical record. Each statement below was overstated when it was written; the fix is in Phase D-R2.2 ([closure report](../phase-d-r2-2/PHASE-D-R2-2-SECURITY-CLOSURE-REPORT.md)).

| D-R2.1 statement | What was true | Finding | Fixed in D-R2.2 |
|---|---|---|---|
| "No known path serves restricted cached content after a confirmed online denial" (§20) | In the app's wiring, a 404 or 403 left the downloaded copy on disk, marked deleted. A display-only re-grant then made it readable offline again | F2 | Stage B |
| "Withdrawal removes the records, the downloaded PDF and the rendering PDF" (§6) | Not on the 404 path with the app's wiring | F2 | Stage B |
| "The tombstone is lifted only when … old files are confirmed deleted" (§10) | `deleted` could be set while files remained (F2, F4) | F2, F4 | Stages B, D |
| "The download race is closed" (§1, §11) | A withdrawal during the final permission request could still be followed by publication | F4 | Stage D |
| "With no connection … open content is taken down" (§5) | True for the reader, not for AI Teacher answers | F3 | Stage C |
| "L3 fixed, tested" (§12) | The fix was right, but the test also passed against the original code | F6 | Stage F |
| "L1 fixed" (§12) | Sign-out still swallowed deletion failures, and a missing rights record was trusted | F5 | Stage B |
| Default allowance of "ten answers' worth" described as a conservative default (§9) | An engineering default is not a rights holder's term. Excerpts-only books are no longer served without the holder's stated limits | F1 | Stage A |
| L4 addendum: asynchronous file I/O "never completes … between `runAsync` calls" | It completes with real time; the stall was a Dio timer | F7 | [Addendum correction](PHASE-D-R2-ADDENDUM-L4.md#correction-phase-d-r2-2-2026-11-30) |
