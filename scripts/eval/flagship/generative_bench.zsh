#!/bin/zsh
# Workstream H benchmark: for each model, start a dev API on :8305 (B uses :8304) (adhyay_flagship,
# ADHYAY_TUTOR=local_llm with that model), run generative_bench.py, stop the API.
# Run from the worktree root through flagship-coord/heavy.sh. Usage: generative_bench.zsh MODEL...
set -u
export PGHOST="$HOME/Library/Application Support/Adhyay/v2-f02" PGPORT=55480
M="$HOME/Library/Application Support/Adhyay/models"
V="$HOME/Library/Application Support/Adhyay/venvs/v2-f02-ml/bin"
NLI="$M/MoritzLaurer--mDeBERTa-v3-base-xnli-multilingual-nli-2mil7/b5113eb38ab63efdd7f280f8c144ea8b13f978ce"
OUT=docs/v2/flagship/eval
for MODEL in "$@"; do
  TAG=${MODEL#qwen3.5:}
  env ADHYAY_ENV=development ADHYAY_DEMO_ENABLED=true ADHYAY_LEARNING_ROUTES=true \
    ADHYAY_AUTH_MODE=firebase_emulator ADHYAY_FIREBASE_PROJECT_ID=demo-adhyay-local \
    FIREBASE_AUTH_EMULATOR_HOST=127.0.0.1:9099 ADHYAY_TUTOR=local_llm \
    ADHYAY_LOCAL_LLM_MODEL="$MODEL" ADHYAY_LOCAL_LLM_TIMEOUT_SECONDS=35 ADHYAY_TUTOR_TURN_TIMEOUT_SECONDS=45 \
    ADHYAY_DATABASE_URL=postgresql+psycopg:///adhyay_flagship \
    ADHYAY_BLOB_DIR="/Volumes/ssd(mac)2/Adhyay-Workspace/n01-library/blobs" \
    ADHYAY_RETRIEVAL=multilingual ADHYAY_CORPUS_QDRANT_URL=http://127.0.0.1:6333 \
    ADHYAY_LOCAL_EMBEDDING_SNAPSHOT="$M/Qwen--Qwen3-Embedding-0.6B/97b0c614be4d77ee51c0cef4e5f07c00f9eb65b3" \
    ADHYAY_LOCAL_RERANKER_SNAPSHOT="$HOME/.cache/huggingface/hub/models--BAAI--bge-reranker-v2-m3/snapshots/953dc6f6f85a1b2dbfca4c34a2796e7dde08d41e" \
    ADHYAY_LOCAL_ENTAILMENT_SNAPSHOT="$NLI" \
    "$V/uvicorn" services.api.app:create_app --factory --host 127.0.0.1 --port 8305 \
    > "/tmp/adhyay-h-api-$TAG.log" 2>&1 &
  API=$!
  # Served once startup (model warm-up) is done; adhyay_flagship may still lack migration 0022
  # (practice tables), which /ready reports as pending and the tutor does not use.
  for i in {1..60}; do curl -s -m 3 http://127.0.0.1:8305/ready | grep -q '"database":"ok"' && break; sleep 3; done
  kill -0 $API 2>/dev/null && curl -s -m 3 http://127.0.0.1:8305/ready | grep -q '"database":"ok"' \
    || { echo "dev API on :8305 did not start (see /tmp/adhyay-h-api-$TAG.log)"; kill $API 2>/dev/null; exit 1; }
  "$V/python" -m scripts.eval.flagship.generative_bench --model "$MODEL" --api http://127.0.0.1:8305 \
    --api-pid $API --nli "$NLI" --out "$OUT/generative-$TAG.json"
  kill $API; wait $API 2>/dev/null
done
