# Local operations: Docker, Qdrant and service recovery (R-03)

Read-only findings from 11 Dec 2026. **No setting was changed:** the owner decides.

## Docker Desktop update configuration (as found)

Read from Docker Desktop's own settings API (`GET /app/settings` on its local backend socket); the settings file itself is protected by macOS.

| Setting | Value | Effect |
|---|---|---|
| Automatically download updates (`autoDownloadUpdates`) | **on** | Updates download in the background; one was downloaded after the 10 Dec restart. Installing one restarts Docker Desktop and stops every container. |
| Automatically update components (`silentModulesUpdate`) | **on** | CLI and plugin components update silently. |
| Disable updates (`disableUpdate`) | off | |
| Start Docker Desktop when you sign in (`autoStart`) | **off** | After a reboot Docker is not running, so Qdrant is down until Docker is opened. |
| Resource Saver (`useResourceSaver`) | on | Pauses only when no container is running, which does not apply while Qdrant runs. |

**10 Dec incident:** Docker's backend processes were killed (SIGKILL) at 18:09, which stopped Qdrant. No memory-pressure record was kept; the cause is unknown.

### Recommended for development (owner to apply)

In Docker Desktop: **Settings → Software updates.**

1. **Untick "Automatically download updates"**, so no update arrives half-installed in the middle of a run.
2. **Untick "Automatically update components."**
3. **Keep security updates manual.** Once a week, or when Docker shows a security notice: **Check for updates**, then install at a quiet time. Before installing, stop work that uses Qdrant; afterwards run the health check below.

Optionally, **Settings → General → "Start Docker Desktop when you sign in"**, so Qdrant is back after a reboot.

To revert: tick the same boxes again. No data is affected either way.

## Qdrant storage and restart behaviour (verified)

| | |
|---|---|
| Container | `adhyay-qdrant`, image `qdrant/qdrant:v1.20.0`, bound to 127.0.0.1:6333/6334 only, telemetry disabled |
| Data | Named volume `adhyay-qdrant` mounted at `/qdrant/storage` (local driver, inside Docker's disk image). It survives container restarts, Docker restarts and updates. |
| Restart policy | `unless-stopped`: restarts when Docker starts, unless it was stopped by hand |
| Collections | `n01-corpus-ccc82a76d4030aee2d9f8ed88f99946b`: 65,116 verified library points. `n01-fixture-ccc82a76d4030aee2d9f8ed88f99946b`: 65,648 fixture points. |

**Never** run `docker rm -v adhyay-qdrant`, `docker volume rm adhyay-qdrant`, `docker system prune --volumes`, or Docker Desktop's "Clean / Purge data" or "Reset to factory defaults". Each deletes the verified collections, which take about three hours to rebuild.

## Health check (read-only)

`scripts/ops/check_services.sh` checks:
- Docker;
- the Qdrant container;
- both collections, with exact point counts;
- the AppLink callback edge on :8200;
- cloudflared;
- caffeinate.

It exits 1 if anything needs attention, and it never starts, stops or changes anything.

## Non-destructive recovery

Act only on what the health check reports. Never restart a healthy service.

| Health check says | Do |
|---|---|
| Docker daemon not reachable | `open -a Docker`, wait for it, run the check again |
| Qdrant container exited | `docker start adhyay-qdrant` (data is in the volume) |
| A collection's count differs | Stop. Do not re-index over it; investigate first (verify with `services.ingestion.corpus_index --verify`) |
| Callback edge, cloudflared or caffeinate down | These belong to AppLink (H-01): restart with `scripts/run_applink_edge.sh` in the AppLink worktree, sending off. A new quick-tunnel URL would need the AppLink portal updating, so prefer leaving it to the owner. |
| External SSD missing (11 Dec) | Reconnect the SSD. Worktrees and library PDFs are on it; Qdrant and PostgreSQL are on the internal disk and keep running. |
