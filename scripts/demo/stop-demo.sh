#!/usr/bin/env bash
# Stop only the processes started by start-demo.sh (PIDs recorded in .demo-run/*.pid).
set -uo pipefail
REPO="$(cd "$(dirname "$0")/../.." && pwd)"
RUN="$REPO/.demo-run"
if [ "$#" -eq 1 ] && [ "$1" = --instructor ]; then
  source "$REPO/scripts/demo/instructor.sh"
elif [ "$#" -ne 0 ]; then
  echo "Usage: $0 [--instructor]" >&2; exit 2
fi
for name in api emulator; do
  f="$RUN/$name.pid"
  [ -f "$f" ] || continue
  unverifiable=false
  while IFS='|' read -r pid started; do
    [[ "$pid" =~ ^[0-9]+$ ]] || continue
    actual="$(ps -p "$pid" -o lstart=)"
    [ -n "$actual" ] || continue
    if [ -z "$started" ]; then
      echo "Process $pid has an old PID record without a start time. Verify it before stopping it." >&2
      unverifiable=true
    elif [ "$actual" = "$started" ]; then
      kill "$pid" && echo "stopped $name process $pid"
    fi
  done < "$f"
  [ "$unverifiable" = true ] || rm -f "$f"
done
