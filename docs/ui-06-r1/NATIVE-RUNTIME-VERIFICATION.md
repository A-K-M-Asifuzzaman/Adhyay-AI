# Authenticated native runtime verification

## Devices and fixtures

The iOS subject was the disposable iPhone 17 simulator using iOS 26.5 and Xcode 26.5. The Android subject is the isolated API 36 Google APIs arm64 AVD at 390 × 844 logical pixels, with SwiftShader. Auth comes from the loopback Firebase emulator. The app makes authenticated requests to loopback FastAPI backed by a socket-only PostgreSQL instance. The demo tutor, demo retrieval and hash embedding stand-ins use the self-authored fixture. Each run begins with a new synthetic learner and resets only audit-owned application state.

## Journey and pass condition

The harness visits sign-in, Home, catalogue picker and subject commit, Learn, chapter and paper controls, Tutor and its numbered evidence, Practice question navigation, review, server-graded result and Academic Intelligence. It then opens the verified native PDF, zooms, pans and returns to the same Reader section. In the R1 lifecycle variants it awaits a genuine OS paused event, foregrounds the app, waits for the Reader to be usable and requires the privacy cover to have cleared. The app then signs out, creates a second learner, repeats catalogue selection and checks the previous turn and assessment history stay absent.

The host moves the iPhone simulator to Settings and back with `simctl launch`. On Android it uses Home and starts the same activity with `adb`. The test records the paused event from Flutter's platform lifecycle. A result requires every checkpoint and zero framework errors. The harness retains any framework exceptions reported during a stage and fails after recording the associated stage.

[Native harness](../../apps/mobile/integration_test/aurora_motion_journey_test.dart) · [Exact UI-06 baseline stack](evidence/ui06-original-native.log)

## First R1 observation

The first iOS run with the Riverpod lock update reached all stages, including background/resume and new-account isolation, and exited 0 with zero framework errors. This was recorded before the Practice rebuild-scope change, so the final-source repetitions have their own entries and are used to judge the submitted app. [First R1 iPhone result](evidence/r1-1.json)

The first final-source iPhone repetition passed through both learners, recording zero framework errors. The five-second native clip shows the audit simulator leaving Settings and returning to Adhyay. It starts after the timed windows and does not include the whole Reader interaction. [Final-source iPhone result](evidence/r1-2.json) · [Native lifecycle clip](evidence/motion/ios-settings-to-app.mp4)

The first Android run showed the real IME over the tutor composer, with the OS reporting `mInputShown=true`. Android reported Launcher as the foreground activity after Home. The Flutter lifecycle log then recorded the actual pause and the test advanced past foregrounding and Reader restoration. The immediate resume screenshot was black and was excluded from visual proof. [Android keyboard](evidence/android/teacher-keyboard.png) · [App in the background](evidence/android/background.png) · [Native PDF at 150%](evidence/android/pdf-zoom.png) · [Server-graded result](evidence/android/practice-result.png)

Both final-source Android repetitions completed the entire authenticated journey, including a real OS pause/resume and the second learner's empty progress report. They exited 0 with zero framework errors. The first repetition included screenshot capture. The second used the same app and checkpoints with screenshot capture disabled. The Android numbers are kept separate from matched iOS timings. [Run 1](evidence/android-1.json) · [Run 2](evidence/android-2.json) · [Native IME observation](evidence/android-ime.log)

The second final-source iPhone repetition passed with zero framework errors as well. Across the final source that is two complete iPhone and two complete Android passes. A separate Riverpod-only iPhone pass preceded these. The exact old catalogue failure remains visible in the reproduced UI-06 and UI-05 runs. [Second final-source iPhone result](evidence/r1-3.json)
