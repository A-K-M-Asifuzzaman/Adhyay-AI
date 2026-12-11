# Instructor demo

> **Current state (release candidate 3, 4 Dec 2026).** The package is at `~/Adhyay-AI-Instructor-Demo` on the Mac's internal disk (the copy on the external SSD is kept only for rollback). Its backend runs the RC3 application commit `0772315` (`runtime/`, `source-commit`), extractive-only (`ADHYAY_TUTOR=demo`, hash embedder, no OpenAI key), on API port 8016 and Auth Emulator port 9199, with the database `adhyay_instructor_ui06r3` migrated to `0013`. The record, checks and rollback are in `docs/final-release/RC3-CLOSURE.md` and the package's `RC3-BACKEND-UPGRADE.md`. The paragraph below describes the original UI-07 package.

The permanent local package was at `/Volumes/ssd(mac)2/Adhyay-Workspace/Adhyay-AI-Instructor-Demo`, outside the development checkout. It contained the three executable Finder launchers, app builds for iOS Simulator and the Android emulator, the locked Python runtime, and its own copy of the two verified self-authored PDF blobs. The source was pinned to the R3 demo commit `0af21ce5eb7e30caba31091b7b1da902c093a0ff`. The package uses the same `adhyay_instructor_ui06r3` database and its matched file hashes.

| File | Behavior |
| --- | --- |
| `START_ADHYAY_DEMO.command` | Checks an existing demo session or starts the pinned backend. Keep its window open when it starts the services. |
| `CHECK_ADHYAY_DEMO.command` | Checks the loopback API readiness endpoint and the dedicated Firebase Auth Emulator. |
| `STOP_ADHYAY_DEMO.command` | Stops recorded package-owned services. It leaves an existing instructor session started elsewhere in place. |
| `DEMO-GUIDE.md` | Setup, packaged simulator install commands, and the demo sequence. |

All three launchers were shell-checked and exercised against the existing session. Start checked the endpoints and exited without launching anything. Stop found no package-owned process. A separate rehearsal used the launcher copies with alternate ports and a disposable database. Two starts reached readiness, two owned shutdowns released every rehearsal port, and the restart retained the same source hashes. The original instructor session was left running. The package contains no demo credentials. Use a fresh synthetic learner for a restarted Auth Emulator.

The instructor uses API port 8016 and Auth port 9199. UI-07 journeys use dedicated audit devices and a separate API, Auth Emulator and PostgreSQL socket. Never point a QA run at the instructor ports. [R3 environment and previous authenticated PDF verification](../ui-06-r3/DEVICE-QA-REPORT.md)
