# Security regression

The UI still renders the existing server-filtered payload and its issued citations. Backend ownership checks, per-answer and aggregate excerpt limits, exact revision pinning, authorization deadlines and the root lifecycle privacy cover remain in the existing architecture.

| Condition | Evidence |
| --- | --- |
| Stop, duplicate submission and recovery | The UI test checks one attempt across repeated send taps, removal of its unchecked draft on Stop and reuse of the same attempt on Retry. The local F04 opt-in checks the persistence boundary before dispatch and after acceptance. |
| Stream refusal or overlapping refresh | Refusal of the running revision cancels its attempt. If the catalogue epoch changes during a stream, a terminal protected answer replays before it appears. Controlled widget tests verify both states. |
| Replay pending, narrowed, expired, unreachable or denied | An open excerpt, its exact credit and the claims come off-screen at the beginning of a protected recheck. Successful replay returns the permitted answer and current credit. Deadline and fail-closed checks cover 403, 404, timeout, and network loss. |
| Stale completion and account change | The existing attempt/owner guards and replay identity checks prevent a late completion from replacing a newer answer. API-mode Flutter and local F01 cover owner isolation. The Photo view also drops unsaved capture state on an owner change. |
| Citation lineage | Widget journeys compare the canonical citation and page, preserve the answer when returning from an authorized page, and show unavailability on denial. Earlier-source identity survives a class change only while independently authorized. |
| Background and resume | Tests exercise the existing root privacy cover above sources and display surfaces, including semantics exclusion. On resume, refresh dismisses the cover within the existing deadline and any outstanding protected answer stays hidden. |

The final focused suite passed 235 checks. Controlled-clock tests observed removal at 120 seconds in the worst-case periodic-refresh setup, including a hanging external replay. The hanging resume cover cleared at 10 seconds. These measurements describe the periodic checking cadence and deadline. There is no immediate push notification of rights changes between checks.

Four additional opt-ins passed with Firebase Auth Emulator, socket-only PostgreSQL and a demo FastAPI instance. The suites use self-authored or synthetic records. No real external rights holder, paid generation service or production identity was exercised.
