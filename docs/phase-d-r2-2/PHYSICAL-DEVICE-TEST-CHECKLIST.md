# Physical-device test checklist (Phase D-R2.2)

**Status: every item is pending.** No physical Android or iOS device was used in Phase D-R2.2.

**What was done instead:**

| Kind | Evidence |
|---|---|
| Automated tests | widget, unit and live-backend tests |
| Native builds | Android debug APK and iOS simulator build, both succeeded |
| iOS Simulator run | the `offline/` folder carries the backup-exclusion attribute (`com.apple.metadata:com_apple_backup_excludeItem`) |

None of these is physical-device evidence. Record each result below with the device, OS version, app build and date.

**Setup:**
- a local API with the Firebase Auth Emulator (see `scripts/demo/start-demo.sh`);
- a disposable database;
- the self-authored demonstration book;
- grants changed with `services/ingestion/review.py` (or SQL on the disposable database).

**Expected exposure window** for content left open online: at most 5 minutes plus the request timeouts (about 5 min 23 s). It is immediate on navigation and on resume.

| # | Check | Steps | Expected | Android | iOS |
|---|---|---|---|---|---|
| 1 | Background / resume | Open a section. Background the app. Revoke the display grant. Resume. | The section is refused at once | pending | pending |
| 2 | Screen lock / unlock | Open a section. Lock the screen. Revoke. Unlock. | As 1 (resume) | pending | pending |
| 3 | App switcher | Open a section. Open the app switcher without leaving it. Revoke. Return. | The section is refused within the freshness window. Note whether the switcher snapshot shows content (a known limitation) | pending | pending |
| 4 | Freshness expiry | Open a section and an AI Teacher answer. Revoke. Leave the app open and untouched. | Both leave the screen within about 5 min 23 s (time it) | pending | pending |
| 5 | Airplane mode, external answer | Show an answer quoting an external (test-credited) book. Enable airplane mode. Wait past the interval. | The answer and its quotes are taken down | pending | pending |
| 6 | Airplane mode, downloaded book | Download the demo book. Enable airplane mode. Reopen it. | Readable offline, labelled as a downloaded copy | pending | pending |
| 7 | Wi-Fi to cellular | Read online. Switch networks mid-request. | No content shown without a server answer; no false withdrawal | pending | pending |
| 8 | Captive portal | Join a captive-portal network. Open a section. | An error, never a downloaded copy shown as permitted (the portal answers HTTP) | pending | pending |
| 9 | Withdrawal while reading | Read a downloaded book online. Revoke its offline copy only. | Removed at the next refresh; the files are gone from the app's container | pending | pending |
| 10 | Withdrawal during download | Start a download. Revoke during it. | No usable copy is published; no temporary files remain after a restart | pending | pending |
| 11 | Force-stop and restart | Force-stop during a download, and again during a withdrawal. Restart. | Nothing partial is readable; pending deletions finish on start | pending | pending |
| 12 | Storage exhaustion | Fill the device, then download. | "No space"; nothing published | pending | pending |
| 13 | Failed deletion | (If possible) make a file undeletable, then withdraw. | Not readable; deletion retried on start | pending | pending |
| 14 | Interrupted sign-out | Sign out while the app is killed mid-way (or with storage locked). Sign in again. | Old files deleted before anything is shown | pending | pending |
| 15 | Account switching | Account A downloads. Sign out. Account B signs in. | B sees nothing of A; A's folder is deleted | pending | pending |
| 16 | Backup and restore | Download a book. Back up (iCloud or computer; Android cloud backup or device transfer). Restore to a clean device. | No downloaded copy, PDF or rights record is restored | pending | pending |
