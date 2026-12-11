# Which Android build to use, and how each reaches its data (Phase E-02)

There are two Android builds. They are signed differently and talk to different things. Never present one as the other.

| | Team-signed release APK | Instructor demo APK |
|---|---|---|
| Purpose | The submission artefact (§2.8): signed with the team's own key | The live classroom demo against the local backend |
| Build | `flutter build apk --release` | `flutter build apk --debug` with the defines below |
| Signed with | The team's upload key (`android/key.properties`, git-ignored) | The debug key: it is **not** the signed release |
| Content | The bundled self-authored demonstration book; no server, no sign-in | The local demo API (port 8016) and the Firebase Auth Emulator (port 9199) |
| Network | HTTPS only; release builds refuse a plain-HTTP API and ignore the Auth Emulator by design | Plain HTTP to loopback only, through `adb reverse` |
| Procedure | `signing.md` §1–7 | This page, §2 |

A release APK **cannot** reach the local demo backend. That is deliberate: release builds accept only an HTTPS API and never use an emulator identity. Connecting a release build to a server needs a production Firebase project and an HTTPS deployment. Neither exists, and both are owner decisions.

## 1. Team-signed release APK

Follow `signing.md`:

1. Create the upload key (keep it out of Git).
2. Write `android/key.properties`.
3. `flutter build apk --release`.
4. Verify the signature and record the checksum:
   - `apksigner verify --print-certs` must show **your** certificate, not `CN=Android Debug`;
   - record `shasum -a 256`.
5. Name and install it (`signing.md` §5–6).

The build guard refuses a release build without `key.properties`, so an unsigned or debug-signed file cannot be produced by accident. **Do not generate or overwrite a signing key on someone else's behalf.** The key holder creates it and keeps a backup; losing it means the app can never be updated.

## 2. Instructor demo APK (local backend)

```sh
cd apps/mobile
flutter build apk --debug \
  --dart-define=ADHYAY_DATA_SOURCE=api \
  --dart-define=ADHYAY_API_BASE_URL=http://127.0.0.1:8016 \
  --dart-define=ADHYAY_AUTH_EMULATOR=127.0.0.1:9199 \
  --dart-define=ADHYAY_FIREBASE_PROJECT_ID=demo-adhyay-instructor \
  --dart-define=ADHYAY_EDITION_ID=demo-original-2026   # the self-authored books' edition

ADB=$HOME/Library/Android/sdk/platform-tools/adb
$ADB -s <emulator-or-phone> reverse tcp:8016 tcp:8016   # API
$ADB -s <emulator-or-phone> reverse tcp:9199 tcp:9199   # Auth Emulator
$ADB -s <emulator-or-phone> install -r build/app/outputs/flutter-apk/app-debug.apk
```

The permanent instructor demo already has a pinned build of this kind:

- `Adhyay-AI-Instructor-Demo/builds/Adhyay-demo-debug.apk` (SHA-256 recorded in `PINNED-DEMO-MANIFEST.json`);
- its guide is `DEMO-GUIDE.md`.

**Do not replace the pinned build during development.** A new build goes to a disposable emulator first.

A physical phone works the same way over USB with `adb reverse`. **This has not been tested on a physical phone** (see `docs/demo/physical-device-checklist.md`).

## 3. No secrets in any APK

- The OpenAI key lives only in the backend's environment. The app never calls OpenAI and has no setting for it.
- The only key-shaped constant in the app is the Auth Emulator placeholder `emulatorApiKey` (`lib/core/auth/auth.dart`). It is not a real key, and the emulator ignores it.
- Check every APK before sharing it. This covers release builds (`libapp.so`) and debug builds (`kernel_blob.bin`); on 4 Dec 2026 it found no API keys in the pinned instructor APK.

  ```sh
  unzip -p app.apk 'lib/*/libapp.so' 'assets/flutter_assets/kernel_blob.bin' 2>/dev/null | strings | grep -E 'sk-(proj-)?[A-Za-z0-9_-]{20,}|AIza[0-9A-Za-z_-]{35}' \
    && echo "SECRET FOUND: do not share" || echo "no API keys found"
  ```

## 4. Release checksum and installation record

For the signed APK, publish next to the file:

- the `<name>.sha256` line;
- the signer certificate's SHA-256 (from `keytool -printcert -jarfile`);
- the version name and code.

Record the device model, Android version and the smoke-test result in `docs/demo/physical-device-checklist.md`, and only for devices actually used.
