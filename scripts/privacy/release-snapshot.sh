#!/usr/bin/env bash
# Build a release snapshot of a commit and check it before it is shared (Phase E-03).
#
#   scripts/privacy/release-snapshot.sh <commit> <out.tar.gz>
#
# Uses `git archive`, which honours export-ignore in .gitattributes, so the unsanitised R5
# records are left out and only docs/qa-01-r5/evidence/sanitized/ is included. Then it scans the
# snapshot for monetary fields with amounts, dollar figures, personal email addresses and
# credential patterns. Exit 0 only if the snapshot is clean. It never pushes or publishes.
set -uo pipefail
REF="${1:?usage: release-snapshot.sh <commit> <out.tar.gz>}"; OUT="${2:?missing output path}"
git archive --worktree-attributes --format=tar.gz -o "$OUT" "$REF" || exit 2
TMP="$(mktemp -d)"; trap 'rm -rf "$TMP"' EXIT
tar -xzf "$OUT" -C "$TMP"
fail=0
ALLOW="$(dirname "$0")/snapshot-allowlist.txt"
check() { # label, grep -E pattern; reviewed fragments in snapshot-allowlist.txt are not findings
  local hits; hits="$(grep -rInE "$2" "$TMP" 2>/dev/null | grep -v -F -f <(grep -v '^#' "$ALLOW") |
    sed "s|$TMP/||" | grep -v '^scripts/privacy/' | cut -d: -f1 | sort -u | head -5)"
  if [ -n "$hits" ]; then echo "FAIL $1:"; echo "$hits" | sed 's/^/  /'; fail=1; else echo "PASS $1"; fi
}
[ -e "$TMP/docs/qa-01-r5/evidence/e3-records.json" ] && { echo "FAIL unsanitised R5 records included"; fail=1; } \
  || echo "PASS unsanitised R5 records excluded"
[ -e "$TMP/docs/qa-01-r5/evidence/sanitized/e3-records.json" ] && echo "PASS sanitised R5 records included" \
  || { echo "FAIL sanitised R5 records missing"; fail=1; }
check "monetary fields with amounts" '"(cost_usd|reserved_usd|charged_usd|usd)": ?"?0*[1-9]|"(cost_usd|reserved_usd|charged_usd|usd)": ?"?0\.[0-9]*[1-9]'
check "dollar figures" '\$ ?[0-9]+\.[0-9]{2}'
check "personal email addresses" '[A-Za-z0-9._%+-]+@(gmail|yahoo|outlook|hotmail)\.com'
check "credentials" 'sk-(proj-)?[A-Za-z0-9_-]{20,}|AIza[0-9A-Za-z_-]{35}|BEGIN [A-Z ]*PRIVATE KEY'
echo "snapshot: $OUT ($(du -h "$OUT" | cut -f1)), sha256 $(shasum -a 256 "$OUT" | cut -d' ' -f1)"
exit $fail
