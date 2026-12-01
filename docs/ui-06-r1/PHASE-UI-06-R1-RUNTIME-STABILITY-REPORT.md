# Adhyay AI UI-06-R1 runtime stability report

**PHASE_UI_06_R1_CHANGES_REQUIRED**

The catalogue assertion is fixed. Both final-source iOS repetitions and both final-source Android repetitions completed the authenticated journey with zero framework errors. Practice still misses the 60 Hz UI p95 target on both final iPhone runs, at 21.28 and 17.83 ms versus 11.50 and 11.12 ms on exact UI-05. The route rebuild correction is independently verified, but the full Practice timing target remains open.

## Repository and source

| Item | Verified value |
| --- | --- |
| Repository | `/Volumes/ssd(mac)2/Adhyay-Workspace/Adhyay-AI-publish` |
| Remediation branch | `feature/ui-06-r1-runtime-stability` |
| Parent branch | `feature/ui-06-aurora-motion-engine` |
| Required base | `c7b4caa9e3fd4557da1331ad84795a5c58304d54` |
| Final app and regression source | `1b0f2c58990919de077b4bd308c38dd5a11d5ab3` |
| Comparison baseline | `0cb0cad0cd23d1e01ec0d06446fcf48da0d76bc6` |
| Security baseline | `1f13365`, still an ancestor |

The publish checkout started clean. Private visibility and the repo-local GitHub no-reply configuration were verified. Baselines were exported into temporary source archives and no other checkout was used.

| Local source commit | Change |
| --- | --- |
| `7b3690d` | Riverpod 3.5.0 structural correction and production catalogue reproduction |
| `e5e6fe6` | Authenticated lifecycle and Practice timing harness, plus a photo test waiting for the published saved row |
| `22f2026` | Restrict Practice attempt data updates to its content consumer while keeping the route shell stable |
| `1b0f2c5` | Verify PDF translation during pan and focus the native composer before a keyboard capture |

## Runtime diagnosis and correction

On exact UI-06, committing the subject in the foreground picker exposes a Riverpod 3.4.3 bug while Learn's paused subscriptions resume during an overlay build. The direct and indirect dependencies on `activeBookProvider` notify `currentOutlineProvider` and `bookOutlineProvider`. An inline refresh tries to dirty the ancestor `UncontrolledProviderScope` from the overlay's build. The staged widget test and exact native reproduction both failed with `setState() or markNeedsBuild() called during build`. The upstream 3.5.0 fix schedules the resume's refresh outside that synchronous transaction. Only Riverpod's two locked package entries change. Adhyay's catalogue authorization, provider reads, picker commit and route timing retain their existing boundaries. [Full stack and provider edges](RIVERPOD-ASSERTION-ROOT-CAUSE.md)

## Verification inventory

| Check | Result | Exit |
| --- | --- | ---: |
| Full Flutter suite at exact final source | 657 passed, four opt-in live cases skipped in this suite | 0 |
| Golden comparisons | 189 passed with the original references | 0 |
| Focused security, motion, catalogue, PDF, Practice and accessibility | 280 passed | 0 |
| Isolated local opt-in live checks | Four passed for rights, account isolation, Tutor Stop and concurrent PDF download | 0 |
| Full backend | 615 passed, four warnings, fresh socket-only PostgreSQL | 0 |
| Flutter analysis and Dart formatting | No analyzer findings, 146 files formatted | 0 |
| Ruff and lockfile checks | Pinned Ruff check and formatting, Flutter offline enforced lock, and uv offline lock check passed | 0 |
| Catalogue regression, old → fixed | Original assertion with 3.4.3, one test passed with 3.5.0 | 1 → 0 |
| Practice scope regression, old → fixed | Route-shell identity assertion failed on exact UI-06, 33 Practice and golden checks passed on the subject | 1 → 0 |
| PDF gesture suite | Ten passed, including observed translation at 150%, close, exact page return and withdrawal coverage in the broader focused suite | 0 |
| Offline mutation check, old → fixed | Both real temp-file renames failed on exact UI-05 and passed on the subject | 1 → 0 |
| Final-source iPhone authenticated journeys | Two complete, including PDF return, OS lifecycle and second learner | 0 each |
| Final-source Android authenticated journeys | Two complete, including PDF return, OS lifecycle and second learner. Native keyboard verified on the first. | 0 each |
| Standalone iOS simulator and Android debug builds | Both succeeded. Android retains the inherited Firebase/Kotlin migration warning. | 0 each |
| Android TalkBack smoke | Native service and touch exploration enabled. Home and Library focus visually confirmed. | 0 |

The initial full Flutter run hit one photo fixture failure. It waited for the save acknowledgment, which can precede the asynchronous saved-row refresh. The test now waits for its actual saved note in the list and still requires the acknowledgment and cleanup. The focused photo and offline group subsequently passed 69 tests, and the full suite passed. The first Practice regression draft tapped outside the viewport. The corrected test scrolls the control into view and fails on UI-06 for the intended identity assertion.

The first Android queue expired while waiting for the iOS comparison series. The restarted queue completed both runs. The first TalkBack smoke stopped at the optional system notification prompt. The isolated retry reached the app and verified native focus. [Exact build and test output](evidence/final-validation.log)

## Evidence

- [Riverpod assertion, stack and reproducibility](RIVERPOD-ASSERTION-ROOT-CAUSE.md)
- [Practice and cross-version benchmarks](PRACTICE-PERFORMANCE-RECOVERY.md)
- [Authenticated native runs and controls](NATIVE-RUNTIME-VERIFICATION.md)
- [Authorization, motion and offline evidence](SECURITY-REGRESSION-EVIDENCE.md)
- [Remaining physical-device and accessibility QA](REMAINING-DEVICE-QA.md)
- [Verification evidence and measured traces](evidence/)

The work uses demonstration content and isolated local fixtures. Paid API usage was $0. There was no Git push, merge, deployment, history rewrite or visibility change.

## Remaining acceptance work

Profile Practice attempt entry, edit and review on an authorized mobile device and verify the stage against its refresh budget over repeated runs. The debug trace shows build/layout peaks remain after the route-shell fix. The whole PDF stage was level with the exact UI-06 comparator by average run-level UI p95, and the native gesture and authorization regressions passed. Its historical simulator figure was not reproduced. No authorized physical device was available. [Performance analysis](PRACTICE-PERFORMANCE-RECOVERY.md)
