#!/usr/bin/env bash
# Start the free, local instructor demo: Firebase Auth Emulator + FastAPI in fallback mode.
# No OpenAI call is possible: deterministic tutor, local hash embedder, no API key passed.
#
#   scripts/demo/start-demo.sh            # first run builds the database and demo books
#   scripts/demo/stop-demo.sh             # stops only what this script started
#   scripts/demo/start-demo.sh --instructor  # isolated persistent instructor demo
#
# Settings (environment, all optional):
#   ADHYAY_DEMO_DB=adhyay_demo            PostgreSQL database (created if missing)
#   ADHYAY_DEMO_BLOBS=<repo>/.demo-run/blobs   where the demo PDFs are written
#   ADHYAY_DEMO_PORT=8000                 API port
# Needs: PostgreSQL 16 (createdb/psql on PATH), uv, Firebase CLI. Run from anywhere.
set -euo pipefail
REPO="$(cd "$(dirname "$0")/../.." && pwd)"
RUN="$REPO/.demo-run"
DB="${ADHYAY_DEMO_DB:-adhyay_demo}"
BLOBS="${ADHYAY_DEMO_BLOBS:-$RUN/blobs}"
PORT="${ADHYAY_DEMO_PORT:-8000}"
AUTH_PORT=9099
AUTH_PROJECT=demo-adhyay-local
AUTH_CONFIG="$REPO/firebase.json"
if [ "$#" -eq 1 ] && [ "$1" = --instructor ]; then
  source "$REPO/scripts/demo/instructor.sh"
  unset PGHOSTADDR
  export PGHOST=/tmp
elif [ "$#" -ne 0 ]; then
  echo "Usage: $0 [--instructor]" >&2; exit 2
fi
mkdir -p "$RUN"
URL="postgresql+psycopg:///$DB"
cd "$REPO"

listening() { lsof -tiTCP:"$1" -sTCP:LISTEN >/dev/null 2>&1; }
remember() {
  local pid="$1" file="$2" started
  started="$(ps -p "$pid" -o lstart=)"
  [ -n "$started" ] && printf '%s|%s\n' "$pid" "$started" >> "$file"
}

if listening "$PORT"; then
  echo "Port $PORT is already in use. Stop that process or set ADHYAY_DEMO_PORT." >&2; exit 1
fi

if [ "${1:-}" = --instructor ]; then
  for port in "$AUTH_PORT" 4411 4511; do
    if listening "$port"; then
      echo "Instructor emulator port $port is already in use." >&2; exit 1
    fi
  done
fi

# 1. Database and demo content (idempotent).
if ! psql -lqt | cut -d'|' -f1 | grep -qw "$DB"; then
  createdb "$DB"; echo "created database $DB"
fi
ADHYAY_DATABASE_URL="$URL" uv run alembic upgrade head >/dev/null
if [ "$(psql -X -d "$DB" -Atc "select count(*) from source_revisions where book_id = 'demo-water'")" = "0" ]; then
  ADHYAY_ENV=development ADHYAY_DEMO_ENABLED=true ADHYAY_DATABASE_URL="$URL" \
    uv run python -m services.api.seed_demo
fi
if [ "$(psql -X -d "$DB" -Atc "select count(distinct book_id) from source_revisions where book_id in ('demo-selfauthored-en', 'demo-selfauthored-bn') and pdf_store = 'blob'")" -ne 2 ]; then
  mkdir -p "$BLOBS"
  uv run python -m services.ingestion.demo_books --database-url "$URL" --blob-dir "$BLOBS" >/dev/null
  echo "seeded demo books into $DB (PDFs in $BLOBS)"
fi

hashes="$(psql -X -d "$DB" -Atc "select distinct source_sha256 from source_revisions where pdf_store = 'blob' and book_id in ('demo-selfauthored-en', 'demo-selfauthored-bn')")"
while IFS= read -r hash; do
  if ! [[ "$hash" =~ ^[0-9a-f]{64}$ ]] ||
    ! printf '%s  %s\n' "$hash" "$BLOBS/${hash:0:2}/$hash.pdf" | shasum -a 256 -c --status; then
    echo "Demo PDF missing or invalid in $BLOBS (database $DB)." >&2; exit 1
  fi
done <<< "$hashes"

# 2. Auth Emulator: reuse a running one, otherwise start ours.
if listening "$AUTH_PORT"; then
  echo "Auth Emulator already running on $AUTH_PORT (not started by this script)"
else
  firebase emulators:start --only auth --project "$AUTH_PROJECT" \
    --config "$AUTH_CONFIG" > "$RUN/emulator.log" 2>&1 &
  : > "$RUN/emulator.pid"
  remember "$!" "$RUN/emulator.pid"
  for _ in $(seq 1 60); do listening "$AUTH_PORT" && break; sleep 1; done
  listening "$AUTH_PORT" || { echo "Auth Emulator did not start; see $RUN/emulator.log" >&2; exit 1; }
fi

# 3. API in fallback mode.
env -u OPENAI_API_KEY -u ADHYAY_OPENAI_API_KEY \
  ADHYAY_ENV=development ADHYAY_DEMO_ENABLED=true ADHYAY_AUTH_MODE=firebase_emulator \
  ADHYAY_FIREBASE_PROJECT_ID="$AUTH_PROJECT" FIREBASE_AUTH_EMULATOR_HOST="127.0.0.1:$AUTH_PORT" \
  ADHYAY_DATABASE_URL="$URL" ADHYAY_BLOB_DIR="$BLOBS" \
  ADHYAY_RETRIEVAL=hybrid ADHYAY_EMBEDDER=hash ADHYAY_TUTOR=demo ADHYAY_RETRIEVAL_K=2 \
  uv run uvicorn services.api.app:create_app --factory --host 127.0.0.1 --port "$PORT" \
  > "$RUN/api.log" 2>&1 &
: > "$RUN/api.pid"
remember "$!" "$RUN/api.pid"
for _ in $(seq 1 60); do curl -fs "127.0.0.1:$PORT/ready" >/dev/null && break; sleep 1; done
curl -fs "127.0.0.1:$PORT/ready" >/dev/null || { echo "API not ready; see $RUN/api.log" >&2; exit 1; }
# `uv run` can start Uvicorn as a child.
for pid in $(lsof -tiTCP:"$PORT" -sTCP:LISTEN); do remember "$pid" "$RUN/api.pid"; done
echo "Demo API ready on http://127.0.0.1:$PORT (database $DB). Logs: $RUN/"
DEVICE_API_PORT=8000
[ "${1:-}" != --instructor ] || DEVICE_API_PORT="$PORT"
echo "Android: adb reverse tcp:$DEVICE_API_PORT tcp:$PORT && adb reverse tcp:$AUTH_PORT tcp:$AUTH_PORT"
