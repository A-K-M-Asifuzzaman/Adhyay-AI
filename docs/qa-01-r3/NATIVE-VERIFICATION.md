# Native verification (QA-01-R3)

**Code:** `e2f381e`.

**Backend:** the disposable rehearsal stack, running R3 code:
- API on 8036, Auth Emulator on 9219, project `demo-adhyay-r1test`;
- configured as the instructor runtime is: `ADHYAY_RETRIEVAL=hybrid`, `ADHYAY_EMBEDDER=hash`, `ADHYAY_RETRIEVAL_K=2`, `ADHYAY_TUTOR=demo`.

**Driver:** `evidence/run_native_journey.sh`. It runs `integration_test/aurora_motion_journey_test.dart` with `ADHYAY_UI06_NATIVE_LIFECYCLE=true`. When the test prints `ADHYAY_UI06_REQUEST_BACKGROUND`, it sends the app to the background for about 3 s and brings it back:
- **iOS:** Settings, then relaunch;
- **Android:** the HOME key, then `am start`.

UI-07 used an equivalent host script that is not in the repository. R1's runs had no driver, which is why its journey could never have passed the background phase.

**Assertions:** unchanged. "From 2 pages of the book" is still required, and is now met because the retriever finds both pages (`ece37e1`).

## Results

| Platform | Device | Result | Phases passed |
|---|---|---|---|
| iOS 26.5 | Isolated iPhone 17 Simulator (`198AB959…`); keychain reset as in UI-07 and R1. Not the instructor's "Adhyay UI-06 Audit Phone". | **All tests passed, exit 0** (3 min 11 s). The app logged `paused`, then resumed. | 15/15 (below) |
| Android 16 (API 36) | `Adhyay_Audit_Android`: an APFS clone of the instructor's AVD, for audit use only; emulator-5590, headless | **All tests passed, exit 0** (3 min 18 s). The host backgrounded and resumed it at 20:20:01; the app logged `paused`. | 15/15 |

**Phases (both platforms):**
1. launch and authentication;
2. dashboard;
3. catalogue (Class 6 → English → Water Changes);
4. primary navigation;
5. reader open and scroll;
6. chapter and Warm paper;
7. AI Teacher submit and stream ("From 2 pages of the book");
8. AI Teacher evidence;
9. practice navigation;
10. submission, server-graded result and analytics;
11. appearance;
12. native PDF;
13. PDF return;
14. background and resume (privacy cover cleared);
15. sign-out and second-account isolation (no prior turns, no progress).

**Android first attempt:** it failed at launch. A system dialog on the freshly booted emulator ("Allow Android Accessibility Suite to send you notifications?") covered the app: `evidence/android-attempt1-system-dialog.png`, `journey-android-attempt1-system-dialog.log`. The rerun, with the dialog gone, passed; the app was unchanged. An attempted `pm clear` of the app on the audit device reported "Failed" and changed nothing.

**Resources:**
- iOS and Android ran one after the other; the iOS simulator was shut down before Android started.
- Gradle's heap was capped for this run only (`GRADLE_OPTS=-Dorg.gradle.jvmargs=-Xmx3g`; the project allows 8 GB). A watchdog was ready to stop the run if free swap fell below 400 MB; it never triggered.
- The emulator, the Gradle daemon started for the run and the rehearsal stack were stopped afterwards.
- The instructor API stayed ready throughout.

## Not covered by these journeys

| Item | Status |
|---|---|
| English **and** Bangla PDF in one run | This journey opens the English demo book's PDF. The Bangla book's PDF was not opened natively in R3. |
| Offline reopening | `download-for-offline-run` runs only in visual-QA mode (not enabled). The UI-07 offline runs remain the native evidence. |
| Native PDF pinch-zoom | The PDF opened and returned natively; zoom gestures were not exercised |
| Status bar (L08) native re-capture | Not repeated in R3; the R1 captures stand. The L08 widget tests pass in the full suite. |
| Physical devices, TalkBack, VoiceOver, Android 12 and older snapshots, profile-mode performance | Not performed (no device) |
| Live Flutter tests (disposable stack, `adhyay_qa01r1_live`, marked) | **4/4 passed** at `e2f381e` |

## Android device for the instructor

**Stable copy:** the instructor's AVD (`Adhyay_UI06_Audit`, in the temporary AVD home `/private/tmp/adhyay-ui06.gf7Pz1oL/android-avd`) was cloned non-destructively to `~/.android/avd/Adhyay_Demo_Android`.
- Both locations are on the internal disk; the clone uses APFS copy-on-write.
- Stale locks were removed from the copy only. The original is untouched.
- It now appears in `emulator -list-avds`.

**To present on it**, start `Adhyay_Demo_Android`, then follow `DEMO-GUIDE.md`'s four `adb` commands:
- `reverse tcp:8016 tcp:8016` and `reverse tcp:9199 tcp:9199`;
- `install -r builds/Adhyay-demo-debug.apk`;
- `am start -n bd.adhyay.adhyay/.MainActivity`.

Dismiss any first-boot system dialog first.
