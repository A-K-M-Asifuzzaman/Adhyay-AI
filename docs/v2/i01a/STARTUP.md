# Unified development startup, health check and recovery (I-01A)

**Rule:** check first, start only what is down, never restart a healthy service.

## 1. Where things live

| Piece | Location | Survives an SSD disconnect |
|---|---|---|
| Worktrees (backend, UI, NCTB, AppLink), library PDFs (`Adhyay-Workspace/n01-library/blobs`) | external SSD `/Volumes/ssd(mac)2` | no (unavailable until reconnected) |
| PostgreSQL cluster `v2-f02` (port 55480, socket only) | `~/Library/Application Support/Adhyay/v2-f02/pg` | yes |
| Model snapshots (Qwen3 embedding, mDeBERTa NLI) | `~/Library/Application Support/Adhyay/models` | yes |
| Model snapshot (BGE reranker) | `~/.cache/huggingface/hub` | yes |
| Qdrant `adhyay-qdrant` (named volume, `unless-stopped`) | Docker Desktop disk image (`Docker.raw`) | yes, but lost if the disk image is deleted (13 Dec) |
| Qdrant snapshots (backup of both collections) | external SSD `Adhyay-Workspace/qdrant-snapshots` | no (unavailable until reconnected) |
| AppLink callback edge (:8200), cloudflared, caffeinate | processes started from the AppLink worktree | they keep running; the edge imports code from the SSD |

## 2. Health check (read-only)

```sh
scripts/ops/check_services.sh     # exit 0 = all ok; lists each FAIL
```

**Checks:**
- the SSD is mounted;
- each worktree is readable (its HEAD);
- the library PDFs are present;
- PostgreSQL `v2-f02` accepts connections;
- the three model snapshots are present;
- Docker is running;
- the Qdrant container and both collections hold their exact point counts (65,116 library, 65,648 fixture);
- the AppLink edge, cloudflared and caffeinate are running.

## 3. Startup order (only for what the check reports down)

1. **External SSD:** reconnect it (Finder shows `ssd(mac)2`). Then, in each worktree, run `git status` and `git fsck --no-dangling`. After the 11 Dec disconnect both were clean and no uncommitted work was lost.
2. **PostgreSQL:**
   ```sh
   /opt/homebrew/opt/postgresql@16/bin/pg_ctl -D "$HOME/Library/Application Support/Adhyay/v2-f02/pg" -l "$HOME/Library/Application Support/Adhyay/v2-f02/pg.log" \
     -o "-c listen_addresses= -k '$HOME/Library/Application Support/Adhyay/v2-f02' -p 55480" start
   ```
3. **Docker and Qdrant:** `open -a Docker`, wait, then `docker start adhyay-qdrant` (only if it exited). Never remove the container or the volume. If the container or a collection is **missing**, follow the restore procedure in [r03/OPERATIONS.md](../r03/OPERATIONS.md#restore-qdrant-owner-approval-required) (owner approval).
4. **Integration stack** (optional, for app testing): `scripts/ops/start_integration_stack.sh` verifies both disposable databases carry the `adhyay-disposable-test-database` marker, checks service identity on `:9099` (`authEmulator.ready`), `:8000` (`/health` + `/ready`), and `:8301` (`/health` + `/ready`), starts only what is not already listening, never kills unrelated processes, and exits nonzero if any port is occupied by another service or fails `/ready`.
5. **AppLink:** separate (H-01). Restart only from the AppLink worktree with `scripts/run_applink_edge.sh`, sending off. A new quick-tunnel URL would need the portal updating, so leave that to the owner.

## 4. One-time setup of the disposable integration databases

```sh
export PGHOST="$HOME/Library/Application Support/Adhyay/v2-f02" PGPORT=55480
createdb -T adhyay_n01_library adhyay_i01a_library_test   # copy of the imported library
createdb adhyay_i01a_live                                   # empty, for the demo seed
for db in adhyay_i01a_library_test adhyay_i01a_live; do
  ADHYAY_DATABASE_URL=postgresql+psycopg:///$db alembic upgrade head
  psql -d postgres -c "COMMENT ON DATABASE $db IS 'adhyay-disposable-test-database'"
done
ADHYAY_ENV=test ADHYAY_DEMO_ENABLED=true ADHYAY_DATABASE_URL=postgresql+psycopg:///adhyay_i01a_live \
  python -m services.api.seed_demo
```

**Rules:**
- Never point tests at `adhyay_v2_journey` (the AppLink callback database), the instructor or demo databases, or a learner database.
- The library API uses the verified Qdrant collection **read-only** (`SharedCorpusIndex` searches and retrieves; it never writes).

## 5. Recovery after an SSD disconnect (what happened on 11 Dec)

1. **Stop starting new work.** Services on the internal disk keep running: PostgreSQL, Docker, Qdrant, and the already-running processes.
2. **Reconnect the SSD**, then run `scripts/ops/check_services.sh`.
3. **In each worktree:** `git status --short` (uncommitted files are still there) and `git fsck --no-dangling`.
4. **Re-run whatever was interrupted.** Evaluation runs are restartable from scratch; the library index is resumable by design (`corpus_index`).
5. **If the AppLink edge failed** while the SSD was away (it imports code from the SSD), restart it from its worktree with sending off.

## 6. Database recovery

- **Disposable test databases** (`adhyay_*test*`, `adhyay_*_live`): drop and recreate them (§4).
- **The library database** (`adhyay_n01_library`): re-import from the PDFs with the N-01 import procedure (NCTB checkpoint `e9a5ae5`). The vectors are in Qdrant and are matched by passage ID and text hash, so they are not re-embedded.
- **No production data** lives on this machine.
