# Demo operational reliability (Wave 0: L09, L04)

## What failed, and what is known about why

| Time (2 Dec 2026) | Event | Evidence |
|---|---|---|
| 12:13 | Instructor API (uv PID 21597 → uvicorn 21601) and Auth Emulator (PID 21482) started by `scripts/demo/start-demo.sh --instructor` **from the development checkout**, inside an agent sandbox session that is still running | `Adhyay-AI-publish/.demo-run/instructor/{api,emulator}.pid`; sandbox processes started about 12:14 |
| after 14:58 | **API gone.** No "Shutting down" line, no error and no traceback in `api.log`. Both the uv wrapper and uvicorn absent. | `api.log` ends with ordinary 200 responses |
| 16:45 | `START_ADHYAY_DEMO.command` refused (instructor emulator ports in use) and started nothing | QA-01 L09 |
| 16:48 | API restored from the pinned runtime, reusing the live emulator | `restore-instructor-api.command` |
| between 16:48 and 17:22 | **Auth Emulator gone.** No shutdown text in `emulator.log`. The old stop script did not run (its PID files are untouched). | `emulator.log` ends with "All emulators ready" |
| 17:31 | Emulator started by the new manager (PID 14205, detached, account export enabled). Pinned API adopted; supervisor started. | `CHECK_ADHYAY_DEMO.command` output |

**Cause: undetermined.** Both processes ended abruptly, at different times, without any graceful-shutdown output. The unified log for both windows has no jetsam or memory-pressure record and no entry naming either PID, and there was no sleep or wake. The patterns fit an uncaught signal such as SIGHUP or SIGKILL, for example cleanup of the session that launched them. That is not proven, so it is not claimed. The QA-01 note "consistent with the owning terminal closing" is withdrawn as a statement of cause.

**Consequence of the emulator loss:** its accounts lived only in memory, so the demo apps' cached sessions now refer to users that no longer exist. Sign out on each device and create a fresh demo learner, as `DEMO-GUIDE.md` instructs. The database (reading history, attempts), PDFs and content are unaffected.

## The fix: `scripts/demo/demo-service.sh`

There is one manager for `start | status | stop`, with the instructor profile via `--instructor`. Overrides via `ADHYAY_DEMO_*` exist only for disposable rehearsal stacks.

| Requirement | Behaviour |
|---|---|
| Recover only what is missing | Each component is checked independently. Healthy ones are reused (PIDs unchanged). |
| Never restart a running emulator | A listener whose command is `firebase emulators:start … --project <expected>`, and whose hub reports the expected auth port, is reused. It is never restarted by `start` or by the supervisor. |
| Accounts survive the emulator's own restarts | A newly started emulator uses `--export-on-exit` (and `--import` when an export exists). Accounts persist across graceful stops; they cannot survive a SIGKILL. |
| Unrelated processes are never stopped | Ownership is a PID record with a matching start time, or, for the API only, a listener whose command, port and working directory prove it is this tree's API. Anything else on an expected port gives exit 4 and is left running. |
| Unexpected API exit | A detached supervisor checks every 5 s. If the API is not listening it recovers at once; if it is listening but unresponsive, after 3 checks. It restarts **only the API**. |
| Terminal independence | All services run under `nohup` with stdin closed. The launchers can be closed. Verified: SIGHUP to the API has no effect. |
| Repeated and concurrent starts | Serialised by a lock directory with the holder's PID; a stale lock is cleared. Concurrent starts both return 0 with nothing duplicated. |
| Partial failures | Readiness waits have deadlines (API 60 s, emulator 90 s). An API start that does not become ready is stopped (only what it started) and reported (exit 6). |
| Storage | An existing database is never re-imported. Missing or altered PDFs stop the start with exit 5 before any service starts. |
| PostgreSQL | Checked, never started or stopped (it is the machine's shared server): exit 3 with the command to run |

**launchd mode (`7fbdd6f`), not installed.** After the recurrence below, the supervisor can run under launchd: `scripts/demo/launchd/com.adhyay.demo-supervisor.plist.template` (KeepAlive, RunAtLoad) runs `demo-service.sh --instructor supervise` with `ADHYAY_DEMO_SUPERVISOR_EXTERNAL=1`, and `start` then leaves supervision to launchd. Installing it creates a persistent OS service, so it needs the owner's approval (see "Owner actions").

## Rehearsal (disposable clone)

`scripts/demo/rehearse-demo-service.sh` runs against its own stack: API 8036, Auth 9219, hub 4431, logging 4531, database `adhyay_qa01r1_demo`, project `demo-adhyay-r1test`. It refuses the instructor's ports and database. Two consecutive full runs passed **21/21**; an earlier run exposed, and drove the fix for, the unbounded readiness wait (below).

| # | Scenario | Checks |
|---|---|---|
| 1 | All stopped → start | Ready; a learner account created |
| 2 | All healthy → start again | Both PIDs unchanged |
| 3 | Two concurrent starts | Both exit 0, nothing duplicated |
| 4 | `kill -9` of the API | Supervisor restores it as a new process. Emulator PID unchanged. Same account signs in (no re-creation). Authenticated request 200. Database row counts and PDF hashes unchanged. |
| 5 | API frozen (SIGSTOP) | Replaced after the unhealthy checks |
| 6 | Emulator up, API down → start | Only the API recovered; emulator PID kept; account valid |
| 7 | Stale or mismatched PID records | Pruned; no wrong process signalled |
| 8 | API port or auth port held by another app | Exit 4, nothing started, the other app left running |
| 9 | Missing PDF | Exit 5 before any service starts |
| 10 | PostgreSQL unreachable | Exit 3 |
| 11 | Stop → start | Accounts exported and re-imported; same account; data unchanged |
| 12 | SIGHUP to the API | API keeps serving |

**Defect found and fixed during rehearsal.** The supervisor's API restart waited on a fixed number of iterations, each of which could block for its 4 s timeout on a hung API. A freeze during that wait blocked the supervisor, and the attempt left a half-started process holding the port. The waits are now wall-clock bounded, and a failed start is cleaned up.

## Deployment to the instructor package

Files only; no running process was signalled.

| Change | Detail |
|---|---|
| `runtime/scripts/demo/demo-service.sh` | Added, from commit `6158b79` |
| START, CHECK and STOP launchers | Now call it. The originals are in `launchers-before-qa01-r1/`. |
| `DEMO-GUIDE.md` | Updated; the original is backed up |
| `PINNED-DEMO-MANIFEST.json` (L04) | Application and backend commit `0af21ce` (runtime: 516 files verified byte-identical); launcher commit; `uv.lock` and `pubspec.lock` SHA-256; build SHA-256 (provenance as reported, not rebuilt); database `adhyay_instructor_ui06r3` at Alembic `0012`; content revisions and PDF SHA-256 prefixes; ports; Auth project; runtime configuration (no paid AI) |

**Runtime state after the deployment and the 17:31 recovery:**
- the API is PID 61387, running from `Instructor-Demo/runtime` and adopted. It was started from a Terminal window at 16:48 without `nohup`; if that window closes, the supervisor restarts the API detached.
- the Auth Emulator is PID 14205, managed and exporting accounts;
- the supervisor is PID 14373.

**L04 status:** the demo now runs the pinned package's code, not the development checkout. Future development on any branch cannot change it.

## Recurrence at about 22:55 (final verification)

| Process | Result |
|---|---|
| Instructor API 61387 and its supervisor 14373 | **Both gone**, with no shutdown output |
| Rehearsal API and its supervisor | Both gone |
| Instructor Android emulator (qemu, AVD `Adhyay_UI06_Audit`) | Gone. Its AVD definition is no longer listed on disk (`direct_shot`, `Medium_Phone`, `Pixel_3a_XL` remain). |
| The R1 disposable Android emulator | Gone |
| Node-based Auth Emulators, including the instructor's 14205 | **Survived**; accounts kept |

Swap was 15.3 of 16 GB in use; no kernel kill record was found. The cause is still undetermined. It is consistent with memory pressure, but that is not proven.

**What this shows.** A supervisor started from a shell dies with everything else, so in-process supervision alone cannot recover this event. It covers single API crashes (rehearsal scenarios 4 and 5) but not a mass kill.

**Recovery.** `START_ADHYAY_DEMO.command` at about 22:56:
- it reused the surviving emulator (14205, accounts intact) and started a new API (17238) and supervisor (17270) from the pinned runtime;
- `/ready` reported the database ok and migrations current.

**launchd mode verified on the rehearsal stack (23:03).** The shell supervisor was removed, the supervisor ran with `ADHYAY_DEMO_SUPERVISOR_EXTERNAL=1`, and the API was killed with SIGKILL. The supervisor started a new API (20430 → 28648), which became ready. KeepAlive itself was not exercised because nothing was installed.

## Owner actions

1. **Android device for the demo.** Start any installed emulator (for example `Pixel_3a_XL`), then run the four `adb` commands in `DEMO-GUIDE.md` (reverse 8016 and 9199, install `builds/Adhyay-demo-debug.apk`, start). Sign in with a fresh demo learner.
2. **Optional, needs approval: the LaunchAgent.** The pinned runtime still has the pre-launchd `demo-service.sh`. It does not know `ADHYAY_DEMO_SUPERVISOR_EXTERNAL` and would exit every few seconds under launchd. Steps, in order:
   1. replace the file atomically (`cp` to a temporary name inside `runtime/scripts/demo/`, then `mv` over it), so the running supervisor, which bash reads from the old file, is not disturbed;
   2. fill in `RUNTIME` in the template and save it as `~/Library/LaunchAgents/com.adhyay.demo-supervisor.plist`;
   3. stop the shell supervisor (`kill` the PID in `runtime/.demo-run/instructor/supervisor.pid`) and run `launchctl bootstrap gui/$(id -u) <plist>`.

   Remove with `launchctl bootout gui/$(id -u)/com.adhyay.demo-supervisor`.
3. **Memory.** Close unused simulators and emulators before the session. Swap was close to full during the second outage (swap was not recorded during the first).
