# Instructor demonstration reliability

## 1. What crashes the demo API: confirmed facts

**Four crash reports, one fault.** Each is from `~/Library/Logs/DiagnosticReports`:

| When | Process | Venv (all on the external USB SSD `ssd(mac)2`) |
|---|---|---|
| 2 Dec 16:45:23 | original instructor API (development checkout) | `Adhyay-AI-publish/.venv` |
| 2 Dec 22:54:31 | R1 rehearsal API | `Adhyay-AI-qa01-r1/.venv` |
| 2 Dec 22:55:53 | instructor API (pinned runtime) | `Adhyay-AI-Instructor-Demo/runtime/.venv` |
| **3 Dec 16:15:46** | instructor API 17238 (pinned runtime) | same |

**What every report shows:**
- `EXC_BAD_ACCESS`, **SIGBUS**, **KERN_MEMORY_ERROR**, raised by the process's own exception handler;
- the fault is 112,432 bytes into a 224 KB executable, file-backed mapping;
- the caller is `PyObject_GetAttr`.

**Which code faults (QA-01-R3).** In the instructor venv, the only file with a 224 KB (`0x38000`) executable `__TEXT` segment is `psycopg_binary/pq.cpython-312-darwin.so` (psycopg 3.3.6). `atos -o pq.cpython-312-darwin.so -l 0x0 0x1B730` gives **`__pyx_getprop_14psycopg_binary_2pq_6PGconn_socket + 0`**: the first instruction of the `PGconn.socket` property getter. The kernel could not supply that code page when it was next executed.

**What the crash file is not:**
- the file was not modified (mtime 14 Oct; no native file in any venv changed on 2–3 Dec);
- it was not a code-signing kill (that is reported as `CODESIGNING`, not `KERN_MEMORY_ERROR`);
- it was not an external kill (no signal sender; the process's own exception handler raised it).

**The supervisor died at the same time each time.** The bash supervisor (`demo-service.sh supervise`, also read from the external SSD) wrote no line and left no crash report on 2 Dec or on 3 Dec. It checks every 5 s; START at 16:15:58 found it gone. How it ended is **not known**.

**Correlation with memory pressure.** On 3 Dec the crash came while swap was at its maximum (15.5 of 16.4 GB), immediately after QA-01-R3 loaded a 2.7 GB local model, and with several desktop applications open. On 2 Dec, swap was 15.3 of 16 GB at 22:56.

## 2. Hypothesis: likely, not proven

Under extreme memory pressure, macOS evicts clean, file-backed code pages and reads them back from their file on the next use. When that read from the **external USB SSD** failed or timed out, the kernel reported KERN_MEMORY_ERROR. In support:
- every crashed venv is on that disk;
- the Node-based Auth Emulators, whose binaries are on the internal disk, have **never** died;
- long-lived processes, whose code pages are the most likely to have been evicted, are the ones that crash.

**Against, or not shown:**
- no kernel disk or USB error was logged;
- the crash cannot be reproduced on demand.

## 3. Mitigations

| Mitigation | Status |
|---|---|
| Recovery that keeps accounts: START reuses the running Auth Emulator and restarts only the API | Verified again on 3 Dec at 16:16: API 18051, supervisor 18082, emulator 14205 kept, `/ready` ok |
| Close other heavy applications before and during the demo; check `sysctl vm.swapusage` | Owner action. **Do not run local models during the demo.** |
| Run the pinned runtime's venv from the internal disk (36 GiB free) | **Recommended; owner decision.** It changes where the pinned package lives, so it was not done. |
| LaunchAgent so the supervisor itself is restarted | Template only (R1 `7fbdd6f`); needs owner approval. See §4 before installing. |

## 4. Launcher and supervisor verification

| Check | Code | Result |
|---|---|---|
| Pinned runtime identity (L04) | instructor package | 516/516 files byte-identical to `0af21ce`. Launcher = `6158b79`'s; it does **not** contain R3's STOP fix. Checksums match the manifest. |
| R1's 12 rehearsal scenarios: start, repeated and concurrent start, API kill and hang with authentication alive, same account afterwards, data and PDF hashes, stale PIDs, port conflicts, missing PDF, PostgreSQL down, stop/start with accounts kept, SIGHUP | `e02af87` (R2) and `e2f381e` (R3) | **21/21** on both (`docs/qa-01-r2/evidence/rehearsal-r2.txt`, `evidence/rehearsal-r3.txt`) |
| Learner progress written through the API survives an API kill and recovery | both | **PASS**: 2 learning events, progress identical afterwards |
| **STOP while a launchd-run supervisor is alive** | `e02af87` | **FAIL, reproduced twice:** the API was back within about 3 s |
| Same | **`e2f381e`** (fix `e2f381e`) | **PASS:** the API stayed stopped for 25 s. START afterwards brings the stack back, and a killed API is recovered again. |
| Real recovery of the instructor demo after the 3 Dec 16:15 crash | pinned runtime | START reused the Auth Emulator (accounts kept) and started API 18051 and supervisor 18082 from the pinned runtime. `/ready`: database ok, migrations current. |

**Pinned demo not updated.** The brief forbids deploying unverified remediation code into the pinned package.
- The R3 STOP fix matters only if the LaunchAgent is installed, which needs owner approval.
- **Before** installing it, copy R3's `scripts/demo/demo-service.sh` into `runtime/scripts/demo/` (copy to a temporary name, then `mv`, so the running supervisor is not disturbed).
- The shell-started supervisor works without it.
- No LaunchAgent was installed.
