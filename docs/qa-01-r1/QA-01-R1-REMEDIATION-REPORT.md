# QA-01-R1 remediation report

**Verdict: `QA_01_R1_READY_FOR_INDEPENDENT_RECHECK`**

This verdict is not an approval. Every confirmed finding now has a closure class with evidence. The partial closures and the remote-CI block are external requirements that R1 was not permitted to meet. The gaps in native verification are stated below, not hidden.

## Branch and commits

**Branch:** `feature/qa-01-r1-confirmed-remediation`, from audit HEAD `4ee00bf` (`f362a8c` is an ancestor; the difference is documentation only). Nothing was pushed or merged, and no history was rewritten.

| Wave | Commit | Change |
|---|---|---|
| 0 | `6158b79` | Demo service manager with API supervisor (L09) |
| 0 | `a654c7d` | Reliability report, pinned package manifest, rehearsal evidence (L04) |
| 1 | `bcc8451` | certifi 2026.10.23 (H01); fail-closed test databases (L03) |
| 2 | `a77e8f4` | Held-out claim-support set, frozen before any rule was written |
| 2 | `3a1abcc` | Claim validator: reject contradicted and overreaching claims (M02) |
| 3 | `6b5ab3d` | Learning API without demo mode under real identity; unconditional body limit (M01) |
| 4 | `12560d8` | Regression tests for reading place, excerpt limits and request limits (L01, L02, L07) |
| 5 | `303a1ac` | Status bar follows the app theme on screens without an app bar (L08) |
| 6 | `0123453` | pytest 9.0.3 (L06); CI parity (L05) |
| 0 follow-up | `7fbdd6f` | launchd-compatible supervisor and an uninstalled LaunchAgent template |
| docs | (this commit) | Closure matrix, mutation results, final verification, remaining gates, this report |

## Finding closure

The full matrix, with root causes and file lists, is in `FINDING-CLOSURE-MATRIX.md`.

| Finding | Closure |
|---|---|
| H01 certifi untrusted roots | Fixed and verified |
| M01 production capability | Partially remediated: architecturally prepared, operationally blocked |
| M02 RAG evidence integrity | Partially remediated: rule-based, not entailment; generative tutoring stays disabled |
| L01 reading place across accounts | Fixed and verified |
| L02 citation excerpt limit | Fixed and verified |
| L03 test database safety | Fixed and verified |
| L04 demo runs pinned code | Fixed and verified |
| L05 CI parity | Blocked by external requirement (remote run needs a push); local parity verified |
| L06 pytest advisory | Fixed and verified |
| L07 request-limit tests | Fixed and verified |
| L08 native status bar | Fixed and verified on simulator and emulator; physical device pending |
| L09 demo launcher recovery | Fixed and verified (launcher recovery); automatic recovery from a mass kill needs the LaunchAgent (owner approval) |
| I01 / I05 | Deferred with justification |
| I02 / I03 / I04 | Fixed |
| H1 | Not reproducible in this phase |
| H2 | Blocked by external requirement |
| H4 | Not reproducible on iOS; Android inconclusive |

## Results

| Measure | Before (QA-01) | After (R1) |
|---|---|---|
| Backend tests | 615 passed | 671 passed, 0 skipped, none removed |
| Flutter tests | 669 passed, 4 skipped | 674 passed, 4 skipped, none removed |
| Goldens | 189 | 189 |
| Live Flutter tests (disposable) | not run | 4/4; the unmarked-database control was refused before any statement |
| Original mutants killed | 35/39 | 39/39 |
| New guard mutants | — | 9/10 killed, 1 equivalent (N07) |
| Held-out contradicted claims accepted | 20/27 | 0/27 |
| Held-out insufficient claims accepted | 5/9 | 0/9 |
| Held-out supported claims accepted | 12/13 | 11/13 |
| OSV advisories (168 locked packages) | certifi and pytest affected | 0 |
| Production `/v1` learning operations | 1 (`listGrades`) | 21 plus PDF, under `learning_routes` and Firebase identity; tutor disabled |

**Report index:**
- `FINAL-REGRESSION-VERIFICATION.md`, `MUTATION-TEST-RESULTS.md`;
- `RAG-EVIDENCE-INTEGRITY-REPORT.md`, `RAG-ADVERSARIAL-EVALUATION.md`;
- `PRODUCTION-CAPABILITY-MATRIX.md`, `DATABASE-TEST-SAFETY.md`, `DEPENDENCY-SECURITY-REMEDIATION.md`;
- `NATIVE-STATUS-BAR-VERIFICATION.md`, `DEMO-OPERATIONAL-RELIABILITY.md`.

## Demo recovery and the instructor session

- **Rehearsal:** 21/21 checks across 12 scenarios, run twice on a disposable stack. The launchd mode was verified on the same stack.
- **Mass kill at about 22:55.** Killed:
  - the instructor API and supervisor;
  - the rehearsal stack;
  - both Android emulators.

  The cause is undetermined; swap was close to full. The Auth Emulators survived.
- **Recovery:** `START_ADHYAY_DEMO.command` reused the surviving emulator, with accounts intact, and started a new API and supervisor from the pinned runtime.
- **At the close of R1:**
  - API on 8016 is ready; Auth Emulator on 9199; iOS simulator booted.
  - No Android emulator is running.
  - The pinned demo runtime was not updated to R1 code.
- **Owner actions:** start an Android emulator and install the pinned APK; optionally approve the LaunchAgent. Steps are in `DEMO-OPERATIONAL-RELIABILITY.md`.

## Database safety

- Destructive fixtures require an explicit URL, a test-pattern name outside a deny-list, a local host and an ownership marker. An empty database is claimed; one with data and no marker is refused.
- The live Flutter tests use the same rules.
- The instructor database was never a test target.

## Production architecture status

- The API can serve production learning under Firebase identity with rights default-deny, and the request-size limit applies everywhere.
- The tutor is off without an approved provider.
- No Firebase project, deployment, grant or provider was created.

## Verification gaps (not hidden)

- **iOS authenticated journey:** stopped at the "From 2 pages of the book" expectation. The f362a8c baseline API gives the identical answer on the same database, so this is not a regression of R1. The assertion was not weakened.
- **Android full journey:** not rerun after the 22:55 mass kill, because of memory pressure.
- **Remote CI:** never ran (no push).
- **Physical devices:** none used.

## Restrictions honoured

- No paid calls; no NCTB processing, activation or permission change.
- No production Firebase; no deployment, push, merge, visibility change or history rewrite.
- No OS service installed. No unrelated process stopped.
- The instructor demo was never stopped to test recovery. Its only recovery was the restore after the external mass kill, through its own launcher.

## Worktree at the end

- R1 worktree clean after the documentation commit; local notes files are untracked and excluded.
- Mutation worktree removed.
- Rehearsal and live stacks stopped; the isolated iPhone 17 simulator shut down; the disposable AVD deleted.
- The disposable databases (`adhyay_qa01r1_*`) are kept for the recheck.
