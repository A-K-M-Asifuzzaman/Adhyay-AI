#!/usr/bin/env bash
# Build, sign and verify the academic-demo APK with the team key (after
# create-academic-signing-key.sh). The password is read from the macOS Keychain into this
# build's environment only; Gradle daemons are stopped afterwards.
#
#   scripts/release/build-academic-demo.sh [output-dir]
#
# Targets the instructor demo by default (API 8016, Auth Emulator 9199, project
# demo-adhyay-instructor); override with ADHYAY_APK_API_PORT, ADHYAY_APK_AUTH_PORT,
# ADHYAY_APK_AUTH_PROJECT for another disposable stack. ADHYAY_APK_TURN_TIMEOUT sets how long the
# app waits for an AI Teacher turn (seconds; default 25; 40 for a server budget of 30).
set -euo pipefail
REPO="$(cd "$(dirname "$0")/../.." && pwd)"
OUT="${1:-$(dirname "$REPO")/Adhyay-AI-Final-Delivery/apk}"
SERVICE="${ADHYAY_SIGNING_KEYCHAIN_SERVICE:-adhyay-academic-signing}"
API_PORT="${ADHYAY_APK_API_PORT:-8016}" AUTH_PORT="${ADHYAY_APK_AUTH_PORT:-9199}"
PROJECT="${ADHYAY_APK_AUTH_PROJECT:-demo-adhyay-instructor}"
TURN_TIMEOUT="${ADHYAY_APK_TURN_TIMEOUT:-25}"
[ -f "$REPO/apps/mobile/android/key.properties" ] || { echo "No key.properties: run create-academic-signing-key.sh first."; exit 2; }
ADHYAY_SIGNING_PASSWORD="$(security find-generic-password -s "$SERVICE" -a "$USER" -w 2>/dev/null)" ||
  { echo "The Keychain item '$SERVICE' was not found or not readable."; exit 2; }
export ADHYAY_SIGNING_PASSWORD
cleanup() { unset ADHYAY_SIGNING_PASSWORD; (cd "$REPO/apps/mobile/android" && ./gradlew --stop >/dev/null 2>&1 || true); }
trap cleanup EXIT
cd "$REPO/apps/mobile"
VERSION="$(sed -n 's/^version: *\([0-9.]*\)+\{0,1\}\([0-9]*\).*/\1-\2/p' pubspec.yaml)"
flutter build apk --release \
  --dart-define=ADHYAY_BUILD=academic-demo \
  --dart-define=ADHYAY_DATA_SOURCE=api \
  --dart-define=ADHYAY_API_BASE_URL="http://127.0.0.1:$API_PORT" \
  --dart-define=ADHYAY_AUTH_EMULATOR="127.0.0.1:$AUTH_PORT" \
  --dart-define=ADHYAY_FIREBASE_PROJECT_ID="$PROJECT" \
  --dart-define=ADHYAY_EDITION_ID=demo-original-2026 \
  --dart-define=ADHYAY_TURN_TIMEOUT_SECONDS="$TURN_TIMEOUT" >/dev/null
unset ADHYAY_SIGNING_PASSWORD
mkdir -p "$OUT"
NAME="adhyay-v${VERSION}-academic-demo-api${API_PORT}-signed.apk"
cp build/app/outputs/flutter-apk/app-release.apk "$OUT/$NAME"
(cd "$OUT" && shasum -a 256 "$NAME" > "$NAME.sha256")
"$REPO/scripts/release/verify-apk.sh" "$OUT/$NAME" academic-demo
echo "APK: $OUT/$NAME"
cat "$OUT/$NAME.sha256"
