# V2 physical-device test package

This package is for the instructor or owner testing V2 on a real phone. It is **separate from the RC3 instructor demo**: do not start, stop or repoint `~/Adhyay-AI-Instructor-Demo`. V2 runs a disposable stack on ports 8000 and 9099 with its own database.

## 1. Start the V2 stack (Mac)
```sh
export PGHOST="$HOME/Library/Application Support/Adhyay/v2-f02" PGPORT=55480   # the V2 cluster
ADHYAY_DEMO_DB=adhyay_v2_journey \
ADHYAY_DEMO_BLOBS="$HOME/Library/Application Support/Adhyay/v2-f02/journey-blobs" \
  scripts/demo/start-demo.sh            # Auth Emulator :9099 + API :8000, no paid provider
scripts/demo/stop-demo.sh               # afterwards; stops only what it started
```

## 2. Install on the phone
- **Android (USB):**
  1. Enable USB debugging.
  2. Forward the ports:
     ```sh
     adb reverse tcp:8000 tcp:8000 && adb reverse tcp:9099 tcp:9099
     ```
  3. In `apps/mobile`, build and install:
     ```sh
     flutter run --release --dart-define=ADHYAY_DATA_SOURCE=api \
       --dart-define=ADHYAY_AUTH_EMULATOR=127.0.0.1:9099 --dart-define=ADHYAY_EDITION_ID=demo-original-2026
     ```
- **iPhone:**
  1. Open `apps/mobile/ios/Runner.xcworkspace`.
  2. Set your Apple ID team for signing.
  3. Run on the phone with the same `--dart-define` values.

  **Limitation:** the emulator-auth stack accepts loopback connections only, so an iPhone cannot reach it over Wi-Fi without a changed (non-emulator) auth configuration. Test the iPhone in the simulator, or with a Firebase test project; that is the owner's decision.

## 3. Checklist (record pass, fail or notes per item)
| # | Area | Steps | Expect |
|---|---|---|---|
| 1 | Account | Create an account, choose Class 6 English, open a book | Book opens; Learn shows the official-NCTB link |
| 2 | Official books | Learn → "Your class's official textbooks on nctb.gov.bd" → tap a title | The browser opens the NCTB page; nothing is downloaded into Adhyay |
| 3 | AI Teacher | Ask a factual question, then a follow-up, in Bangla, English and Banglish | Cited answer or honest "not found"; sources open the page |
| 4 | Misconception | Ask "Why does sound travel faster in air than in solids?" | "Your book says otherwise", with the page |
| 5 | Maths | Ask "2/3 + 1/6"; open the calculator icon | The solver offers step-by-step work (answer 5/6) |
| 6 | **Voice: Bangla** | Mic → বাংলা → speak a question | Permission prompts; transcript appears **and can be edited**; "Use this question" fills the box. Record whether Bangla works offline or needs online recognition |
| 7 | **Voice: English** | As 6, in English | As 6 |
| 8 | Voice: cancel and background | Start dictation, press Home, return | Recording has stopped; no audio continues |
| 9 | **Read aloud** | On an answer, "Read aloud", then "Slower" | The phone voice reads it. Record whether a Bangla voice exists |
| 10 | **Photo** | Photograph a printed question (Bangla and English), then Read | Editable text; Solve or Ask works. Try handwriting, dim light and a tilted photo, and note the quality |
| 11 | Practice | Start practice; also try "For me", "Weak topics", "My mistakes" and the timed test | Graded on the server; reasons shown for adaptive sets |
| 12 | My learning | Practice → My learning | Accuracy and mastery from your answers; "not enough answers" separate |
| 13 | Plan | Make a plan; mark done, skip and move one | The plan updates; minutes that didn't fit are shown |
| 14 | Flashcards | Make cards from mistakes; review with Again/Good | The next due time changes with the rating |
| 15 | Notes | Save a passage from a page; write, search and delete a note | A passage that is not on the page is refused |
| 16 | Two learners | Sign out; a second account sees none of the first one's data | Isolation |
| 17 | Light/dark, large text | System dark mode; font size at maximum | No clipped or overlapping text |

## 4. Already verified without a phone
- **Simulator and emulator journeys** (`learning_loop_journey_test.dart`) on an iPhone 17 simulator (iOS 26.5) and an Android 16 emulator. Screenshots are in `ios/` and `android/`.
- **System permission prompts:** both platforms show the microphone/speech prompt with Adhyay's text.
- **Not verified:** speech recognition, TTS voices, camera capture and real-network behaviour. Simulators have none of these.
