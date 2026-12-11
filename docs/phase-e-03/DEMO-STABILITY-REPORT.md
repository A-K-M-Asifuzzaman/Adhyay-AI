# Phase E-03 instructor demo stability report

## Current runtime (inspected 4 Dec 2026, read-only)

| Part | Location |
|---|---|
| Pinned source, launcher, logs, PDF blobs, Auth Emulator data | `Adhyay-AI-Instructor-Demo/runtime/` on the external SSD (`/Volumes/ssd(mac)2`: USB, APFS, solid state) |
| Python environment | `runtime/.venv` on the external SSD (216 MB). Its 49 native libraries (`.so`) are memory-mapped from there |
| Python interpreter | pyenv 3.12.6 on the internal disk |
| PostgreSQL, instructor database `adhyay_instructor_ui06r3` | Homebrew PostgreSQL, internal disk |
| Free space | Internal 34 GB; external 63 GB |

## Findings

**Confirmed (from the evidence):**

1. Two API crash reports (`~/Library/Logs/DiagnosticReports/python3.12-2026-12-03-161547.ips` and `…-12-04-095439.ips`). Both:
   - are `EXC_BAD_ACCESS / SIGBUS`, `KERN_MEMORY_ERROR`;
   - happened while executing code from a **file-backed** memory mapping (an `r-x` mapped file of 224 KB);
   - happened at the same offset in that mapping, in a Python attribute access.

   This error means the kernel could not read a page of a mapped file.
2. The Mac went through sleep and dark-wake cycles before both crashes. On 4 Dec it slept from 03:23 and fully woke at 09:46; the crash came at 09:54, on the first request after waking. On 3 Dec it woke at 15:18; the crash came at 16:15.
3. No file in the runtime's virtual environment changed after 2 Dec, so the crashes were not caused by files being rewritten while mapped.
4. The running instructor API maps **82** native libraries from the external SSD (`vmmap`).
5. On 4 Dec, the supervisor (a bash loop) had already stopped by about 02:50: its health checks stop in `api.log` there. It logged nothing on exit. Without it, the crashed API was not restarted.

**Hypothesis (not proven).** Pages of native libraries mapped from the external USB disk could not be read back after the disk slept or was briefly unavailable, causing the SIGBUS. Kernel logs for those windows were not retrievable without elevated access, so this stays unproven. The supervisor's silent exit is **unexplained**.

## Change (opt-in, reversible; commits `5f8ef6d`, `fd6654f`)

`scripts/demo/demo-service.sh` in the repository (the pinned instructor copy is **unchanged**) gains:

- `ADHYAY_DEMO_VENV=<dir on the internal disk>`: the Python environment is created there (`uv sync --frozen`, offline) and used for every command. The repository, database, PDFs and Auth Emulator data stay where they are.
- `ADHYAY_DEMO_KEEP_AWAKE=1`: `caffeinate -i -w <supervisor>` prevents idle sleep only while the supervisor runs, and ends with it. **No LaunchAgent is installed.**
- `status` prints the Python environment in use.

## Rehearsal on an isolated stack

Setup: API 8036, Auth 9219, the disposable `adhyay_qa01r1_demo`, the environment at `~/Library/Application Support/Adhyay/venvs/e03-rehearsal`, keep-awake on.

| Check | Result |
|---|---|
| `scripts/demo/rehearse-demo-service.sh`, run twice (after each launcher change) | **21/21 both times.** It covers cold start; repeated and concurrent starts; `kill -9` recovery by the supervisor with the same account and unchanged data; a hung API replaced; recovery with the emulator kept; stale PID records; ports held by other apps; a missing PDF; PostgreSQL unavailable; stop and start with accounts preserved; closing the terminal |
| Where native code is mapped from | Rehearsal API: **0** native libraries from the external SSD, 82 from the internal environment. The instructor API today: 82 from the external SSD |
| Keep-awake lifetime | `caffeinate -i -w <supervisor>` present while running; gone after `stop` |
| Instructor demo during all of this | Untouched; `/ready` remained ready |

## Migration procedure for the instructor demo (needs your authorisation)

All steps are reversible. Accounts, progress, the database and the PDFs do not move.

1. **Before.** Run `CHECK_ADHYAY_DEMO.command`. Note the database row counts and the APK checksum from `PINNED-DEMO-MANIFEST.json`.
2. **Update the launcher only.** Replace `runtime/scripts/demo/demo-service.sh` with the version from this branch, after keeping a copy as `demo-service.sh.before-e03`. The application source stays pinned.
3. **Stop gracefully** with `STOP_ADHYAY_DEMO.command`. The Auth Emulator exports its accounts on a graceful stop.
4. **Start on the internal disk.** Add two lines to `START_ADHYAY_DEMO.command`, before the `demo-service.sh` line:

   ```sh
   export ADHYAY_DEMO_VENV="$HOME/Library/Application Support/Adhyay/venvs/instructor"
   export ADHYAY_DEMO_KEEP_AWAKE=1
   ```

   Then run it. The first start creates the environment offline in about a minute.
5. **Check.**
   - `CHECK_ADHYAY_DEMO.command` shows "Python environment: …/Application Support/…" and the API ready.
   - The same demo account signs in.
   - The row counts are unchanged.
   - `vmmap <api pid> | grep -c '/Volumes/.*\.so'` gives 0.
6. **Roll back.**
   1. `STOP_ADHYAY_DEMO.command`.
   2. Remove the two `export` lines.
   3. Restore `demo-service.sh.before-e03`.
   4. Start.

   The old `runtime/.venv` is never deleted.

**During the demonstration**, keep the lid open and power connected. Keep-awake prevents idle sleep only.

## Final release: migration done, and new evidence (4 Dec 2026)

**Migration (approved).** Done as a smaller variant of the procedure above.

- **Change:** only `START_ADHYAY_DEMO.command` changed. It now sets `UV_PROJECT_ENVIRONMENT` to the internal disk and starts `caffeinate -i -w <supervisor>`. The pinned launcher is **unchanged**.
- **Rehearsal first:** done on a copy of the pinned runtime with a fresh database and separate ports:
  - start;
  - 0 native libraries from the SSD;
  - `kill -9` recovery in 7 s;
  - keep-awake ends at stop;
  - account kept across stop and start.
- **Rollback checkpoint:** a private, owner-only folder under `~/Library/Application Support/Adhyay/checkpoints/` holding the previous command files, a `pg_dump` of the instructor database, row counts, the account count and the APK checksum. The instructor Auth Emulator held **0** accounts and the database had no learner rows at that time.
- **Verified on the instructor demo:**
  - API ready with 0 native libraries from the SSD and 82 from the internal environment;
  - database row counts identical to the checkpoint;
  - APK checksum unchanged;
  - `kill -9` on the API recovered in 6 s, still from the internal disk.
- **Note beside the demo:** `Adhyay-AI-Instructor-Demo/FINAL-RELEASE-RUNTIME-NOTE.md` records the change and the rollback.

**New evidence: the external SSD disconnects.** At about 12:00 the supervisor died again, silently, with the Mac awake. Afterwards:

- the running API's working directory (on the SSD) no longer resolved (`cwd|rtd info error: No such file or directory`);
- its log file stopped receiving lines;
- the SSD's `.fseventsd` history had been recreated from scratch at 12:02:29, which happens on mounting after an unclean disconnect.

The API itself kept serving, because its native code now comes from the internal disk. Its launcher, source tree, logs and PDFs still live on the SSD, and the supervisor (a bash script read from the SSD) did not survive. This strongly suggests the external USB SSD disconnects intermittently. That would also plausibly explain the earlier SIGBUS crashes and the 02:50 supervisor death. **It is still circumstantial, not proven**: kernel logs were not readable.

**Also observed.** Both supervisors that died were started from the assistant's own command shell, not from Terminal. The demo was therefore restarted through Terminal (`open -a Terminal START_ADHYAY_DEMO.command`), which is how you start it anyway.

**Recommendations for the demonstration (owner decisions):**

1. Start the demo by double-clicking `START_ADHYAY_DEMO.command`.
2. Keep the SSD cable firmly connected, directly to the Mac (no hub), with power connected.
3. If the API stops, double-click STOP, then START.
4. *(Not authorised; for your decision)* Copy the whole pinned runtime and its PDFs to the internal disk, for a demo that does not depend on the SSD at all. Space is sufficient (about 280 MB). This would need its own rehearsal and approval.
