#!/usr/bin/env bash
# Create the team's academic-demo upload key. RUN IT YOURSELF in an interactive Terminal:
#
#   scripts/release/create-academic-signing-key.sh
#
# - Asks for the certificate name and a password at hidden prompts; nothing is echoed or logged.
# - Keystore: ~/Library/Application Support/Adhyay/signing/adhyay-academic-upload.p12 (PKCS12,
#   RSA 4096, folder 700, file 600), outside the repository.
# - Password: stored in your login Keychain (service adhyay-academic-signing), passed to `security`
#   through standard input, never as a command argument; readable by /usr/bin/security only.
# - apps/mobile/android/key.properties (git-ignored) gets the keystore path and alias only.
# - Refuses to overwrite an existing keystore, Keychain item or key.properties.
# Back up the keystore and the password separately (for example, an encrypted USB drive and a
# password manager). Losing either means this app can never be updated with the same identity.
set -euo pipefail
DIR="${ADHYAY_SIGNING_DIR:-$HOME/Library/Application Support/Adhyay/signing}"
STORE="$DIR/adhyay-academic-upload.p12"
ALIAS=adhyay-academic
SERVICE="${ADHYAY_SIGNING_KEYCHAIN_SERVICE:-adhyay-academic-signing}"
REPO="$(cd "$(dirname "$0")/../.." && pwd)"
PROPS="${ADHYAY_SIGNING_PROPS:-$REPO/apps/mobile/android/key.properties}"
KEYTOOL="$(command -v keytool || true)"; [ -n "$KEYTOOL" ] || { echo "keytool not found (install a JDK)"; exit 2; }

[ -t 0 ] || [ "${ADHYAY_SIGNING_NONINTERACTIVE_TEST:-}" = 1 ] || { echo "Run this yourself in an interactive Terminal."; exit 2; }
[ ! -e "$STORE" ] || { echo "A keystore already exists at $STORE; nothing was changed."; exit 3; }
[ ! -e "$PROPS" ] || { echo "$PROPS already exists; nothing was changed."; exit 3; }
! security find-generic-password -s "$SERVICE" -a "$USER" >/dev/null 2>&1 ||
  { echo "A Keychain item '$SERVICE' already exists; nothing was changed."; exit 3; }

read -r -p "Certificate holder (for example: Adhyay AI Team): " CN
read -r -p "Organisation (for example: East Delta University): " ORG
read -r -p "Two-letter country code (for example: BD): " CC
[[ -n "$CN" && -n "$ORG" && "$CC" =~ ^[A-Za-z]{2}$ ]] || { echo "Please give all three values."; exit 2; }
[[ "$CN$ORG" != *[,=\\\"]* ]] || { echo "Please avoid commas, equals signs, quotes and backslashes."; exit 2; }
read -r -s -p "New signing password (at least 12 characters): " P1; echo
read -r -s -p "Repeat the password: " P2; echo
[ "$P1" = "$P2" ] || { echo "The passwords differ; nothing was created."; exit 2; }
[ "${#P1}" -ge 12 ] || { echo "At least 12 characters, please; nothing was created."; exit 2; }
unset P2

mkdir -p "$DIR" && chmod 700 "$DIR"
export ADHYAY_SIGNING_PASSWORD="$P1"
"$KEYTOOL" -genkeypair -keystore "$STORE" -storetype PKCS12 -alias "$ALIAS" -keyalg RSA -keysize 4096 \
  -validity 10000 -dname "CN=$CN, O=$ORG, C=$(printf '%s' "$CC" | tr '[:lower:]' '[:upper:]')" \
  -storepass:env ADHYAY_SIGNING_PASSWORD -keypass:env ADHYAY_SIGNING_PASSWORD >/dev/null
chmod 600 "$STORE"
esc="$(printf '%s' "$P1" | sed 's/\\/\\\\/g; s/"/\\"/g')"
printf 'add-generic-password -s "%s" -a "%s" -T /usr/bin/security -w "%s"\n' "$SERVICE" "$USER" "$esc" | security -i >/dev/null
unset P1 esc ADHYAY_SIGNING_PASSWORD
umask 077
cat > "$PROPS" <<PROPS_EOF
# Academic-demo upload key (git-ignored). No password here: it lives in the macOS Keychain
# (service $SERVICE) and scripts/release/build-academic-demo.sh supplies it for each build.
storeFile=$STORE
keyAlias=$ALIAS
PROPS_EOF
echo "Created the keystore, the Keychain item '$SERVICE' and $PROPS."
echo "Next: scripts/release/build-academic-demo.sh"
