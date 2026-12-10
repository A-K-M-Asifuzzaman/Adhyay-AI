#!/bin/sh
# Start the callback-only AppLink edge on 127.0.0.1:8200, behind the existing tunnel.
#
#   scripts/run_applink_edge.sh          receive and process; replies recorded, never sent
#   scripts/run_applink_edge.sh send     also send replies, capped by the daily MT limit
#
# Credentials come only from the private file below (mode 600, outside Git): the application
# ID, API key and callback token are never typed on a command line or printed. The backend is
# the real one: question bank, grader, learner progress in the journey database.
set -eu
ENV_FILE="$HOME/Library/Application Support/Adhyay/private-live/applink.env"
[ "$(stat -f %Lp "$ENV_FILE")" = 600 ] || { echo "credential file must be mode 600" >&2; exit 1; }
set -a
. "$ENV_FILE"
set +a
case "${1:-off}" in
send) ADHYAY_APPLINK_SEND=on ;;
off) ADHYAY_APPLINK_SEND=off ;;
*) echo "usage: $0 [send]" >&2; exit 2 ;;
esac
ADHYAY_APPLINK_DAILY_MT_LIMIT="${ADHYAY_APPLINK_DAILY_MT_LIMIT:-20}"
SUPPORT="$HOME/Library/Application Support/Adhyay"
export ADHYAY_APPLINK_SEND ADHYAY_APPLINK_DAILY_MT_LIMIT \
  ADHYAY_ENV=development ADHYAY_DEMO_ENABLED=true \
  ADHYAY_DATABASE_URL=postgresql+psycopg:///adhyay_v2_journey \
  ADHYAY_BLOB_DIR="$SUPPORT/v2-f02/journey-blobs" \
  ADHYAY_RETRIEVAL=hybrid ADHYAY_RETRIEVAL_K=2 ADHYAY_EMBEDDER=hash ADHYAY_TUTOR=demo \
  PGHOST="$SUPPORT/v2-f02" PGPORT=55480 UV_PROJECT_ENVIRONMENT="$SUPPORT/venvs/v2-f02"
unset OPENAI_API_KEY ADHYAY_OPENAI_API_KEY ADHYAY_JEV_API_KEY
cd "$(dirname "$0")/.."
exec uv run --frozen uvicorn scripts.applink_edge:app --host 127.0.0.1 --port 8200 --no-access-log
