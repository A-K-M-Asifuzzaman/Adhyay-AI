# Plan: move the demo's Python environment to the internal disk (needs owner approval)

**Why:**
- All four demo-API crashes were SIGBUS / KERN_MEMORY_ERROR at the first instruction of psycopg's `PGconn.socket` getter.
- That code is loaded from the venv on the external USB SSD, and each crash came under swap exhaustion.
- **Hypothesis, not proven:** pages of code on the external disk could not be read back under memory pressure. Moving the venv to the internal disk tests and removes this possible factor.

**Not done.** It needs the demo stopped, which the brief forbids without the owner.

## Option B (recommended; smallest change)

Keep the package where it is, and only put its `.venv` on the internal disk.

1. **Choose a window when the demo is not needed.** Run `STOP_ADHYAY_DEMO.command`.
   - It stops the API, the supervisor and the Auth Emulator the manager started.
   - The emulator exports its accounts on a graceful stop, and START re-imports them. R1 and R2 rehearsals verified this.
2. `mv runtime/.venv runtime/.venv.external-backup` (keep it for rollback).
3. `mkdir -p ~/AdhyayDemoEnv && ln -s ~/AdhyayDemoEnv/venv runtime/.venv`.
4. In `runtime/`, run `UV_PROJECT_ENVIRONMENT=$HOME/AdhyayDemoEnv/venv uv sync --frozen`.
   - It installs from the same pinned `uv.lock` (SHA-256 `8baa510e…`, recorded in the manifest).
   - Then confirm `uv.lock` is unchanged.
5. Run `START_ADHYAY_DEMO.command`, then `CHECK_ADHYAY_DEMO.command`.
   - Expect: `/ready` reports the database ok and migrations current; the old demo learner signs in.
6. **Verify identity:** `runtime/.venv/bin/python -c "import psycopg_binary, os; print(psycopg_binary.__file__)"` must point into `~/AdhyayDemoEnv`.
7. **Rollback:** STOP, remove the symlink, rename the backup back, START.

## Option A

Copy the whole `Adhyay-AI-Instructor-Demo` to the internal disk (36 GiB free) and point the `.command` launchers there.

It is more thorough: the supervisor script would also be off the external disk, and it too died with each crash. But it changes the package location in the manifest. Re-verify the 516-file identity afterwards.

## Not in this plan

- **The PostgreSQL database:** unchanged, on the shared local server.
- **A LaunchAgent:** still needs separate approval. If one is installed, first copy R3's `scripts/demo/demo-service.sh`, which has the STOP fix for launchd mode.
