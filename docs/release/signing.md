# Signing and verifying the release APK (owner procedure)

**Status: AWAITING USER ACTION.** No production signing key exists, and none has been generated yet. The only APKs built so far are **debug-signed TEST/DEMO builds** (`CN=Android Debug`) and must not be submitted as the signed release.

## 1. Create the upload key (once, on your own machine)

```sh
mkdir -p ~/keys && chmod 700 ~/keys
keytool -genkeypair -v -keystore ~/keys/adhyay-upload.jks -alias adhyay \
  -keyalg RSA -keysize 4096 -validity 10000 -storetype JKS
chmod 600 ~/keys/adhyay-upload.jks
```

- Use a long, unique password and store it in a password manager.
- `keytool` asks for a name and organisation: use the project or team name, not a student's private details.

**Backup:**

- Keep two copies: the password manager (as an attachment) and an offline encrypted USB drive.
- **Losing the key means the app can never be updated under the same identity.** Leaking it lets anyone impersonate the app.
- Never email the key, put it in cloud chat, or commit it.

## 2. Local configuration (never committed)

Create `apps/mobile/android/key.properties`. It is git-ignored, as are `*.jks` and `*.keystore`:

```properties
storePassword=<from your password manager>
keyPassword=<from your password manager>
keyAlias=adhyay
storeFile=/Users/<you>/keys/adhyay-upload.jks
```

```sh
chmod 600 apps/mobile/android/key.properties
git check-ignore -v apps/mobile/android/key.properties   # must print the ignore rule
git status --short                                       # key.properties must NOT appear
```

The signing configuration is already in `apps/mobile/android/app/build.gradle.kts`:

- release builds use `key.properties` when it exists;
- without it they **fail**, unless `-PadhyayTestSigning=true` asks for a debug-signed TEST build.

## 3. Build

Standalone demonstration APK, using the bundled self-authored book (no server and no sign-in, because release builds ignore the Auth Emulator):

```sh
cd apps/mobile
flutter clean && flutter pub get
flutter build apk --release
```

A full API-connected release needs a production Firebase project and an HTTPS API first (Phase C; see `ANDROID-RELEASE.md`).

## 4. Verify the signature and record the checksum

```sh
SDK=$HOME/Library/Android/sdk          # or your Android SDK path
APK=build/app/outputs/flutter-apk/app-release.apk
$SDK/build-tools/36.0.0/apksigner verify --verbose --print-certs "$APK"
#  must say "Verified using v2 scheme … true" and show YOUR certificate DN,
#  NOT "CN=Android Debug, O=Android, C=US"
keytool -printcert -jarfile "$APK" | grep -E "Owner|SHA256"
shasum -a 256 "$APK"
```

## 5. File naming

| Kind | Name |
|---|---|
| Signed release | `adhyay-v<versionName>-<versionCode>-release-signed.apk` (for example `adhyay-v1.0.0-2-release-signed.apk`) |
| Test builds | `…-release-TEST-debug-signed.apk` or `…-profile-DEMO-local-backend-debug-signed.apk`. Never rename a test build to "signed" |

Put `<name>.sha256` (the `shasum` output) next to the APK and in the GitHub Release notes.

## 6. Install and smoke-test

```sh
adb install -r adhyay-v1.0.0-2-release-signed.apk
adb shell am start -n bd.adhyay.adhyay/.MainActivity
```

Check:

- Home says the books are self-authored demonstrations;
- Learn opens the demonstration book;
- the AI Teacher shows the "prepared answers, not live AI" notice;
- the app survives airplane mode.

**If a debug or test build is already installed:** Android refuses an update signed with a different key. Uninstall first with `adb uninstall bd.adhyay.adhyay`.

## 7. After signing

1. Upload to the GitHub Release (`TEAM-WORKFLOW.md` §5) or to Google Drive, shared as "anyone with the link can view".
2. Put the link in the README and the report.
3. Tick the APK rows in `RELEASE-CHECKLIST.md`.
