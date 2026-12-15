# Adhyay AI showcase control sheet

15 December 2026, Asia/Dhaka. Engineering freeze target is 1:10 PM. Showcase starts at 1:30 PM.

## Freeze decision

**Conditional GO.** The Mac backend is ready and the accepted APK is installed on the Nothing Phone (3a) Pro over USB. The verified live sequence uses the demo book, page-scoped official questions, typed maths and the demo practice bank. Budget roughly 30–35 seconds per official answer. The official latency targets were missed, and the USB link required one recovery. Keep the private recording ready.

| Journey | S02 acceptance evidence |
|---|---|
| A. Home and Curriculum | Passed on the phone. Signed in, selected Class 9 and the 2026 NCTB Mathematics edition in each version, and opened Real Numbers. Home and Learn reflected the selected book. The demo selection carried from Home and Learn into AI Teacher and the Changes of state practice set. |
| B. English AI Teacher | Passed on the phone. The evaporation explanation was generated and verified. Opened source D-7, then used Ask a follow-up. The same session returned a verified extract from D-7. |
| C. Official Bangla AI Teacher | Passed on the phone. The exact Bangla question returned a verified Bangla textbook extract, and the page 6 citation opened. The measured Mac API run also produced a generated and verified Bangla answer for this scope. |
| D. Official English AI Teacher | Passed on the phone. Page 2 returned the labelled textbook extract, with a verified page 2 source. Opened the citation from AI Teacher. |
| E. Mathematics | Passed on the phone. Typed `2x+3=11` and verified x = 4. Step back moved the balance from step 5 to step 4. Step forward restored step 5. |
| F. Practice | Passed on the phone. Started the demo bank, answered all six questions and submitted. The server graded 1 of 6. Verified feedback in the result and the attempt in Your practice and My learning. |
| G. Offline and reconnect | Passed on the phone. Downloaded English Mathematics, removed only the API reverse mapping and restarted the app. Real Numbers opened from the download with the offline banner. Restoring the mappings returned Learn to the online library. |

The [earlier emulator rehearsal](ANDROID-ACCEPTANCE.md) also exercised the app's curriculum, citations, balance controls, practice and offline/reconnect. Physical checks used the Nothing Phone (3a) Pro, model A059P, via USB. Both reverse mappings were verified. The installed base APK matched the accepted SHA-256, with versionCode 2002 and versionName 1.0.0-academic-demo. Installation preserved app data. The cable connection dropped during rehearsal and the app recovered after both mappings were reapplied.

## Candidate and recovery

- Functional checkout `showcase/s01-hardening` at `09a1ff60d9856aacc4873e9228c4838b7ac0fe47` before this control sheet. Last code commit `d8b1e672269b91dd20f953d7c6b4ef7f86f3488d`. PR #20 remains open into `dev`.
- The accepted ARM64 APK is `~/Adhyay-Codex-Delivery/adhyay-flagship-arm64-release-TESTSIGNED-d8aa410.apk`. It is the test-signed package `bd.adhyay.adhyay.academicdemo`. SHA-256 verified as `c49b7ce3a2463383e948e8db981cbce4dcc1ee198c0e7b96f9c3a7e0a518625b`.
- The Mac had 35 days of uptime, 43.4 GiB swap used and 53 GiB internal space available at 11:55 AM. The owner elected to continue without rebooting. Both external SSD mount paths were present. The three old Adhyay listeners on 8000, 8301 and 8303 were stopped before acceptance. At 12:42 PM the Mac showed 32.7 GiB swap used, 25% system-wide memory free and 62 GiB internal space available.
- PostgreSQL 55480 was ready and `adhyay_flagship` was at migration 0022. Qdrant was green, its optimizer was OK and the exact count was 65,116. Firebase 9099 contained all 200 saved accounts plus one existing account. The intended account signed in. The running service was retained to preserve its live state. Ollama 11435 served the exact evaluated Q8 digest `0689d44085e0`. API 8311 reported ready with CPU embedding. The demonstrated model was kept resident through 3:40 PM.
- The three original APK checksums matched the showcase manifest. The port-8303 fallback has its source, PDF store, BGE snapshot and `adhyay_d03_demo_test` at its expected migration 0021. Its runtime remains stopped. The fallback's performance was not measured in S02.

## Start or recover

The full order and exact database, Qdrant, Auth and Ollama commands are in [S01 handoff, sections 7–8](SHOWCASE-S01-HANDOFF.md#8-cold-start-in-this-order). Start only a missing service. Auth must import the saved export before any fallback launcher runs.

```sh
cd "$HOME/Adhyay-Codex-Delivery/Adhyay-AI"
firebase emulators:start --only auth --project demo-adhyay-local --config firebase.json \
  --import "$HOME/Adhyay-Codex-Delivery/auth-export-2026-12-15"

# In a separate terminal, after Auth, PostgreSQL, Qdrant and Ollama are ready
cd "$HOME/Adhyay-Codex-Delivery"
ADHYAY_LOCAL_EMBEDDING_DEVICE=cpu zsh start-candidate.zsh

# Readiness and the USB tunnel
curl -fsS http://127.0.0.1:8311/ready
ADB=/opt/homebrew/share/android-commandlinetools/platform-tools/adb
"$ADB" devices -l
"$ADB" reverse tcp:9099 tcp:9099
"$ADB" reverse tcp:8311 tcp:8311
"$ADB" reverse --list
```

For an API restart, find the listener with `lsof -nP -iTCP:8311 -sTCP:LISTEN` and confirm it is the Adhyay worker before sending `kill -TERM <pid>`. Then run the same CPU launcher. Keep Auth and the other data services running. Use the ADB commands above after the USB cable is unplugged or the phone restarts. If ADB says `unauthorized`, unlock the phone and tap **Allow** on the USB debugging prompt.

If using the physical phone over Wi-Fi, pair it from Android's Wireless debugging screen and run `adb connect PHONE_IP:DEBUG_PORT` on the Mac if discovery does not connect it automatically. The debugging port and pairing port are separate. Keep the pairing code out of logs and this document. Apply both reverse mappings on the resulting authorized transport. Keep the phone and Mac on the same network.

### Fallback order

1. First restart the same backend. The existing APK and authentication mappings work on the same port.
2. If S01 is the cause, stop API 8311 only. In `~/Adhyay-Codex-Delivery/Adhyay-AI`, run `git switch improve/phase-02-intelligence` and verify `git rev-parse HEAD` is `d8a115352fa3ca9923e9c4d3ab4eb3e6615b5f80`. Start the same launcher from its parent directory. The rollback needs no migration. Keep this APK and both reverse mappings. Switch back with `git switch showcase/s01-hardening` after the showcase.
3. If 8311 is unusable, stop it before starting 8303 to avoid duplicate model loads. Keep imported Auth on 9099, PostgreSQL and Qdrant. Run the existing `~/Adhyay_AI_SHOWCASE_2026-12-15/00_START_HERE/api.zsh` from `~/Adhyay_AI_SHOWCASE_2026-12-15/02_SOURCE_CODE_AND_SETUP/Adhyay-AI` and wait for `http://127.0.0.1:8303/ready`. Restore `adb reverse tcp:8303 tcp:8303` and `adb reverse tcp:9099 tcp:9099`. Install `adhyay-academic-demo-arm64-release-TESTSIGNED-66adf53.apk` from `01_APPLICATION_APK` with `adb install -r`. The older debug fallback `adhyay-debug-8303-FALLBACK-43bce71.apk` is there too. All use the same package. Keep app data on a reinstall.
4. The private rehearsal recording is at `~/Adhyay_AI_SHOWCASE_2026-12-15/09_BACKUP_DEMONSTRATION/Rehearsal-PRIVATE.mp4`. Introduce it explicitly as recorded rehearsal if used. Keep it local.

## Selected books and six-minute order

| Clock | Showcase |
|---|---|
| 0:00–0:45 | Open Home and Learn. Show Class 9 Mathematics in both versions and the Real Numbers chapter. Use the pre-added copies. |
| 0:45–1:50 | Class 6 *Changes of state*. Ask “What does evaporation do?” Open the source. Ask “Explain it more simply” in the same conversation. Read the on-screen answer label. |
| 1:50–3:25 | Class 9 Real Numbers. In the reader use **Ask about this page**, printed page 6 for “মূলদ সংখ্যা কাকে বলে?” and page 2 for “What is a rational number?”. Budget roughly 30–35 seconds per turn. Open the cited page. If a turn stalls, switch to the recorded example or keep the other official question for rehearsal. Both official answers on the phone were textbook extracts. |
| 3:25–4:10 | Standalone Solve. Enter `2x+3=11`, show `x = 4`, then use the balance step controls. |
| 4:10–5:30 | Return to the demonstration book and choose **Start practice**. Submit, show the server's grading and feedback, then open My learning and practice history. |
| 5:30–6:00 | Show the downloaded book and summarize local reading. Keep the phone connected during the live demo. Only use an offline/reconnect demonstration if it passed on this device. |

Avoid live PDF downloads, generated practice, scanned page 19 Q1(a), new models or concurrent audience requests. Explain a labelled textbook extract as an extract. The previous claim evaluation accepted 1 of 14 false items, so verification is a guard with measured limitations.

## Measured on the Mac

The cold run recycled API 8311 and unloaded Ollama before the request. The Mac itself remained up. The resident run used already-loaded services. Times are measured HTTP turn plus event read when an answer was returned. The model column is the local Ollama HTTP request, separate from retrieval. Verification time is not exposed independently.

| Run | End to end | Retrieval | Model call | Result |
|---|---:|---:|---:|---|
| Cold demo | 18.62 s | Exact verified source anchor | 17.18 s | 202, extractive, source D-7 opened |
| Cold API startup | 17.19 s | — | — | Ready |
| Resident demo | 5.22 s | Exact verified source anchor | 5.01 s | 202, generated and verified, source D-7 opened |
| Resident demo follow-up | 10.55 s | Previous cited context | 6.36 s | 202, extractive, source D-7 opened |
| Resident Bangla, chapter scope | 46.75 s | Unreported on timeout | 10.34 s | 504 |
| Resident English, chapter scope | 52.73 s | Unreported on timeout | 5.53 s | 504 |
| Resident English, printed page 2 | 29.08 s | 11.35 s | 5.30 s | 202, extractive, source page 2 opened |
| Resident Bangla, printed page 2 | 70 ms | 1 ms | No model call | 202, unsupported, no citation |
| Standalone maths | 36 ms first after restart, 106 and 7 ms resident | — | — | 200, x = 4 and a balance visualization payload |

For requests from the Nothing Phone, API processing took 4.74 s for demo evaporation, 10.36 s for the same-session follow-up, 33.50 s for Bangla page 6, and 33.02 s and 20.43 s for two English page 2 requests. Each turn returned 202 and a complete event with a verified source. The standalone solve request took 37.5 ms. These timings come from server request logs.

The two maths copies were pre-added from their SHA-256-matched local originals. Neither file was uploaded to a hosted service.

The one final page-scoped CPU sequence produced five consecutive 202/complete turns with verified citations and page HTTP 200s. The two official turns and retrieval still missed the 15 s and 5 s targets. The two exact-source demo turns and standalone maths fit the practical showcase budget. Chapter-wide official queries are excluded from the live run.

| Final CPU turn | End to end | Retrieval | Model call | Type |
|---|---:|---:|---:|---|
| Demo evaporation | 2.48 s | Exact source anchor | 2.39 s | Generated and verified, D-7 |
| Bangla Mathematics, printed page 6 | 33.61 s | 15.16 s | 8.18 s | Generated and verified in Bangla, page 6 |
| English Mathematics, printed page 2 | 29.50 s | 19.88 s | 5.62 s | Verified textbook extract, page 2 |
| Demo follow-up | 5.82 s | Previous cited context | 4.74 s | Verified textbook extract, D-7 |
| English Mathematics follow-up | 8.24 s | Previous cited context | 6.57 s | Verified textbook extract, page 2 |
| Standalone maths | 48 ms | — | — | Correct with balance visualization payload |

CPU remained selected. Swap was still about 33.6 GiB after duplicate APIs were removed, and the owner asked to leave the separate iOS simulator running. An MPS comparison was skipped under that memory load.

An authenticated API practice run submitted six demo-bank answers and scored 1 of 6. All six received feedback, and history, progress and analytics returned 200. The demo and English Mathematics offline packs returned 200. This checked the server artifacts before any device download or disconnection.

## Owner actions before the live run

- Keep the Nothing Phone unlocked and connected to the Mac by USB. If the cable disconnects, reconnect it and reapply both reverse mappings.
- Leave both ADB mappings in place. Use the pre-added books and the demo practice bank. Use the private recording if the phone connection fails.
- Keep offline/reconnect as a rehearsal check. During the showcase, leave the phone connected.

## Regression

Independent focused Python run passed 190 tests. Ruff passed on changed service files. Remote backend and mobile CI passed. The golden job has the recorded failure. The app diff from the APK source consists of comments. OpenAPI, verification thresholds and migrations are unchanged by S01. No rollback migration is required.
