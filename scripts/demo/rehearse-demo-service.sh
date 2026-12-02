#!/usr/bin/env bash
# Rehearses demo-service.sh against a DISPOSABLE stack (API 8036, Auth 9219, hub 4431,
# logging 4531, database adhyay_qa01r1_demo, project demo-adhyay-r1test). Refuses to run
# against the instructor ports or database. Each scenario prints PASS or FAIL.
set -uo pipefail
export PATH="/opt/homebrew/bin:/usr/local/bin:$PATH" UV_OFFLINE=1
REPO="$(cd "$(dirname "$0")/../.." && pwd)"
SVC="$REPO/scripts/demo/demo-service.sh"
export ADHYAY_DEMO_RUN="$REPO/.demo-run/rehearsal" ADHYAY_DEMO_DB=adhyay_qa01r1_demo
export ADHYAY_DEMO_PORT=8036 ADHYAY_DEMO_AUTH_PORT=9219 ADHYAY_DEMO_AUTH_PROJECT=demo-adhyay-r1test
export ADHYAY_DEMO_AUTH_CONFIG="$ADHYAY_DEMO_RUN/firebase.json"
case " 8016 9199 4411 4511 " in *" $ADHYAY_DEMO_PORT "*|*" $ADHYAY_DEMO_AUTH_PORT "*) echo "refusing instructor ports"; exit 2;; esac
[ "$ADHYAY_DEMO_DB" != adhyay_instructor_ui06r3 ] || { echo "refusing instructor database"; exit 2; }
mkdir -p "$ADHYAY_DEMO_RUN"
cat > "$ADHYAY_DEMO_AUTH_CONFIG" <<'JSON'
{"emulators": {"auth": {"host": "127.0.0.1", "port": 9219}, "hub": {"host": "127.0.0.1", "port": 4431},
 "logging": {"host": "127.0.0.1", "port": 4531}, "ui": {"enabled": false}, "singleProjectMode": true}}
JSON
API="http://127.0.0.1:8036" AUTH="http://127.0.0.1:9219/identitytoolkit.googleapis.com/v1"
pass=0 fail=0
ok() { echo "PASS $*"; pass=$((pass + 1)); }
bad() { echo "FAIL $*"; fail=$((fail + 1)); }
lpid() { lsof -nP -tiTCP:"$1" -sTCP:LISTEN 2>/dev/null | head -1; }
ready() { curl --noproxy '*' -fs --max-time 3 "$API/ready" | grep -q '"status":"ready"'; }
wait_ready() { for _ in $(seq 1 "${1:-60}"); do ready && return 0; sleep 1; done; return 1; }
sign_in() { # email -> localId:idToken
  curl --noproxy '*' -fs "$AUTH/accounts:signInWithPassword?key=emulator-only" -H 'Content-Type: application/json' \
    -d "{\"email\":\"$1\",\"password\":\"rehearsal-only\",\"returnSecureToken\":true}" |
    python3 -c 'import json,sys; d=json.load(sys.stdin); print(d["localId"]+":"+d["idToken"])'
}
authed() { curl --noproxy '*' -fs -o /dev/null -w '%{http_code}' -H "Authorization: Bearer $1" "$API/v1/catalog/grades"; }
fingerprint() { # database rows and PDF hashes that must never change across recovery
  psql -X -d "$ADHYAY_DEMO_DB" -Atc "select (select count(*) from source_revisions)||'/'||(select count(*) from source_pages)||'/'||(select count(*) from practice_attempts)"
  find "$ADHYAY_DEMO_RUN/blobs" -name '*.pdf' -exec shasum -a 256 {} + | sort | shasum -a 256 | cut -c1-16
}

echo "== 1. all services stopped -> start"
"$SVC" stop >/dev/null 2>&1
"$SVC" start > "$ADHYAY_DEMO_RUN/s1.log" 2>&1 && wait_ready && ok "cold start reaches ready" || { bad "cold start"; cat "$ADHYAY_DEMO_RUN/s1.log"; exit 1; }
EMAIL="rehearsal-$(date +%s)@example.test"
curl --noproxy '*' -fs "$AUTH/accounts:signUp?key=emulator-only" -H 'Content-Type: application/json' \
  -d "{\"email\":\"$EMAIL\",\"password\":\"rehearsal-only\",\"returnSecureToken\":true}" >/dev/null
UID0="$(sign_in "$EMAIL" | cut -d: -f1)"; [ -n "$UID0" ] && ok "learner account created ($UID0)" || bad "account"
FP0="$(fingerprint)"; EMU0="$(lpid 9219)"; API0="$(lpid 8036)"

echo "== 2. all running and healthy -> start again (repeated request)"
"$SVC" start >/dev/null 2>&1
[ "$(lpid 9219)" = "$EMU0" ] && [ "$(lpid 8036)" = "$API0" ] && ok "repeated start reuses both PIDs" || bad "repeated start restarted something"

echo "== 3. concurrent start attempts"
"$SVC" start >/dev/null 2>&1 & a=$!; "$SVC" start >/dev/null 2>&1 & b=$!
wait $a; ra=$?; wait $b; rb=$?
[ "$ra" = 0 ] && [ "$rb" = 0 ] && [ "$(lpid 8036)" = "$API0" ] && [ "$(lpid 9219)" = "$EMU0" ] && ok "two concurrent starts: both 0, nothing duplicated" || bad "concurrent ($ra/$rb)"

echo "== 4. unexpected API termination (kill -9) -> supervisor recovers the API only"
kill -9 "$API0" 2>/dev/null; pkill -9 -f "uvicorn services.api.app:create_app.*--port 8036" 2>/dev/null
for _ in $(seq 1 60); do n="$(lpid 8036)"; [ -n "$n" ] && [ "$n" != "$API0" ] && ready && break; sleep 1; done
n="$(lpid 8036)"; [ -n "$n" ] && [ "$n" != "$API0" ] && ready && ok "supervisor restored the API as a new process ($API0 -> $n)" || bad "API not restored"
[ "$(lpid 9219)" = "$EMU0" ] && ok "emulator untouched (PID $EMU0)" || bad "emulator restarted"
TOK="$(sign_in "$EMAIL")"; [ "${TOK%%:*}" = "$UID0" ] && ok "same account signs in (no re-creation)" || bad "account lost"
[ "$(authed "${TOK#*:}")" = 200 ] && ok "authenticated request succeeds after recovery" || bad "authenticated request"
[ "$(fingerprint)" = "$FP0" ] && ok "database rows and PDF hashes unchanged" || bad "data changed"

echo "== 5. API running but unhealthy (SIGSTOP) -> restarted after 3 failed checks"
API1="$(lpid 8036)"; kill -STOP "$API1"
for _ in $(seq 1 150); do [ "$(lpid 8036)" != "$API1" ] && ready && break; sleep 1; done
ready && [ "$(lpid 8036)" != "$API1" ] && ok "hung API replaced" || bad "hung API not replaced"
kill -CONT "$API1" 2>/dev/null; kill -9 "$API1" 2>/dev/null || true

echo "== 6. emulator running, API stopped -> start recovers the API only"
"$SVC" stop >/dev/null 2>&1   # stops supervisor + API; emulator is owned here, so restart it after
"$SVC" start >/dev/null 2>&1; wait_ready; EMU1="$(lpid 9219)"
SUP="$(cut -d'|' -f1 "$ADHYAY_DEMO_RUN/supervisor.pid" | head -1)"; kill "$SUP"; sleep 1
for p in $(lpid 8036); do kill "$p"; done; pkill -f "uv run uvicorn services.api.app:create_app.*--port 8036"; sleep 3
ready && bad "API still up" || true
"$SVC" start > "$ADHYAY_DEMO_RUN/s6.log" 2>&1
wait_ready && [ "$(lpid 9219)" = "$EMU1" ] && ok "API recovered, emulator kept (PID $EMU1)" || { bad "partial recovery"; tail -5 "$ADHYAY_DEMO_RUN/s6.log"; }
TOK="$(sign_in "$EMAIL")"; [ "${TOK%%:*}" = "$UID0" ] && ok "account still valid" || bad "account after partial recovery"

echo "== 7. stale PID records"
printf '99999|Mon Jan  1 00:00:00 2001\n%s|Mon Jan  1 00:00:00 2001\n' "$$" >> "$ADHYAY_DEMO_RUN/api.pid"
"$SVC" status >/dev/null 2>&1; alive_self=$(kill -0 $$ 2>/dev/null && echo yes)
! grep -q '^99999|' "$ADHYAY_DEMO_RUN/api.pid" && ! grep -q "^$$|" "$ADHYAY_DEMO_RUN/api.pid" && [ "$alive_self" = yes ] && ok "stale and mismatched records pruned, no wrong PID signalled" || bad "stale records"

echo "== 8. ports held by unrelated applications"
"$SVC" stop >/dev/null 2>&1; sleep 2
python3 -m http.server 8036 --bind 127.0.0.1 >/dev/null 2>&1 & H=$!; sleep 1
"$SVC" start > "$ADHYAY_DEMO_RUN/s8.log" 2>&1; rc=$?
[ "$rc" = 4 ] && kill -0 "$H" 2>/dev/null && ok "API port held by another app: exit 4, other app left running" || { bad "unrelated API port (rc $rc)"; tail -3 "$ADHYAY_DEMO_RUN/s8.log"; }
kill "$H"; wait "$H" 2>/dev/null
"$SVC" stop >/dev/null 2>&1; sleep 3
python3 -m http.server 9219 --bind 127.0.0.1 >/dev/null 2>&1 & H=$!; sleep 1
"$SVC" start >/dev/null 2>&1; rc=$?
[ "$rc" = 4 ] && kill -0 "$H" 2>/dev/null && [ -z "$(lpid 8036)" ] && ok "Auth port held by another app: exit 4, nothing started, other app left running" || bad "unrelated auth port (rc $rc)"
kill "$H"; wait "$H" 2>/dev/null

echo "== 9. missing or altered demo PDF"
one="$(find "$ADHYAY_DEMO_RUN/blobs" -name '*.pdf' | head -1)"; mv "$one" "$one.moved"
"$SVC" start >/dev/null 2>&1; rc=$?
[ "$rc" = 5 ] && [ -z "$(lpid 8036)" ] && ok "missing PDF: exit 5 before any service starts" || bad "missing PDF (rc $rc)"
mv "$one.moved" "$one"

echo "== 10. PostgreSQL unavailable (unreachable socket; the shared server is never stopped)"
PGHOST="$ADHYAY_DEMO_RUN/no-such-socket" "$SVC" start >/dev/null 2>&1; rc=$?
[ "$rc" = 3 ] && ok "PostgreSQL unavailable: exit 3, nothing started" || bad "postgres check (rc $rc)"

echo "== 11. stop then start: accounts survive an emulator restart (export/import)"
"$SVC" start >/dev/null 2>&1 && wait_ready
"$SVC" stop >/dev/null 2>&1; sleep 3
[ -f "$ADHYAY_DEMO_RUN/auth-data/firebase-export-metadata.json" ] && ok "accounts exported on graceful stop" || bad "no export"
"$SVC" start >/dev/null 2>&1 && wait_ready
TOK="$(sign_in "$EMAIL")"; [ "${TOK%%:*}" = "$UID0" ] && ok "same account after emulator restart" || bad "account lost across restart"
[ "$(fingerprint)" = "$FP0" ] && ok "data unchanged after full restart" || bad "data changed"

echo "== 12. closing the launching terminal (SIGHUP to the starter's session)"
API2="$(lpid 8036)"
( "$SVC" start >/dev/null 2>&1 ) # services were started by earlier calls via nohup
kill -HUP "$API2" 2>/dev/null; sleep 3
[ "$(lpid 8036)" = "$API2" ] && ready && ok "API ignores SIGHUP (nohup)" || bad "API died on SIGHUP"

"$SVC" stop >/dev/null 2>&1
echo "RESULT pass=$pass fail=$fail"
[ "$fail" = 0 ]
