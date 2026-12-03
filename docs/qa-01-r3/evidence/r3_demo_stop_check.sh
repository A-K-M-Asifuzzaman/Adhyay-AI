#!/usr/bin/env bash
# QA-01-R3 re-run of the QA-01-R2 recovery checks (plus C) on the DISPOSABLE rehearsal stack (API 8036, Auth 9219,
# database adhyay_qa01r1_demo), run after scripts/demo/rehearse-demo-service.sh:
#   A. learner progress written through the API survives an API kill and supervisor recovery;
#   B. launchd mode (commit 7fbdd6f): does STOP stay stopped while an external supervisor
#      (ADHYAY_DEMO_SUPERVISOR_EXTERNAL=1, as launchd would run it) is alive?
# Nothing here touches the instructor ports, database, or launchd itself.
set -uo pipefail
export PATH="/opt/homebrew/bin:/usr/local/bin:$PATH" UV_OFFLINE=1
REPO="$(cd "$(dirname "$0")/../../.." && pwd)"
SVC="$REPO/scripts/demo/demo-service.sh"
export ADHYAY_DEMO_RUN="$REPO/.demo-run/rehearsal" ADHYAY_DEMO_DB=adhyay_qa01r1_demo
export ADHYAY_DEMO_PORT=8036 ADHYAY_DEMO_AUTH_PORT=9219 ADHYAY_DEMO_AUTH_PROJECT=demo-adhyay-r1test
export ADHYAY_DEMO_AUTH_CONFIG="$ADHYAY_DEMO_RUN/firebase.json"
API="http://127.0.0.1:8036" AUTH="http://127.0.0.1:9219/identitytoolkit.googleapis.com/v1"
lpid() { lsof -nP -tiTCP:"$1" -sTCP:LISTEN 2>/dev/null | head -1; }
ready() { curl --noproxy '*' -fs --max-time 3 "$API/ready" | grep -q '"status":"ready"'; }
c() { curl --noproxy '*' -fs "$@"; }

echo "== A. progress written through the API survives API loss"
"$SVC" start >/dev/null 2>&1; ready || { echo "FAIL stack not ready"; exit 1; }
STAMP=$(date +%s); EMAIL="r2-progress-$STAMP@example.test"
TOKEN=$(c "$AUTH/accounts:signUp?key=emulator-only" -H 'Content-Type: application/json' \
  -d "{\"email\":\"$EMAIL\",\"password\":\"rehearsal-only\",\"returnSecureToken\":true}" | python3 -c 'import json,sys;print(json.load(sys.stdin)["idToken"])')
H=(-H "Authorization: Bearer $TOKEN" -H 'Content-Type: application/json')
for kind in chapter_opened chapter_completed; do
  code=$(curl --noproxy '*' -s -o /dev/null -w '%{http_code}' "${H[@]}" -H "Idempotency-Key: r2-ev-$kind-$(date +%s)" \
    "$API/v1/learning/events" -d "{\"id\":\"r2-ev-$kind-$STAMP\",\"kind\":\"$kind\",\"book_id\":\"demo-water\",\"revision_id\":\"demo-water-r1\",\"chapter_id\":\"demo-r1-changes\"}")
  echo "  recordLearningEvent $kind -> $code"
done
BEFORE=$(c "${H[@]}" "$API/v1/learning/progress" | python3 -c 'import json,sys;d=json.load(sys.stdin)["data"];print(json.dumps(d,sort_keys=True))')
echo "  progress before: ${BEFORE:0:160}"
OLD=$(lpid 8036); kill -9 "$OLD"; pkill -9 -f "uvicorn services.api.app:create_app.*--port 8036" 2>/dev/null
for _ in $(seq 1 60); do n=$(lpid 8036); [ -n "$n" ] && [ "$n" != "$OLD" ] && ready && break; sleep 1; done
echo "  API $OLD -> $(lpid 8036)"
AFTER=$(c "${H[@]}" "$API/v1/learning/progress" | python3 -c 'import json,sys;d=json.load(sys.stdin)["data"];print(json.dumps(d,sort_keys=True))')
[ -n "$BEFORE" ] && [ "$BEFORE" = "$AFTER" ] && echo "$BEFORE" | grep -q demo-r1-changes && echo "PASS progress identical after recovery (same account, same token)" || echo "FAIL progress changed: $AFTER"

echo "== B. launchd mode: STOP while an external supervisor is alive"
for p in $(cut -d'|' -f1 "$ADHYAY_DEMO_RUN/supervisor.pid" 2>/dev/null); do kill "$p" 2>/dev/null; done
rm -f "$ADHYAY_DEMO_RUN/supervisor.pid"
ADHYAY_DEMO_SUPERVISOR_EXTERNAL=1 nohup "$SVC" supervise >> "$ADHYAY_DEMO_RUN/supervisor-r2-external.log" 2>&1 < /dev/null &
EXT=$!; sleep 2
echo "  external supervisor PID $EXT; API $(lpid 8036)"
"$SVC" stop 2>&1 | sed 's/^/  stop: /'
echo "  immediately after stop: API listener '$(lpid 8036)'"
sleep 25
AGAIN=$(lpid 8036)
if [ -n "$AGAIN" ]; then echo "FAIL API is running again 25 s after STOP (PID $AGAIN): the external supervisor restarted it"
else echo "PASS API stayed stopped"; fi
echo "  external supervisor alive: $(kill -0 $EXT 2>/dev/null && echo yes || echo no)"
tail -4 "$ADHYAY_DEMO_RUN/supervisor-r2-external.log" | sed 's/^/  log: /'
echo "== C. START after STOP clears it; the still-running external supervisor recovers a killed API"
"$SVC" start 2>&1 | grep -E "API:|Supervisor" | sed 's/^/  start: /'
ready && echo "PASS START after STOP brings the stack back" || echo "FAIL START after STOP"
OLD=$(lpid 8036); kill -9 "$OLD"; pkill -9 -f "uvicorn services.api.app:create_app.*--port 8036" 2>/dev/null
for _ in $(seq 1 40); do n=$(lpid 8036); [ -n "$n" ] && [ "$n" != "$OLD" ] && ready && break; sleep 1; done
n=$(lpid 8036); [ -n "$n" ] && [ "$n" != "$OLD" ] && ready && echo "PASS API recovered after START ($OLD -> $n)" || echo "FAIL API not recovered after START"
kill "$EXT" 2>/dev/null; sleep 1
"$SVC" stop >/dev/null 2>&1
echo "  cleanup: API '$(lpid 8036)' emulator '$(lpid 9219)'"
