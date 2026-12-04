#!/usr/bin/env bash
# Idempotent manager for the local Adhyay demo stack: PostgreSQL (checked, never started),
# Firebase Auth Emulator and API, plus a detached supervisor that restarts only the API.
#
#   demo-service.sh [--instructor] start|status|stop
#
# Principles (QA-01-R1, findings L04/L09):
# - Recover only what is missing. A healthy component is reused, never restarted.
# - Never stop a process this stack did not start: ownership is a PID record whose start
#   time still matches, or (for the API only) a listener whose command line and working
#   directory prove it is this package's API on this port.
# - Never restart a running Auth Emulator: its accounts live in memory, and a restart would
#   sign every demo device out. A stopped emulator is started with --import/--export-on-exit
#   so accounts survive the next graceful stop.
# - Services run detached (nohup, stdin closed): closing a Terminal window does not stop them.
# - One start at a time (lock directory with holder PID; stale locks are cleared).
# - Never re-import content into an existing database; a missing or altered PDF is reported.
#
# Phase E-03 (opt-in, nothing persistent is installed):
# - ADHYAY_DEMO_VENV=<dir on the internal disk>: the Python environment lives there instead of
#   in the repository (`uv` UV_PROJECT_ENVIRONMENT). Native libraries are memory-mapped from
#   it; the API crashed twice with SIGBUS on a file-backed code page while the repository's
#   environment was on an external USB disk (docs/phase-e-03/DEMO-STABILITY-REPORT.md).
# - ADHYAY_DEMO_LIVE_ENV=<private file, mode 600, outside the repository>: a controlled LIVE stack.
#   The file sets the live configuration (ADHYAY_TUTOR=openai, activation, review reference and
#   every spending limit); the key comes from the launching shell's ADHYAY_OPENAI_API_KEY.
#   The offline preflight must pass before every API start; never with --instructor. Rollback:
#   stop, then start again without ADHYAY_DEMO_LIVE_ENV (extractive-only, the default).
# - ADHYAY_DEMO_KEEP_AWAKE=1: `caffeinate -i -w <supervisor>` prevents idle sleep only while
#   the supervisor runs; it ends with the supervisor (STOP).
#
# Exit codes: 0 ok, 2 usage, 3 PostgreSQL unavailable, 4 port held by an unrelated process,
# 5 demo PDF storage missing or inconsistent, 6 component failed to become healthy,
# 7 another start is still running, 8 API port served by a different source tree,
# 9 live preflight failed (API not started).
set -uo pipefail
export PATH="/opt/homebrew/bin:/usr/local/bin:$PATH" UV_OFFLINE=1
REPO="$(cd "$(dirname "$0")/../.." && pwd)"
SELF="$REPO/scripts/demo/demo-service.sh"
cd "$REPO" || exit 2
PROFILE_ARGS=()
if [ "${1:-}" = --instructor ]; then PROFILE_ARGS=(--instructor); shift; fi
CMD="${1:-status}"
if [ -n "${ADHYAY_DEMO_VENV:-}" ]; then
  export UV_PROJECT_ENVIRONMENT="$ADHYAY_DEMO_VENV"
  if [ ! -x "$ADHYAY_DEMO_VENV/bin/python" ] && [ "$CMD" = start ]; then
    mkdir -p "$(dirname "$ADHYAY_DEMO_VENV")"
    out="$(uv sync --frozen 2>&1)" ||
      { echo "Could not create the Python environment at $ADHYAY_DEMO_VENV: $(printf '%s' "$out" | tail -2)"; exit 6; }
  fi
fi

LIVE_ENV="${ADHYAY_DEMO_LIVE_ENV:-}"
# The key never reaches migrations, seeding or any other command: only the live API process
# gets it back (live_env). Without a live configuration it is dropped altogether.
if [ -n "$LIVE_ENV" ] && [ -n "${ADHYAY_OPENAI_API_KEY:-}" ]; then
  export DEMO_LIVE_OPENAI_KEY="$ADHYAY_OPENAI_API_KEY"
fi
unset ADHYAY_OPENAI_API_KEY OPENAI_API_KEY
if [ -n "$LIVE_ENV" ]; then
  [ "${#PROFILE_ARGS[@]}" -eq 0 ] || { echo "Live mode is never used on the instructor demo."; exit 2; }
  case "$(cd "$(dirname "$LIVE_ENV")" 2>/dev/null && pwd)/" in "$REPO"/*) echo "The live configuration must live outside the repository."; exit 2;; esac
  [ -f "$LIVE_ENV" ] && [ "$(stat -f %Lp "$LIVE_ENV")" = 600 ] && [ -O "$LIVE_ENV" ] ||
    { echo "The live configuration must be a file you own with mode 600: $LIVE_ENV"; exit 2; }
fi

RUN="$REPO/.demo-run"
DB=adhyay_demo PORT=8000 AUTH_PORT=9099 AUTH_PROJECT=demo-adhyay-local
AUTH_CONFIG="$REPO/firebase.json"
if [ "${#PROFILE_ARGS[@]}" -gt 0 ]; then
  source "$REPO/scripts/demo/instructor.sh"
  unset PGHOSTADDR
  export PGHOST=/tmp
fi
# Overrides for disposable rehearsal stacks (never needed for the instructor profile).
RUN="${ADHYAY_DEMO_RUN:-$RUN}"
DB="${ADHYAY_DEMO_DB:-$DB}"
PORT="${ADHYAY_DEMO_PORT:-$PORT}"
AUTH_PORT="${ADHYAY_DEMO_AUTH_PORT:-$AUTH_PORT}"
AUTH_PROJECT="${ADHYAY_DEMO_AUTH_PROJECT:-$AUTH_PROJECT}"
AUTH_CONFIG="${ADHYAY_DEMO_AUTH_CONFIG:-$AUTH_CONFIG}"
BLOBS="${ADHYAY_DEMO_BLOBS:-${BLOBS:-$RUN/blobs}}"
URL="postgresql+psycopg:///$DB"
mkdir -p "$RUN"
read -r HUB_PORT LOG_PORT < <(python3 -c '
import json, sys
e = json.load(open(sys.argv[1]))["emulators"]
print(e.get("hub", {}).get("port", 4400), e.get("logging", {}).get("port", 4500))' "$AUTH_CONFIG")

say() { printf '%s %s\n' "$(date '+%H:%M:%S')" "$*"; }
listener() { lsof -nP -tiTCP:"$1" -sTCP:LISTEN 2>/dev/null | head -1; }
started_at() { ps -p "$1" -o lstart= 2>/dev/null; }
cmdline() { ps -p "$1" -o command= 2>/dev/null; }
cwd_of() { lsof -a -p "$1" -d cwd -Fn 2>/dev/null | sed -n 's/^n//p'; }
alive() { [ -n "$1" ] && kill -0 "$1" 2>/dev/null; }

remember() { # name pid
  local s; s="$(started_at "$2")"
  [ -n "$s" ] && printf '%s|%s\n' "$2" "$s" >> "$RUN/$1.pid"
}
owned_pids() { # name -> live PIDs whose recorded start time still matches
  local f="$RUN/$1.pid" pid s
  [ -f "$f" ] || return 0
  while IFS='|' read -r pid s; do
    [[ "$pid" =~ ^[0-9]+$ ]] || continue
    [ -n "$s" ] && [ "$(started_at "$pid")" = "$s" ] && echo "$pid"
  done < "$f"
}
prune() { # drop stale records (dead PIDs or reused PIDs)
  local f="$RUN/$1.pid" keep
  [ -f "$f" ] || return 0
  keep="$(for p in $(owned_pids "$1"); do grep "^$p|" "$f"; done)"
  if [ -n "$keep" ]; then printf '%s\n' "$keep" > "$f"; else rm -f "$f"; fi
}
is_owned() { owned_pids "$1" | grep -qx "$2"; }

api_ready() { curl --noproxy '*' -fs --max-time 4 "http://127.0.0.1:$PORT/ready" 2>/dev/null | grep -q '"status":"ready"'; }
api_is_ours() { # pid: this package's uvicorn on this port, started from this tree
  local c; c="$(cmdline "$1")"
  [[ "$c" == *"uvicorn services.api.app:create_app"* && "$c" == *"--port $PORT"* ]] && [ "$(cwd_of "$1")" = "$REPO" ]
}
emulator_is_ours() { # pid: a Firebase Auth Emulator for this project on this port
  local c; c="$(cmdline "$1")"
  [[ "$c" == *"firebase emulators:start"* && "$c" == *"--project $AUTH_PROJECT"* ]] || return 1
  curl --noproxy '*' -fs --max-time 4 "http://127.0.0.1:$HUB_PORT/emulators" 2>/dev/null |
    python3 -c 'import json,sys; a=json.load(sys.stdin)["auth"]; sys.exit(0 if a["port"]==int(sys.argv[1]) else 1)' "$AUTH_PORT"
}

stop_pid() { # pid: TERM, then KILL after 10 s
  kill "$1" 2>/dev/null || return 0
  for _ in $(seq 1 20); do alive "$1" || return 0; sleep 0.5; done
  kill -9 "$1" 2>/dev/null || true
}

LOCK="$RUN/.start.lock"
take_lock() {
  local holder
  for _ in $(seq 1 120); do
    if mkdir "$LOCK" 2>/dev/null; then echo $$ > "$LOCK/pid"; trap 'rm -rf "$LOCK"' EXIT; return 0; fi
    holder="$(cat "$LOCK/pid" 2>/dev/null)"
    if [ -n "$holder" ] && ! alive "$holder"; then rm -rf "$LOCK"; continue; fi
    sleep 0.5
  done
  say "Another start (PID ${holder:-?}) is still running; try again shortly."; exit 7
}

check_postgres() {
  pg_isready -q -d "$DB" 2>/dev/null || pg_isready -q 2>/dev/null || {
    say "PostgreSQL is not accepting connections. Start it (for Homebrew: brew services start postgresql@16) and run start again."
    exit 3
  }
}

prepare_database() {
  if ! psql -lqt | cut -d'|' -f1 | tr -d ' ' | grep -qx "$DB"; then
    createdb "$DB" && say "created database $DB"
  fi
  ADHYAY_DATABASE_URL="$URL" uv run alembic upgrade head >/dev/null || { say "migration failed"; exit 6; }
  if [ "$(psql -X -d "$DB" -Atc "select count(*) from source_revisions where book_id = 'demo-water'")" = "0" ]; then
    ADHYAY_ENV=development ADHYAY_DEMO_ENABLED=true ADHYAY_DATABASE_URL="$URL" uv run python -m services.api.seed_demo
  fi
  local books
  books="$(psql -X -d "$DB" -Atc "select count(distinct book_id) from source_revisions where book_id in ('demo-selfauthored-en','demo-selfauthored-bn') and pdf_store = 'blob'")"
  if [ "$books" = "0" ]; then # a fresh database only; an existing one is never re-imported
    mkdir -p "$BLOBS"
    uv run python -m services.ingestion.demo_books --database-url "$URL" --blob-dir "$BLOBS" >/dev/null
    say "seeded demo books into $DB (PDFs in $BLOBS)"
  fi
}

check_blobs() {
  local hash bad=0
  while IFS= read -r hash; do
    [ -n "$hash" ] || continue
    if ! [[ "$hash" =~ ^[0-9a-f]{64}$ ]] ||
      ! printf '%s  %s\n' "$hash" "$BLOBS/${hash:0:2}/$hash.pdf" | shasum -a 256 -c --status 2>/dev/null; then
      say "Demo PDF ${hash:0:12}… is missing or altered in $BLOBS"; bad=1
    fi
  done < <(psql -X -d "$DB" -Atc "select distinct source_sha256 from source_revisions where pdf_store = 'blob' and book_id in ('demo-selfauthored-en','demo-selfauthored-bn')")
  [ "$bad" = 0 ] || { say "Restore the PDFs from the package's blob copy into $BLOBS; nothing was changed."; exit 5; }
}

ensure_emulator() {
  prune emulator
  local pid; pid="$(listener "$AUTH_PORT")"
  if [ -n "$pid" ]; then
    if emulator_is_ours "$pid"; then say "Auth Emulator: running on $AUTH_PORT (PID $pid), reused; accounts kept"; return 0; fi
    say "Port $AUTH_PORT is held by an unrelated process (PID $pid: $(cmdline "$pid" | cut -c1-80)). It was not touched."
    exit 4
  fi
  for p in "$HUB_PORT" "$LOG_PORT"; do
    pid="$(listener "$p")"
    [ -z "$pid" ] || { say "Emulator port $p is held by PID $pid; it was not touched."; exit 4; }
  done
  local data="$RUN/auth-data" import=()
  mkdir -p "$data"
  [ -f "$data/firebase-export-metadata.json" ] && import=(--import "$data")
  nohup firebase emulators:start --only auth --project "$AUTH_PROJECT" --config "$AUTH_CONFIG" \
    ${import[@]+"${import[@]}"} --export-on-exit "$data" >> "$RUN/emulator.log" 2>&1 < /dev/null &
  remember emulator $!
  local deadline=$((SECONDS + 90))
  while [ "$SECONDS" -lt "$deadline" ]; do
    pid="$(listener "$AUTH_PORT")"; [ -n "$pid" ] && emulator_is_ours "$pid" && break; sleep 1
  done
  pid="$(listener "$AUTH_PORT")"
  [ -n "$pid" ] || { say "Auth Emulator did not start; see $RUN/emulator.log"; exit 6; }
  is_owned emulator "$pid" || remember emulator "$pid"
  say "Auth Emulator: started on $AUTH_PORT (PID $pid)$([ "${#import[@]}" -gt 0 ] && echo ", accounts imported")"
}

live_env() { # the API's environment in live mode: shared settings, then the private file
  env -u OPENAI_API_KEY ADHYAY_OPENAI_API_KEY="${DEMO_LIVE_OPENAI_KEY:-}" \
    ADHYAY_ENV=development ADHYAY_DEMO_ENABLED=true ADHYAY_AUTH_MODE=firebase_emulator \
    ADHYAY_FIREBASE_PROJECT_ID="$AUTH_PROJECT" FIREBASE_AUTH_EMULATOR_HOST="127.0.0.1:$AUTH_PORT" \
    ADHYAY_DATABASE_URL="$URL" ADHYAY_BLOB_DIR="$BLOBS" ADHYAY_RETRIEVAL=hybrid ADHYAY_EMBEDDER=hash \
    ADHYAY_RETRIEVAL_K=4 bash -c 'set -a; . "$0"; set +a; exec "$@"' "$LIVE_ENV" "$@"
}

start_api_process() {
  if [ -n "$LIVE_ENV" ]; then
    if ! live_env uv run python -m services.api.live_preflight >> "$RUN/live-preflight.log" 2>&1; then
      say "LIVE preflight failed; the API was not started (see $RUN/live-preflight.log). Start without ADHYAY_DEMO_LIVE_ENV for extractive-only."
      exit 9
    fi
    nohup bash -c "$(declare -f live_env); LIVE_ENV='$LIVE_ENV' AUTH_PROJECT='$AUTH_PROJECT' AUTH_PORT='$AUTH_PORT' URL='$URL' BLOBS='$BLOBS' live_env uv run uvicorn services.api.app:create_app --factory --host 127.0.0.1 --port '$PORT'" \
      >> "$RUN/api.log" 2>&1 < /dev/null &
  else
  nohup env -u OPENAI_API_KEY -u ADHYAY_OPENAI_API_KEY \
    ADHYAY_ENV=development ADHYAY_DEMO_ENABLED=true ADHYAY_AUTH_MODE=firebase_emulator \
    ADHYAY_FIREBASE_PROJECT_ID="$AUTH_PROJECT" FIREBASE_AUTH_EMULATOR_HOST="127.0.0.1:$AUTH_PORT" \
    ADHYAY_DATABASE_URL="$URL" ADHYAY_BLOB_DIR="$BLOBS" \
    ADHYAY_RETRIEVAL=hybrid ADHYAY_EMBEDDER=hash ADHYAY_TUTOR=demo ADHYAY_RETRIEVAL_K=2 \
    uv run uvicorn services.api.app:create_app --factory --host 127.0.0.1 --port "$PORT" \
    >> "$RUN/api.log" 2>&1 < /dev/null &
  fi
  remember api $!
  local pid deadline=$((SECONDS + 60))
  while [ "$SECONDS" -lt "$deadline" ]; do api_ready && break; sleep 1; done
  pid="$(listener "$PORT")"
  if ! api_ready || [ -z "$pid" ]; then
    # Never leave a half-started API holding the port: stop only what this call started.
    for p in $(owned_pids api); do stop_pid "$p"; done
    prune api
    say "API did not become ready within 60 s; stopped the attempt. See $RUN/api.log"
    exit 6
  fi
  is_owned api "$pid" || remember api "$pid"
  say "API: started on $PORT (PID $pid)"
}

ensure_api() {
  prune api
  local pid; pid="$(listener "$PORT")"
  if [ -n "$pid" ]; then
    if api_ready; then
      if api_is_ours "$pid"; then
        is_owned api "$pid" || remember api "$pid"
        say "API: ready on $PORT (PID $pid), reused"; return 0
      fi
      say "API port $PORT is ready but served from another tree ($(cwd_of "$pid")); it was left running. Stop it yourself to run this package's pinned API."
      exit 8
    fi
    if is_owned api "$pid" || api_is_ours "$pid"; then
      say "API: PID $pid on $PORT is not ready; restarting this package's API"
      for p in $(owned_pids api) "$pid"; do stop_pid "$p"; done
      prune api
    else
      say "Port $PORT is held by an unrelated process (PID $pid: $(cmdline "$pid" | cut -c1-80)). It was not touched."
      exit 4
    fi
  fi
  start_api_process
}

ensure_supervisor() {
  prune supervisor
  [ -n "$(owned_pids supervisor)" ] && return 0
  if [ "${#PROFILE_ARGS[@]}" -gt 0 ] && launchctl list 2>/dev/null | grep -q "com.adhyay.demo-supervisor"; then
    say "Supervisor: provided by launchd (com.adhyay.demo-supervisor)"; return 0
  fi
  rm -f "$RUN/stopping"
  nohup "$SELF" ${PROFILE_ARGS[@]+"${PROFILE_ARGS[@]}"} supervise >> "$RUN/supervisor.log" 2>&1 < /dev/null &
  remember supervisor $!
  say "Supervisor: watching the API (PID $!)"
  if [ "${ADHYAY_DEMO_KEEP_AWAKE:-0}" = 1 ]; then
    nohup caffeinate -i -w "$!" >/dev/null 2>&1 < /dev/null &
    say "Keep-awake: idle sleep prevented while the supervisor runs (caffeinate PID $!)"
  fi
}

supervise() {
  local misses=0
  say "supervisor started for API $PORT"
  while [ ! -f "$RUN/stopping" ]; do
    sleep 5
    # STOP leaves "stopped" until the next START. A launchd-run supervisor (restarted by
    # KeepAlive if it exits) idles; a shell supervisor ends (QA-01-R2 R2-04).
    if [ -f "$RUN/stopped" ]; then
      [ "${ADHYAY_DEMO_SUPERVISOR_EXTERNAL:-0}" = 1 ] && continue
      break
    fi
    # Under launchd (ADHYAY_DEMO_SUPERVISOR_EXTERNAL=1) launchd owns the process and restarts it.
    [ "${ADHYAY_DEMO_SUPERVISOR_EXTERNAL:-0}" = 1 ] || is_owned supervisor $$ || { say "superseded; exiting"; exit 0; }
    [ -f "$RUN/stopping" ] && break
    if api_ready; then misses=0; continue; fi
    misses=$((misses + 1))
    # Not listening: recover at once. Listening but not ready: allow 3 checks (15 s).
    if [ -z "$(listener "$PORT")" ] || [ "$misses" -ge 3 ]; then
      say "API not ready (check $misses); recovering the API only"
      "$SELF" ${PROFILE_ARGS[@]+"${PROFILE_ARGS[@]}"} ensure-api || say "API recovery failed (exit $?); retrying"
      misses=0
    fi
    [ -n "$(listener "$AUTH_PORT")" ] || say "WARNING: Auth Emulator on $AUTH_PORT is not running; run start (demo accounts may need re-creating)"
  done
  say "supervisor stopping"
}

status() {
  local rc=0 pid
  for n in api emulator supervisor; do prune "$n"; done
  say "Python environment: ${UV_PROJECT_ENVIRONMENT:-$REPO/.venv}"
  if [ -n "$LIVE_ENV" ]; then say "Mode: LIVE requested (preflight-gated; $LIVE_ENV)"; else say "Mode: extractive-only"; fi
  if pg_isready -q 2>/dev/null; then say "PostgreSQL: accepting connections"; else say "PostgreSQL: NOT available"; rc=1; fi
  pid="$(listener "$AUTH_PORT")"
  if [ -z "$pid" ]; then say "Auth Emulator: stopped"; rc=1
  elif emulator_is_ours "$pid"; then say "Auth Emulator: running on $AUTH_PORT (PID $pid$(is_owned emulator "$pid" && echo ', started by this manager' || echo ', started elsewhere'))"
  else say "Auth Emulator port $AUTH_PORT: held by an unrelated process (PID $pid)"; rc=1; fi
  pid="$(listener "$PORT")"
  if [ -z "$pid" ]; then say "API: stopped"; rc=1
  elif api_ready; then
    if api_is_ours "$pid"; then say "API: ready on $PORT (PID $pid, source $REPO)"
    else say "API: ready on $PORT but served from $(cwd_of "$pid")"; rc=1; fi
  else say "API: PID $pid on $PORT is NOT ready"; rc=1; fi
  if [ -n "$(owned_pids supervisor)" ]; then say "Supervisor: running (PID $(owned_pids supervisor | head -1))"; else say "Supervisor: not running"; fi
  return $rc
}

stop() {
  touch "$RUN/stopping"
  for n in supervisor api emulator; do
    for p in $(owned_pids "$n"); do stop_pid "$p" && say "stopped $n process $p"; done
    prune "$n"
  done
  local pid; pid="$(listener "$PORT")"
  if [ -n "$pid" ] && api_is_ours "$pid"; then stop_pid "$pid" && say "stopped API process $pid (this package's, started elsewhere)"; fi
  pid="$(listener "$AUTH_PORT")"
  [ -n "$pid" ] && say "Auth Emulator PID $pid was left running (not started by this manager)."
  touch "$RUN/stopped"
  rm -f "$RUN/stopping"
}

case "$CMD" in
  start)
    rm -f "$RUN/stopped"; take_lock; check_postgres; prepare_database; check_blobs; ensure_emulator; ensure_api; ensure_supervisor; status ;;
  ensure-api) [ -f "$RUN/stopped" ] && { say "stopped by STOP; not recovering the API"; exit 0; }; take_lock; check_postgres; ensure_api ;;
  supervise) supervise ;;
  status) status ;;
  stop) stop ;;
  *) echo "Usage: $0 [--instructor] start|status|stop" >&2; exit 2 ;;
esac
