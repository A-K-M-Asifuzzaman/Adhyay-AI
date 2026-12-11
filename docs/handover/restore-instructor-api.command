#!/bin/bash
# Restores only the instructor API (port 8016) from the pinned demo package, reusing the
# still-running instructor Auth Emulator (9199) and database. Same settings as
# runtime/scripts/demo/start-demo.sh --instructor, step 3. Keep this window open.
set -euo pipefail
export PATH="/opt/homebrew/bin:/usr/local/bin:$PATH" UV_OFFLINE=1
unset PGHOSTADDR; export PGHOST=/tmp
cd "/Volumes/ssd(mac)2/Adhyay-Workspace/Adhyay-AI-Instructor-Demo/runtime"
env -u OPENAI_API_KEY -u ADHYAY_OPENAI_API_KEY \
  ADHYAY_ENV=development ADHYAY_DEMO_ENABLED=true ADHYAY_AUTH_MODE=firebase_emulator \
  ADHYAY_FIREBASE_PROJECT_ID=demo-adhyay-instructor FIREBASE_AUTH_EMULATOR_HOST=127.0.0.1:9199 \
  ADHYAY_DATABASE_URL="postgresql+psycopg:///adhyay_instructor_ui06r3" \
  ADHYAY_BLOB_DIR="$PWD/.demo-run/instructor/blobs" \
  ADHYAY_RETRIEVAL=hybrid ADHYAY_EMBEDDER=hash ADHYAY_TUTOR=demo ADHYAY_RETRIEVAL_K=2 \
  uv run uvicorn services.api.app:create_app --factory --host 127.0.0.1 --port 8016
