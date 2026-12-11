# Android screenshots from the signed academic-demo release artefact (Phase E-03)

Captured on 4 Dec 2026 from `adhyay-academic-demo-rehearsal-TEST-debug-signed.apk`:

- **Device:** Android 16 emulator (the disposable audit AVD).
- **Build:** a release-mode build, but signed with the **debug key**, so it is a TEST build and not the team-signed APK.
- **Backend:** the disposable rehearsal stack (API 8036, Auth Emulator 9219) through `adb reverse`.
- **Identity:** a synthetic account, `e03.reviewer@example.test`.
- **Content:** self-authored demonstration books only.

Notes for readers:

- **AI Teacher answers are the extractive demo teacher's**, labelled "Prepared demonstration answer, not generated live". No live AI generation was used.
- **Screen 22** is the normal release build with the same settings: it refuses the test sign-in. This is the isolation check.
- **Frame.** A thin coloured outline at the screen edge on some captures comes from the emulator's accessibility service; it is not part of the app.
- **iOS.** iOS screens were not recaptured in this phase.
