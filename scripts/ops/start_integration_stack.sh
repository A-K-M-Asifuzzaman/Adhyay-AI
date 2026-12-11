#!/bin/zsh
# I-01A isolated integration stack. Starts only what is not already listening; never restarts
# healthy services and never kills unrelated processes.
#   Auth Emulator :9099 | demo API :8000 (Flutter live tests) | library API :8301 (real NCTB books,
#   read-only use of the verified Qdrant collection). Disposable databases only:
#   adhyay_i01a_live (demo seed) and adhyay_i01a_library_test (copy of the library, migrated).
# Create them once: see docs/v2/i01a/STARTUP.md. Logs: ~/Library/Logs/Adhyay/i01a/.
# Stop: kill only the listeners you started on :8000, :8301 and :9099 (nothing else is touched).

set -euo pipefail

S="$HOME/Library/Logs/Adhyay/i01a"
mkdir -p "$S"
W="$(cd "$(dirname "$0")/../.." && pwd)"
V="$HOME/Library/Application Support/Adhyay/venvs/v2-f02-ml/bin"
M="$HOME/Library/Application Support/Adhyay/models"
PSQL="/opt/homebrew/opt/postgresql@16/bin/psql"
cd "$W"

export PGHOST="$HOME/Library/Application Support/Adhyay/v2-f02"
export PGPORT=55480

# Verify both disposable integration databases exist and carry the disposable marker.
# Never fall back to adhyay_n01_library, adhyay_v2_journey, or any non-disposable DB.
for db in adhyay_i01a_live adhyay_i01a_library_test; do
  marker=$("$PSQL" -h "$PGHOST" -p "$PGPORT" -d postgres -X -At -c \
    "SELECT COALESCE(pg_catalog.shobj_description(oid, 'pg_database'), '') FROM pg_database WHERE datname = '$db';" 2>/dev/null || true)
  if [[ "$marker" != "adhyay-disposable-test-database" ]]; then
    print -u2 -- "FAIL  database '$db' is missing or lacks the disposable marker (see docs/v2/i01a/STARTUP.md §4)"
    exit 1
  fi
done

is_listening() {
  lsof -nP -iTCP:"$1" -sTCP:LISTEN >/dev/null 2>&1
}

is_auth_emulator() {
  local body
  body=$(curl -sf -m 2 "http://127.0.0.1:9099/" 2>/dev/null) || return 1
  python3 -c 'import json,sys; d=json.loads(sys.argv[1]); sys.exit(0 if d.get("authEmulator", {}).get("ready") is True else 1)' "$body" 2>/dev/null
}

is_adhyay_health() {
  local port="$1" body
  body=$(curl -sf -m 2 "http://127.0.0.1:${port}/health" 2>/dev/null) || return 1
  python3 -c 'import json,sys; d=json.loads(sys.argv[1]); sys.exit(0 if d.get("service") == "adhyay-api" else 1)' "$body" 2>/dev/null
}

is_adhyay_ready() {
  local port="$1" body
  is_adhyay_health "$port" || return 1
  body=$(curl -sf -m 3 "http://127.0.0.1:${port}/ready" 2>/dev/null) || return 1
  python3 -c 'import json,sys; d=json.loads(sys.argv[1]); sys.exit(0 if d.get("status") == "ready" and d.get("database") == "ok" and d.get("migrations") == "current" else 1)' "$body" 2>/dev/null
}

COMMON=(
  ADHYAY_ENV=development
  ADHYAY_DEMO_ENABLED=true
  ADHYAY_LEARNING_ROUTES=true
  ADHYAY_AUTH_MODE=firebase_emulator
  ADHYAY_FIREBASE_PROJECT_ID=demo-adhyay-local
  FIREBASE_AUTH_EMULATOR_HOST=127.0.0.1:9099
  ADHYAY_TUTOR=demo
)

# 1. Firebase Auth Emulator (:9099)
if is_listening 9099; then
  if ! is_auth_emulator; then
    print -u2 -- "FAIL  port 9099 is occupied by a non-Firebase-Auth-Emulator process; refusing to kill or overwrite"
    exit 1
  fi
  print -- "ok    auth emulator already ready on :9099"
else
  nohup firebase emulators:start --only auth --project demo-adhyay-local --config firebase.json > "$S/emulator.log" 2>&1 &
  ready=0
  for i in {1..60}; do
    if is_auth_emulator; then
      ready=1
      break
    fi
    sleep 1
  done
  if [[ $ready -ne 1 ]]; then
    print -u2 -- "FAIL  auth emulator did not become ready on :9099 within 60s (see $S/emulator.log)"
    exit 1
  fi
  print -- "ok    auth emulator ready on :9099"
fi

# 2. Demo API (:8000 -> adhyay_i01a_live)
if is_listening 8000; then
  if ! is_adhyay_health 8000; then
    print -u2 -- "FAIL  port 8000 is occupied by a non-Adhyay process; refusing to kill or overwrite"
    exit 1
  fi
  print -- "ok    adhyay-api already listening on :8000"
else
  env "${COMMON[@]}" \
    ADHYAY_DATABASE_URL=postgresql+psycopg:///adhyay_i01a_live \
    ADHYAY_RETRIEVAL=hybrid \
    ADHYAY_EMBEDDER=hash \
    ADHYAY_RETRIEVAL_K=2 \
    nohup "$V/uvicorn" services.api.app:create_app --factory --host 127.0.0.1 --port 8000 > "$S/api-demo.log" 2>&1 &
fi

# 3. Real NCTB Library API (:8301 -> adhyay_i01a_library_test, read-only Qdrant)
if is_listening 8301; then
  if ! is_adhyay_health 8301; then
    print -u2 -- "FAIL  port 8301 is occupied by a non-Adhyay process; refusing to kill or overwrite"
    exit 1
  fi
  print -- "ok    adhyay-api already listening on :8301"
else
  env "${COMMON[@]}" \
    ADHYAY_DATABASE_URL=postgresql+psycopg:///adhyay_i01a_library_test \
    ADHYAY_BLOB_DIR="/Volumes/ssd(mac)2/Adhyay-Workspace/n01-library/blobs" \
    ADHYAY_RETRIEVAL=multilingual \
    ADHYAY_CORPUS_QDRANT_URL=http://127.0.0.1:6333 \
    ADHYAY_LOCAL_EMBEDDING_SNAPSHOT="$M/Qwen--Qwen3-Embedding-0.6B/97b0c614be4d77ee51c0cef4e5f07c00f9eb65b3" \
    ADHYAY_LOCAL_RERANKER_SNAPSHOT="$HOME/.cache/huggingface/hub/models--BAAI--bge-reranker-v2-m3/snapshots/953dc6f6f85a1b2dbfca4c34a2796e7dde08d41e" \
    ADHYAY_LOCAL_ENTAILMENT_SNAPSHOT="$M/MoritzLaurer--mDeBERTa-v3-base-xnli-multilingual-nli-2mil7/b5113eb38ab63efdd7f280f8c144ea8b13f978ce" \
    nohup "$V/uvicorn" services.api.app:create_app --factory --host 127.0.0.1 --port 8301 > "$S/api-library.log" 2>&1 &
fi

# 4. Verify identity + /ready on both APIs; fail nonzero if either is not ready.
fail=0
for p in 8000 8301; do
  ready=0
  for i in {1..180}; do
    if is_adhyay_ready "$p"; then
      ready=1
      break
    fi
    sleep 1
  done
  if [[ $ready -eq 1 ]]; then
    body=$(curl -sf -m 3 "http://127.0.0.1:${p}/ready")
    print -- "ok    :${p} ${body}"
  else
    body=$(curl -s -m 3 "http://127.0.0.1:${p}/ready" 2>/dev/null || echo "unreachable")
    print -u2 -- "FAIL  :${p} adhyay-api not ready (${body}); check $S/"
    fail=1
  fi
done

exit $fail
