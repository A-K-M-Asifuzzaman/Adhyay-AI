# 15 December demonstration runbook (D-01)

One backend serves the whole student journey:
- the 160 NCTB textbooks and the AI Teacher on them;
- practice, results and progress on the self-authored demonstration book.

NCTB books have no practice questions yet, and none are invented. The app says so when asked.

## 1. Before the demo (once)

```sh
scripts/ops/check_services.sh                 # all ok: SSD, PostgreSQL, models, Docker, Qdrant 65,116 / 65,648
scripts/ops/create_demo_database.sh           # adhyay_d01_combined_test; refuses to touch an existing one
```

## 2. Start the demo API (port 8303)

The Auth Emulator must already run on `:9099` (`scripts/ops/start_integration_stack.sh` starts it if it is down). Then start the API with the library settings from that script, with two changes: `ADHYAY_DATABASE_URL=postgresql+psycopg:///adhyay_d01_combined_test` and `--port 8303`.

**Warm it before going on stage.** The first answer after a start loads the models and took 13.7–15.1 s, against a 15 s turn timeout. Run the journey check once:

```sh
python -m scripts.eval.d01_journey --api http://127.0.0.1:8303 --database adhyay_d01_combined_test --out /tmp/journey.json
```

It must pass 15/15. Then ask one question in the app.

## 3. Build and run the app

```sh
cd apps/mobile
flutter run -d <device> --dart-define=ADHYAY_BUILD=academic-demo --dart-define=ADHYAY_DATA_SOURCE=api \
  --dart-define=ADHYAY_API_BASE_URL=http://127.0.0.1:8303 --dart-define=ADHYAY_AUTH_EMULATOR=127.0.0.1:9099 \
  --dart-define=ADHYAY_FIREBASE_PROJECT_ID=demo-adhyay-local --dart-define=ADHYAY_EDITION_ID=demo-original-2026
```

- **iOS Simulator:** iOS 26.5 simulators are installed.
- **Android:**
  - The AVD is `adhyay_demo_api36` (API 36, arm64).
  - Boot it, then run `adb reverse tcp:8303 tcp:8303 && adb reverse tcp:9099 tcp:9099`.
  - Close the iOS Simulator first; running both exhausts memory on this Mac.
  - `sdkmanager` and `avdmanager` need `JAVA_HOME=/opt/homebrew/opt/openjdk@17`.
- **Internet:** adding an NCTB book downloads its official PDF from NCTB. For an offline demo, add the book before going on stage.

## 4. The journey

1. Sign in.
2. Learn → official NCTB books → Class 7 English → *Science* → Add.
3. Choose the NCTB edition, then the book and a chapter.
4. AI Teacher: "What is global warming?" Open a citation and check the quote is on the page.
5. Show a mode:
   - Guide Me: hints first, the answer only on "Show me the answer".
   - Test Me: a question first, the answer after the learner replies.
6. History: rename or reopen the conversation, and rate the answer.
7. Practice, on the demonstration book (labelled): answer, submit, results (Correct / Incorrect / Not answered).
8. Progress: the reading and the practice score.

## 5. Say it accurately

- **AI Teacher answers on NCTB books** are textbook sentences selected and checked against the page ("The textbook's own words"). No large language model generates them.
- **Answers on the demonstration book** carry a Demonstration badge.
- **Practice questions** are written for the demonstration book. NCTB question banks are not built yet.
- **AppLink:** provider-blocked. No SMS or USSD is delivered.
- **Performance:** once warm, a single learner's answer took about 2 s on an idle machine. The 20-learner p95 (8.3 s sustained) is above the 6 s target.
- **CI:** GitHub Actions is blocked by billing. Every result here is a local run.
