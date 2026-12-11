# Phase UI-07 final QA

**PHASE_UI_07_READY_FOR_INDEPENDENT_QA**

The emulator-based instructor demonstration is ready. The academic submission still requires a team-signed APK, a Figma View link, a finalized course report and verified team contributions and reviews. Public release also requires physical performance profiling, spoken assistive-technology checks and independent security approval.

## Source and scope

The private publish checkout was clean on `feature/ui-06-r3-device-performance` at `0af21ce5eb7e30caba31091b7b1da902c093a0ff`. The R2 baseline `8e6586191f9b76d96caee0f2eee73bbfafc43c7d` and security baseline `1f13365` are ancestors. UI-07 runs on the requested branch `feature/ui-07-final-quality-assurance`. The application changes were committed at `a19bc90f11cc7c0e3cc52c680ffec364c6a78a57`. QA-only screenshot and scroll changes are in `a5c3896dc48febad341a8d4333cc8234772dccfd`.

The instructor iOS and Android instances, API and Firebase Auth Emulator were already running. The permanent demo package was prepared outside the development worktree without taking over those sessions. QA uses a separate Android AVD, iOS Simulator and Unix-socket PostgreSQL cluster, and its own emulator and APIs. Only self-authored demonstration material and synthetic learners were used. [Instructor package](INSTRUCTOR-DEMO-GUIDE.md)

## Confirmed fixes

- The old entry point awaited preferences, Firebase and native storage setup before Flutter could paint. The new startup view shows localized feedback immediately and a recovery message if initialization stays pending. Retry becomes available after a real failure. Hanging attempts own a single initialization sequence. The existing authentication, storage, installation identity and authorization setup remains required before the app is mounted.
- The R2 recording visibly showed the fading submit dialog over a successful result, while the outgoing dialog briefly reported unavailable assessment details. A widget regression reproduced the outgoing overlay. The confirmation now closes immediately. Its existing withdrawal checks, pending state, idempotency and grader are preserved. [R2 recorded evidence](../ui-06-r2/evidence/emulators/practice-ios.mp4)

[Startup view](../../apps/mobile/lib/app/startup.dart) · [Startup regression](../../apps/mobile/test/app/startup_test.dart) · [Practice regression](../../apps/mobile/test/features/aurora_arena_test.dart)

## Automated checks

| Check | Result |
| --- | --- |
| Full Flutter | 669 passed, four default live skips. The 12 new cases cover two startup outcomes and ten viewport/language pairs. |
| Goldens | 189 passed against unchanged tracked golden files. |
| Focused security/design, Practice and standalone | 303, 33 and 13 passed, respectively. |
| Backend | 615 passed, with four warnings. The initial QA process accidentally inherited the Auth Emulator SDK environment. Its expected fail-closed guard rejected mixed configuration. The backend suite was rerun with a fresh test database and independent environment, and passed. |
| Local live checks | Four passed on their own database for withdrawn rights, account isolation, tutor Stop and concurrent verified PDF download. |
| iOS and Android artifacts | Both explicit debug builds passed. The Android build retained the existing Kotlin plugin migration notice. |
| Static checks | Flutter analyzer clean. Dart checked 148 formatted files. Ruff lint and formatting passed. Flutter and backend lock enforcement passed offline. |

[Full Flutter](evidence/full.log) · [Goldens](evidence/golden.log) · [Focused](evidence/focused.log) · [Practice](evidence/practice.log) · [Standalone](evidence/standalone.log) · [Backend](evidence/backend.log) · [Four opt-ins](evidence/live.log) · [iOS build](evidence/ios-build.log) · [Android build](evidence/apk-build.log)

## Test interpretation

The iOS first pass reached the graded result and its screenshot showed the successful visual fix. The journey stopped at the footer tap because its initial programmatic scroll left the target outside hit-testing. The QA mode now scrolls through the result with ordinary gestures and requires the footer to become hit-testable. A further attempt on the reused QA simulator stopped before the sign-in fields appeared. The final run began after resetting only that QA simulator's keychain and rendered the ready sign-in form and tappable result footer. The fixed-order benchmark path does not execute these QA-only steps. [Initial iOS run](evidence/ios.log) · [Reused iOS state](evidence/ios-retry.log) · [Result footer](evidence/screens/ios-result-footer.png)

## Native verification

The iPhone 17 audit simulator on iOS 26.5 and the isolated Android 16 API 36 emulator at 390 × 844 completed authenticated debug runs with exit 0 and zero retained framework exceptions. Each journey exercised catalogue selection, reading, numbered tutor citations and the source PDF, Photo Question entry, assessment review and submission, graded results, Academic Intelligence, appearance, OS background and resume, sign-out, second-account isolation and download. The Android IME reported that the keyboard was shown during tutor input. The follow-up runs used a fresh app process with the dedicated QA API stopped. Both opened the downloaded section and rendered the original PDF, exit 0. The two other Phase B2 cases were deliberately skipped in each offline-only invocation.

[iOS authenticated](evidence/ios-final.log) · [iOS offline](evidence/ios-offline-final.log) · [Android authenticated](evidence/android.log) · [Android offline](evidence/android-offline.log) · [Android keyboard](evidence/android-ime.log)

The Riverpod 3.5.0 lock, fixed-order benchmark fixture and authorization implementations were preserved. UI-07 produced functional simulator evidence and no new performance comparison. Independent security approval and physical-device profile-mode verification remain pending. No branch was rewritten or pushed. Paid API spend and Meshy use were zero.

The QA shutdown stopped its temporary API listeners, emulator and PostgreSQL cluster. The original instructor API and Auth listeners retained their process identities and returned readiness. Both original simulator instances remained booted. The evidence packet retains 33 actual production-route screenshots from the isolated runs.

## Deliverables

- [Application quality matrix and actual screen evidence](APPLICATION-QUALITY-MATRIX.md)
- [Permanent instructor demo and restart scope](INSTRUCTOR-DEMO-GUIDE.md)
- [Academic delivery checklist](ACADEMIC-DELIVERY-CHECKLIST.md)
- [Remaining release gates](REMAINING-RELEASE-GATES.md)
