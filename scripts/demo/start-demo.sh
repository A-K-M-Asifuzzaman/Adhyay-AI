#!/usr/bin/env bash
# Start the free, local instructor demo: Firebase Auth Emulator + FastAPI in fallback mode.
# No OpenAI call is possible: deterministic tutor, local hash embedder, no API key passed.
#
#   scripts/demo/start-demo.sh            # first run builds the database and demo books
#   scripts/demo/stop-demo.sh             # stops only what this script started
#
# Settings (environment, all optional):
#   ADHYAY_DEMO_DB=adhyay_demo            PostgreSQL database (created if missing)
#   ADHYAY_DEMO_BLOBS=<repo>/.demo-run/blobs   where the demo PDFs are written
#   ADHYAY_DEMO_PORT=8000                 API port
# Needs: PostgreSQL 16 (createdb/psql on PATH), uv, Firebase CLI. Run from anywhere.
set -euo pipefail
REPO="$(cd "$(dirname "$0")/../.." && pwd)"
RUN="$REPO/.demo-run"; mkdir -p "$RUN"
DB="${ADHYAY_DEMO_DB:-adhyay_demo}"
BLOBS="${ADHYAY_DEMO_BLOBS:-$RUN/blobs}"
PORT="${ADHYAY_DEMO_PORT:-8000}"
URL="postgresql+psycopg:///$DB"
cd "$REPO"

listening() { lsof -tiTCP:"$1" -sTCP:LISTEN >/dev/null 2>&1; }

if listening "$PORT"; then
  echo "Port $PORT is already in use. Stop that process or set ADHYAY_DEMO_PORT." >&2; exit 1
fi

# 1. Database and demo content (idempotent).
if ! psql -lqt | cut -d'|' -f1 | grep -qw "$DB"; then
  createdb "$DB"; echo "created database $DB"
fi
ADHYAY_DATABASE_URL="$URL" uv run alembic upgrade head >/dev/null
if [ "$(psql -d "$DB" -Atc "select count(*) from source_revisions" 2>/dev/null)" = "0" ]; then
  ADHYAY_ENV=development ADHYAY_DEMO_ENABLED=true ADHYAY_DATABASE_URL="$URL" \
    uv run python -m services.api.seed_demo
  mkdir -p "$BLOBS"
  uv run python -m services.ingestion.demo_books --database-url "$URL" --blob-dir "$BLOBS" >/dev/null
  echo "seeded demo books into $DB (PDFs in $BLOBS)"
fi

if [ -z "$(ls -A "$BLOBS" 2>/dev/null)" ]; then
  echo "No demo PDFs in $BLOBS. $DB was seeded with another folder: set ADHYAY_DEMO_BLOBS to it." >&2
  exit 1
fi

# 2. Auth Emulator: reuse a running one, otherwise start ours.
if listening 9099; then
  echo "Auth Emulator already running on 9099 (not started by this script)"
else
  firebase emulators:start --only auth --project demo-adhyay-local \
    --config firebase.json > "$RUN/emulator.log" 2>&1 &
  echo $! > "$RUN/emulator.pid"
  for _ in $(seq 1 60); do listening 9099 && break; sleep 1; done
  listening 9099 || { echo "Auth Emulator did not start; see $RUN/emulator.log" >&2; exit 1; }
  lsof -tiTCP:9099 -sTCP:LISTEN >> "$RUN/emulator.pid"
fi

# 3. API in fallback mode.
env -u ADHYAY_OPENAI_API_KEY \
  ADHYAY_ENV=development ADHYAY_DEMO_ENABLED=true ADHYAY_AUTH_MODE=firebase_emulator \
  ADHYAY_FIREBASE_PROJECT_ID=demo-adhyay-local FIREBASE_AUTH_EMULATOR_HOST=127.0.0.1:9099 \
  ADHYAY_DATABASE_URL="$URL" ADHYAY_BLOB_DIR="$BLOBS" \
  ADHYAY_RETRIEVAL=hybrid ADHYAY_EMBEDDER=hash ADHYAY_TUTOR=demo ADHYAY_RETRIEVAL_K=2 \
  uv run uvicorn services.api.app:create_app --factory --host 127.0.0.1 --port "$PORT" \
  > "$RUN/api.log" 2>&1 &
echo $! > "$RUN/api.pid"
for _ in $(seq 1 60); do curl -fs "127.0.0.1:$PORT/ready" >/dev/null && break; sleep 1; done
curl -fs "127.0.0.1:$PORT/ready" >/dev/null || { echo "API not ready; see $RUN/api.log" >&2; exit 1; }
# `uv run` and `firebase` start the real servers as child processes: record those too.
lsof -tiTCP:"$PORT" -sTCP:LISTEN >> "$RUN/api.pid"
echo "Demo API ready on http://127.0.0.1:$PORT (database $DB). Logs: $RUN/"
echo "Android: adb reverse tcp:8000 tcp:$PORT && adb reverse tcp:9099 tcp:9099"
