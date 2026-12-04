#!/usr/bin/env bash
# Verify an Adhyay APK before sharing it (Phase E-03): which build it is, its network policy,
# its signer, its checksum, and that it carries no API key. Read-only.
#
#   scripts/release/verify-apk.sh <app.apk> [academic-demo|production]
set -uo pipefail
APK="${1:?usage: verify-apk.sh <app.apk> [academic-demo|production]}"
WANT="${2:-}"
SDK="${ANDROID_HOME:-${ANDROID_SDK_ROOT:-$(sed -n 's/^sdk.dir=//p' "$(dirname "$0")/../../apps/mobile/android/local.properties" 2>/dev/null)}}"
BT="$(ls -d "$SDK"/build-tools/* 2>/dev/null | sort -V | tail -1)"
[ -x "$BT/aapt2" ] || { echo "Android build-tools not found (set ANDROID_HOME)"; exit 2; }
fail=0
pkg="$("$BT/aapt2" dump badging "$APK" | sed -n "s/^package: name='\([^']*\)'.*versionName='\([^']*\)'.*/\1 \2/p")"
label="$("$BT/aapt2" dump badging "$APK" | sed -n "s/^application-label:'\(.*\)'/\1/p")"
res="$("$BT/aapt2" dump xmltree --file AndroidManifest.xml "$APK" | sed -n 's/.*networkSecurityConfig.*=@\(0x[0-9a-f]*\).*/\1/p')"
policy="$("$BT/aapt2" dump resources "$APK" | grep "resource $res " | awk '{print $3}')"
signer="$("$BT/apksigner" verify --print-certs "$APK" 2>/dev/null | sed -n 's/^Signer #1 certificate DN: //p')"
echo "package/version : $pkg"
echo "label           : $label"
echo "network policy  : $policy"
echo "signer          : ${signer:-NOT VERIFIED}"
echo "sha256          : $(shasum -a 256 "$APK" | cut -d' ' -f1)"
case "$WANT" in
  academic-demo) [[ "$pkg" == bd.adhyay.adhyay.academicdemo* && "$policy" == xml/network_academic_demo ]] || { echo "FAIL: not an academic-demo build"; fail=1; } ;;
  production) [[ "$pkg" == "bd.adhyay.adhyay "* && "$policy" == xml/network_production ]] || { echo "FAIL: not a normal release build"; fail=1; } ;;
esac
[ -n "$signer" ] || { echo "FAIL: signature does not verify"; fail=1; }
[[ "$signer" == *"CN=Android Debug"* ]] && echo "NOTE: debug-signed TEST build; never describe it as team-signed"
if unzip -p "$APK" 'lib/*/libapp.so' 'assets/flutter_assets/kernel_blob.bin' 2>/dev/null | strings |
  grep -qE 'sk-(proj-)?[A-Za-z0-9_-]{20,}|AIza[0-9A-Za-z_-]{35}'; then
  echo "FAIL: an API key string is embedded"; fail=1
else
  echo "secrets         : no API key strings"
fi
exit $fail
