#!/usr/bin/env bash
# Stop only the processes started by start-demo.sh (PIDs recorded in .demo-run/*.pid).
set -uo pipefail
RUN="$(cd "$(dirname "$0")/../.." && pwd)/.demo-run"
for name in api emulator; do
  f="$RUN/$name.pid"
  [ -f "$f" ] || continue
  for pid in $(sort -u "$f"); do
    kill -0 "$pid" 2>/dev/null && kill "$pid" && echo "stopped $name process $pid"
  done
  rm -f "$f"
done
