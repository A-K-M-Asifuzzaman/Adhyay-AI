#!/bin/zsh
# Read-only health check of the local services Adhyay's development depends on. It starts,
# stops and changes nothing: it reports, and exits 1 if anything needs attention.
#
#   scripts/ops/check_services.sh            # one check
#   while sleep 300; do scripts/ops/check_services.sh || say "Adhyay service down"; done
#
# Expected: the SSD mounted; PostgreSQL v2-f02 up; the three pinned model snapshots present;
# Docker running; Qdrant ready on 127.0.0.1:6333 with the verified library
# (65,116 points) and fixture (65,648) collections; the AppLink callback edge on 8200;
# cloudflared and caffeinate running. To restore Qdrant after Docker stops (R-02 note):
#   open -a Docker && docker start adhyay-qdrant      # the named volume keeps the data

fail=0
ok() { print -- "ok    $1"; }
bad() { print -- "FAIL  $1"; fail=1; }
SSD="/Volumes/ssd(mac)2"
A="$HOME/Library/Application Support/Adhyay"

# I-01A: the external SSD (worktrees, library PDFs) and the internal-disk dependencies.
[[ -d "$SSD/Adhaya AI" ]] && ok "external SSD mounted" || bad "external SSD not mounted ($SSD): reconnect it; nothing else is affected"
for w in next n01 v2 ui; do
  d="$SSD/Adhaya AI/Adhyay-AI-$w"
  [[ -d "$d" ]] || continue
  head=$(git -C "$d" rev-parse --short HEAD 2>/dev/null) && ok "worktree $w at $head" || bad "worktree $w unreadable"
done
[[ -d "$SSD/Adhyay-Workspace/n01-library/blobs" ]] && ok "library PDFs" || bad "library PDFs missing (SSD)"
if /opt/homebrew/opt/postgresql@16/bin/pg_isready -q -h "$A/v2-f02" -p 55480; then ok "PostgreSQL (v2-f02, :55480)"
else bad "PostgreSQL v2-f02 not accepting connections"; fi
for m in "$A/models/Qwen--Qwen3-Embedding-0.6B/97b0c614be4d77ee51c0cef4e5f07c00f9eb65b3" \
         "$A/models/MoritzLaurer--mDeBERTa-v3-base-xnli-multilingual-nli-2mil7/b5113eb38ab63efdd7f280f8c144ea8b13f978ce" \
         "$HOME/.cache/huggingface/hub/models--BAAI--bge-reranker-v2-m3/snapshots/953dc6f6f85a1b2dbfca4c34a2796e7dde08d41e"; do
  label=${m:h:t}; [[ $label == snapshots ]] && label=${m:h:h:t}  # Hugging Face cache layout
  [[ -f "$m/model.safetensors" ]] && ok "model $label" || bad "model snapshot missing: $m"
done

docker info >/dev/null 2>&1 && ok "docker daemon" || bad "docker daemon not reachable (Docker Desktop stopped?)"
state=$(docker inspect -f '{{.State.Status}}' adhyay-qdrant 2>/dev/null)
[[ $state == running ]] && ok "qdrant container" || bad "qdrant container: ${state:-missing}"
if curl -sf -m 3 http://127.0.0.1:6333/readyz >/dev/null; then
  ok "qdrant ready"
  for name expected in n01-corpus-ccc82a76d4030aee2d9f8ed88f99946b 65116 \
                       n01-fixture-ccc82a76d4030aee2d9f8ed88f99946b 65648; do
    got=$(curl -sf -m 5 "http://127.0.0.1:6333/collections/$name" | python3 -c \
      'import json,sys; r=json.load(sys.stdin)["result"]; print(r["status"], r["points_count"])' 2>/dev/null)
    [[ $got == "green $expected" ]] && ok "$name ($got)" || bad "$name: ${got:-unreadable} (expected green $expected)"
  done
else
  bad "qdrant not answering on 127.0.0.1:6333"
fi
lsof -nP -iTCP:8200 -sTCP:LISTEN >/dev/null 2>&1 && ok "callback edge on :8200" || bad "callback edge not listening on :8200"
pgrep -x cloudflared >/dev/null && ok "cloudflared" || bad "cloudflared not running"
pgrep -x caffeinate >/dev/null && ok "caffeinate" || bad "caffeinate not running"
exit $fail
