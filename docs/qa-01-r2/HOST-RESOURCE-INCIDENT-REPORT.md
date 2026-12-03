# Host resource and process-termination incident report

**Host:** MacBook Pro, M3 Pro, 18 GB unified memory (`hw.memsize` 19,327,352,832 bytes), macOS (Darwin 27.2).

**Sources:**
- macOS crash reports (`~/Library/Logs/DiagnosticReports`);
- the unified log (`/usr/bin/log show`; zsh's built-in `log` shadows it);
- the demo manager's logs and the timestamped session command history.

## 1. State at the start of QA-01-R2 (3 Dec 2026)

| Resource | Value |
|---|---|
| Swap | 14,195 of 15,360 MB used (later 12,780 of 14,336 MB) |
| Memory free (`memory_pressure`) | 48% at the start, 38% during mutation testing |
| Disk | internal 36 GiB free (92% used); external `ssd(mac)2` 69 GiB free (86%); USB, APFS |
| Instructor services | API 17238 on 8016 and supervisor 17270, both running from `Instructor-Demo/runtime`; Auth Emulator 14205 on 9199 (hub 4411, logging 4511); simulator "Adhyay UI-06 Audit Phone" booted |
| Android | No emulator running; `adb devices` empty |
| Audit leftovers | Four stale R1 background watch loops (stopped). A 2-day-old orphaned `flutter_tester` (3 MB; not clearly this audit's, so left alone). |
| PostgreSQL | One connection to `adhyay_instructor_ui06r3` (the instructor API) |

Heavy work in R2 ran one item at a time. No R2 step stopped, restarted or reconfigured any instructor service.

## 2. What actually ended the API processes

R1 reported the 22:55 event as a mass kill. Crash reports show that the three uvicorn processes that ended unexpectedly **crashed**; no external kill was recorded for them:

| Crash report | PID | Process | Started | Ended | Termination |
|---|---|---|---|---|---|
| `python3.12-2026-12-02-164524.ips` | 21601 | original instructor API (development checkout) | 12:13:42 | **16:45:23** | **SIGBUS, EXC_BAD_ACCESS, KERN_MEMORY_ERROR** |
| `python3.12-2026-12-02-225431.ips` | 56321 | R1 rehearsal API | 18:07:19 | **22:54:31** | same |
| `python3.12-2026-12-02-225553.ips` | 61387 | instructor API (pinned runtime; started from a Terminal window at 16:47:57) | 16:47:57 | **22:55:53** | same |
| `qemu-system-aarch64-2026-12-02-192358.ips` | 34020 | an R1 Android emulator launched from the audit session at 19:08 (port 5590), **not** the instructor's | 19:08:11 | **19:23:48** | SIGABRT: `abort()` from the emulator's gRPC callback (`std::__throw_bad_function_call`) |

**The fault is identical in all three API crashes.** Each fails 112,432 bytes into a 224 KB executable, copy-on-write, **file-backed** mapping. The faulting frame belongs to an image the crash reporter could not name (image 53: no path or UUID), called from `PyObject_GetAttr`.

A KERN_MEMORY_ERROR on a file-backed code page means the kernel could not provide that page when it was needed. The same page, crashing in three separate processes over six hours, points to one specific page of one file that intermittently could not be read back.

**Evidence for and against each candidate cause:**

| Candidate | Evidence |
|---|---|
| The backing file changed | **Against:** no `.so` or `.dylib` in any of the three venvs was modified on 2 Dec (mtime scan). |
| External-disk I/O failure | **Possible, not shown.** All three venvs are on the USB SSD `ssd(mac)2`. No kernel disk, APFS or USB error was logged in 16:44:30–16:45:30 or 22:54–22:56. The Node Auth Emulators, whose binaries are on the internal disk, survived every event. |
| Memory pressure forcing code pages to be re-read | **Possible, not shown.** Swap was 15,293 of 16,384 MB at 22:56. From 22:46, launchd jetsammed idle system daemons with `JETSAM_REASON_MEMORY_IDLE_EXIT`, a pressure signal. Pressure alone should not make a valid file page unreadable, however. |
| The process tree was killed when a terminal closed (QA-01's original hypothesis) | **Against, for the APIs:** they ended by an in-process SIGBUS, not by an external signal. |

**Cause: not proven.** The evidence establishes the mechanism (a SIGBUS on one file-backed code page), not the root cause.

## 3. The other processes R1 reported lost

| Process | Evidence | Conclusion |
|---|---|---|
| Instructor supervisor 14373 (from 17:31) | Its log has one line ("supervisor started", 17:31:20) and no recovery attempt. It checks every 5 s, so it died **before** the API at 22:55:53 or within 5 s of it. No crash report exists (a bash process killed by a signal leaves none). | Time and cause unknown. R1's "killed at 22:55" is not established. |
| R1 rehearsal supervisor | Same pattern | Unknown |
| Instructor Android emulator (qemu 21414, AVD `Adhyay_UI06_Audit`, port 5580) | No crash report. Last seen running at 19:07 local (process listing in the session record); found absent at 22:57. | Time and cause unknown |
| "AVD definition missing from disk" (R1) | **Wrong.** `Adhyay_UI06_Audit.ini` was never in `~/.android/avd`. It lives in a temporary AVD home created by the UI-06 session: `/private/tmp/adhyay-ui06.gf7Pz1oL/android-avd/` → `disposable.avd` (android-36 google_apis arm64, 2 GB RAM). That emulator was launched with `ANDROID_AVD_HOME` set (`/private/tmp/adhyay-ui06.gf7Pz1oL/android.zsh`). The AVD directory is intact. At R1 time (18:06) `~/.android/avd` already lacked it while 21414 was running. | Not deleted, not inaccessible: **located in a non-default, temporary AVD home.** **Risk:** macOS may clear `/private/tmp` on reboot, and stale locks (`hardware-qemu.ini.lock`, `multiinstance.lock`) remain from the dead process. |

## 4. Conclusions

1. The instructor API failures were native crashes (SIGBUS) of the Python process, on a file-backed code page, at the same offset each time. The demo manager's recovery design (restart the API only, keep the emulator) matches this failure mode. A supervisor under launchd would have restarted the API automatically. The shell supervisor had already gone.
2. Memory pressure and the external disk are both plausible contributors; **neither is proven.**
3. Every account and all data survived: the Auth Emulator and PostgreSQL were never affected.

## 5. Recommendations (owner decisions; none applied)

1. Before the session, close other heavy apps: Cursor, ChatGPT/Codex helpers, Brave, other simulators and emulators. Watch `sysctl vm.swapusage`.
2. Consider running the pinned demo runtime from the internal disk (36 GiB free), to remove the external USB SSD as a possible factor. This changes the package location, so the owner decides.
3. **Android device for the demo:** start the existing AVD with its own home, then follow the four `adb` commands in `DEMO-GUIDE.md`:
   - set `ANDROID_AVD_HOME=/private/tmp/adhyay-ui06.gf7Pz1oL/android-avd`, with `ANDROID_SDK_ROOT` and `ANDROID_HOME` at `/opt/homebrew/share/android-commandlinetools`;
   - run `emulator -avd Adhyay_UI06_Audit -port 5580 -no-snapshot -no-boot-anim -gpu swiftshader_indirect`;
   - or use the default-home `Pixel_3a_XL` (android-36).

   The guide's own commands are, verbatim:
   - `adb -s ANDROID_EMULATOR reverse tcp:8016 tcp:8016`
   - `adb -s ANDROID_EMULATOR reverse tcp:9199 tcp:9199`
   - `adb -s ANDROID_EMULATOR install -r builds/Adhyay-demo-debug.apk`
   - `adb -s ANDROID_EMULATOR shell am start -n bd.adhyay.adhyay/.MainActivity`

   Copy the AVD out of `/private/tmp` (or recreate it) before a reboot. R2 did not launch, delete, move or modify any AVD.
