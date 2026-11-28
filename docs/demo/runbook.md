# University demo runbook (Phase B4)

**Duration:** about 10 minutes.

**Devices:**

- Android 16 emulator (or a phone over USB with `adb reverse`) for the main demo;
- iPad simulator for the tablet layout.

**Cost:** $0. No OpenAI call is possible in this configuration.

The earlier runbook, [`docs/demo/INSTRUCTOR-DEMO.md`](../demo/INSTRUCTOR-DEMO.md), remains valid for the two self-authored books. This runbook adds the full course journey and the B4 build.

## Say which kind of answer the audience is seeing

| What | Where it comes from | Label in the app | How to describe it |
|---|---|---|---|
| **Prepared demonstration answer** (everything in this demo) | The deterministic tutor quotes the retrieved passages word for word; no language model | "Demonstration" badge and "Prepared demonstration answer, not generated live" | "Retrieval and verification are real; the wording is quoted, not generated" |
| **Live OpenAI generation** | `gpt-5.4-mini` via the server, only with an approved spend cap | No prepared label; notes say "AI-generated wording" | **Not shown today.** No new paid calls are authorised |
| **Recorded live evaluation** | Phase B2, 2026-11-28: 30 real calls, $0.023668, 25/25 expected behaviours | Slides only | "Recorded evidence, not live": show `docs/rag/PHASE-B2-LIVE-EVALUATION.md` |

All book content is **self-authored demonstration material, not NCTB**, and every page says so.

## Setup (once, about 5 minutes before the demo)

**Preferred:** `scripts/demo/start-demo.sh` and `scripts/demo/stop-demo.sh` ([DEMO-KIT.md](DEMO-KIT.md) §1). The manual commands below do the same thing.

```sh
# Terminal 1: Auth Emulator
firebase emulators:start --only auth --project demo-adhyay-local --config firebase.json

# Terminal 2: API, fallback mode (no OpenAI). Use port 8000; 8001 if 8000 is busy
ADHYAY_ENV=development ADHYAY_DEMO_ENABLED=true ADHYAY_AUTH_MODE=firebase_emulator \
ADHYAY_FIREBASE_PROJECT_ID=demo-adhyay-local FIREBASE_AUTH_EMULATOR_HOST=127.0.0.1:9099 \
ADHYAY_DATABASE_URL=postgresql+psycopg:///adhyay_demo ADHYAY_BLOB_DIR="/Volumes/ssd(mac)2/Adhyay-Workspace/demo-blobs" \
ADHYAY_RETRIEVAL=hybrid ADHYAY_EMBEDDER=hash ADHYAY_TUTOR=demo ADHYAY_RETRIEVAL_K=2 \
uv run uvicorn services.api.app:create_app --factory --host 127.0.0.1 --port 8000

# Terminal 3: Android emulator plus the labelled demo APK
adb install -r /Volumes/ssd\(mac\)2/Adhyay-Workspace/apk-artifacts/adhyay-1.0.0+2-profile-DEMO-local-backend-debug-signed.apk
adb reverse tcp:8000 tcp:8000 && adb reverse tcp:9099 tcp:9099

# Free API rehearsal (expect 25/25 as expected)
uv run python -m services.ingestion.demo_rehearsal --database-url postgresql+psycopg:///adhyay_demo \
  --blob-dir "/Volumes/ssd(mac)2/Adhyay-Workspace/demo-blobs" --k 2
```

## Script (each step was verified on the Android emulator and the iPhone simulator; evidence in `docs/screenshots/`)

| # | Step | Do and say | Evidence screenshot |
|---|---|---|---|
| 1 | Startup and login | Launch, point out the development sign-in notice, then create an account. Show the error for a wrong password | `android/journey/01-sign-in.png` |
| 2 | Select a class | Class 6 → English (or Bangla) → subject | `02-choose-class.png` |
| 3 | Find a book | Library shows the book labelled **Demonstration (not NCTB)** | `03-catalogue.png` |
| 4 | Open a chapter | Chapter list with the woven progress knots | `features/01-learn-download.png` |
| 5 | Read the original PDF | Section text beside the original page; pinch to zoom | `04-reader.png` |
| 6 | Ask the AI Teacher | Ask "Describe the two changes of state." (Bangla book: questions 10–14 in `docs/demo/demo-questions.json`) | `05-answer.png` |
| 7 | Grounded answer | Show the [n] marks, "From N pages of the book", and the **Demonstration** label | `05-answer.png` |
| 8 | Open the cited page | Tap a source to see the **printed page label** (D-8 = PDF page 2), "quote matches this page exactly", and the highlighted span | `06-verified-source-pdf.png` |
| 9 | Unsupported question | Ask "Why is the sky blue?" | `08-unsupported.png` |
| 10 | Honest abstention | "Your book doesn't answer this": no sources, no guess | `08-unsupported.png` |
| 11 | Practice set | Practice → start set → answer the questions → submit | `features/03…06` |
| 12 | Server-graded results | Score as text and diamond tally, explanations with source pages. The answer key is never on the device | `features/07-result.png` |
| 13 | Progress | Continue reading, completed chapters, recent scores (counts, not mastery) | `features/08-progress.png` |
| 14 | Download a book | Learn → "Download for offline reading" | `features/02-downloaded.png` |
| 15 | Offline reading | **Stop the API (Ctrl-C in terminal 2)**, reopen the book and its original page | `features/11…13-offline-*.png` |
| 16 | Photo question | AI Teacher → camera icon → take or choose a photo. It is saved **on the device only**, labelled "awaiting AI image support"; **no AI reads photos yet** | `features/09-photo.png` |
| + | Tablet | iPad: the answer beside its sources | `ipad/` |
| + | Banglish | Bangla book, ask `rongdhonu kivabe toiri hoy?`. Then say the limitation: about half or more of valid Banglish questions are still refused | `docs/rag/PHASE-B3-R2-FINAL-REPORT.md` |

## If something fails

| Problem | Response |
|---|---|
| API down | Show steps 14–15 (offline reading works without it). Say it plainly |
| Emulator slow | Use the recorded screenshots, **described as recordings** |
| An answer is refused | Say so: the system refuses rather than guesses. Move on |
| Asked whether it is live AI | No. Prepared excerpts; show the recorded B2 evaluation for real generation |

## Not tested

- No physical Android phone or iPhone was used. Emulators and simulators only.
- A real camera capture: the simulator has no camera, so the iOS denied-permission path was verified instead.
