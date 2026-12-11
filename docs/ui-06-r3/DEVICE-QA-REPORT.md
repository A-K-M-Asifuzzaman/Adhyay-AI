# Device QA and instructor demo

## Demo session

The iOS 26.5 iPhone audit simulator and Android 16 API 36 arm64 audit emulator built and launched the debug app with the instructor API and Firebase Auth configuration. iOS reached the signed-in dashboard with an emulator-only learner. Android's Adhyay activity was foregrounded and its dashboard was visible. A fresh Android app sign-in was not independently verified. The local API separately accepted fresh emulator credentials and served both authenticated catalogue and original PDF requests.

| Check | Result |
| --- | --- |
| Isolated PostgreSQL database | `adhyay_instructor_ui06r3` on the local Unix socket, migrated to the expected head. |
| Matched blob directory | `.demo-run/instructor/blobs`. The startup check validates SHA-256 against the demo catalogue for each blob PDF. |
| Content | Separate self-authored English and Bangla books with 29 pages each, plus the two-page Water Changes practice fixture. |
| Loopback readiness | `http://127.0.0.1:8016/ready` reported ready, database OK, migrations current. |
| Authenticated smoke | English PDF 2,893,956 bytes, Bangla PDF 2,613,258 bytes. Both matched the checksum prefix in their exact revision IDs. |
| Startup persistence | Restart reused the dedicated database and blobs after the first transient host process ended. Local Firebase account state is per emulator process. |
| Physical journey and accessibility | Authentication through sign-out, native keyboard, screenshots, recording, and spoken TalkBack all remain pending on the authorized handset. |

## Reusable startup

From the repository root, with local PostgreSQL 16, Firebase CLI and the existing locked Python and Flutter environments available:

```sh
scripts/demo/start-demo.sh --instructor
curl -fsS http://127.0.0.1:8016/ready
```

For the Android emulator, first point both guest loopback ports at the host. Confirm the device ID with `adb devices -l` when choosing a different emulator.

```sh
adb -s emulator-5580 reverse tcp:8016 tcp:8016
adb -s emulator-5580 reverse tcp:9199 tcp:9199
```

From `apps/mobile`, run the same debug launch for each simulator, using its ID from `flutter devices`:

```sh
flutter run -d DEVICE_ID \
  --dart-define=ADHYAY_DATA_SOURCE=api \
  --dart-define=ADHYAY_API_BASE_URL=http://127.0.0.1:8016 \
  --dart-define=ADHYAY_AUTH_EMULATOR=127.0.0.1:9199 \
  --dart-define=ADHYAY_FIREBASE_PROJECT_ID=demo-adhyay-instructor \
  --dart-define=ADHYAY_EDITION_ID=demo-original-2026
```

Create a synthetic learner at Sign in. If the app retained a previous demo session, sign out before using the isolated profile. For Practice, select Class 6, English, and the Water Changes demonstration book. Both simulator apps and the instructor services were left open for this session. When finished, `scripts/demo/stop-demo.sh --instructor` targets the recorded instructor processes while retaining the database and blobs.
