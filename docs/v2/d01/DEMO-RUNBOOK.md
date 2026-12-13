# 15 December demonstration runbook

One backend on the presentation Mac serves the whole student journey:
- the 160 NCTB textbooks, with the AI Teacher answering from them;
- practice, results and progress on the self-authored **demonstration book**.

NCTB chapters have no practice questions. The D-02 pilot is **disabled** for the presentation because no third-party AI grant is recorded (`docs/v2/d02/NCTB-PRACTICE-PILOT.md`). The app shows a calm "No practice questions for this chapter yet". Nothing is invented.

## 1. Before the demo (once)

```sh
scripts/ops/check_services.sh                                # all ok: SSD, PostgreSQL, models, Docker, Qdrant
# Already provisioned on the presentation Mac. Do not recreate.
# scripts/ops/create_demo_database.sh adhyay_d03_demo_test     # no PILOT_DIR; refuses an existing database
```

## 2. Start the services (presentation day)

**Required services:**
- PostgreSQL (`v2-f02`, socket only);
- Docker with Qdrant on `127.0.0.1:6333` and `:6334`;
- the Firebase Auth Emulator on `127.0.0.1:9099` (`scripts/ops/start_integration_stack.sh` starts it if it is down);
- **one** demo API on `127.0.0.1:8303`.

Check /ready first. Reuse the healthy 8303 API. Leave existing services alone and avoid starting duplicate model processes.

```sh
export PGHOST="$HOME/Library/Application Support/Adhyay/v2-f02" PGPORT=55480
M="$HOME/Library/Application Support/Adhyay/models"
env ADHYAY_ENV=development ADHYAY_DEMO_ENABLED=true ADHYAY_LEARNING_ROUTES=true \
  ADHYAY_AUTH_MODE=firebase_emulator ADHYAY_FIREBASE_PROJECT_ID=demo-adhyay-local \
  FIREBASE_AUTH_EMULATOR_HOST=127.0.0.1:9099 ADHYAY_TUTOR=demo ADHYAY_TUTOR_TURN_TIMEOUT_SECONDS=30 \
  ADHYAY_DATABASE_URL=postgresql+psycopg:///adhyay_d03_demo_test \
  ADHYAY_BLOB_DIR="/Volumes/ssd(mac)2/Adhyay-Workspace/n01-library/blobs" \
  ADHYAY_RETRIEVAL=multilingual ADHYAY_CORPUS_QDRANT_URL=http://127.0.0.1:6333 \
  ADHYAY_LOCAL_EMBEDDING_SNAPSHOT="$M/Qwen--Qwen3-Embedding-0.6B/97b0c614be4d77ee51c0cef4e5f07c00f9eb65b3" \
  ADHYAY_LOCAL_RERANKER_SNAPSHOT="$HOME/.cache/huggingface/hub/models--BAAI--bge-reranker-v2-m3/snapshots/953dc6f6f85a1b2dbfca4c34a2796e7dde08d41e" \
  ADHYAY_LOCAL_ENTAILMENT_SNAPSHOT="$M/MoritzLaurer--mDeBERTa-v3-base-xnli-multilingual-nli-2mil7/b5113eb38ab63efdd7f280f8c144ea8b13f978ce" \
  "$HOME/Library/Application Support/Adhyay/venvs/v2-f02-ml/bin/uvicorn" services.api.app:create_app \
  --factory --host 127.0.0.1 --port 8303
```

**Timeouts:**
- `ADHYAY_TUTOR_TURN_TIMEOUT_SECONDS=30` gives the server 30 s per AI Teacher turn. The default is 15 s and the allowed range is 5–45.
- The app waits 40 s for the turn (`ADHYAY_TURN_TIMEOUT_SECONDS=40`, built into the demo APK). That is longer than the 30 s budget plus up to 6 s of admission queueing, so the server's retryable 504 normally arrives first. If the app gives up first, Try again replays the stored answer or asks again, and nothing is duplicated.

## 3. Warm-up (10 minutes before)

1. **Wait for `/ready`:** `curl -s http://127.0.0.1:8303/ready` must say `"ready"`. The API loads and warms its models before it reports ready: about 20 s on a quiet Mac, up to about 60 s while the emulator starts.
2. **Run the checks:** `python -m scripts.eval.d01_journey --api http://127.0.0.1:8303 --database adhyay_d03_demo_test --out /tmp/journey.json` must pass. Then `scripts/ops/check_services.sh`.
3. **Prepare the device:** boot the emulator or connect the phone (section 4), open the app, sign in, and **ask one question on the book you will show.** The first answer of a session took 5–14 s in rehearsal. Later ones took 0.04–3 s, with one 5.8 s and one 9.1 s outlier.
4. **Quieten the Mac:** close builds, test runs, browsers with heavy tabs and other emulators. Every 16–17 s answer seen so far happened while the Mac was busy.

## 4. Device

- **Recommended:** the Android emulator `adhyay_demo_api36` (`docs/v2/d02/ANDROID-SETUP.md`). On 14 Dec, a **debug** build at `ed95a40` passed the full journey on it.
- **Release APK on the emulator** (`66adf53`, debug-signed TEST build). See the [D-04 release rehearsal](../d04/RELEASE-REHEARSAL.md) for exact build evidence, scope and driver corrections.
- **Alternative:** the iOS 26.5 simulator (full journey passed on 14 Dec). Never run both at once:
  ```sh
  cd apps/mobile && flutter run -d <simulator> --dart-define=ADHYAY_BUILD=academic-demo \
    --dart-define=ADHYAY_DATA_SOURCE=api --dart-define=ADHYAY_API_BASE_URL=http://127.0.0.1:8303 \
    --dart-define=ADHYAY_AUTH_EMULATOR=127.0.0.1:9099 --dart-define=ADHYAY_FIREBASE_PROJECT_ID=demo-adhyay-local \
    --dart-define=ADHYAY_EDITION_ID=demo-original-2026 --dart-define=ADHYAY_TURN_TIMEOUT_SECONDS=40
  ```
- **Physical phone (Nothing Phone (3a) Pro):** USB and `adb reverse` only (ANDROID-SETUP.md section 4). It has not been tested on the physical phone yet.

**Network:** the app reaches `127.0.0.1:8303` (API) and `127.0.0.1:9099` (Auth Emulator) on the phone, which `adb reverse` tunnels to the Mac over USB or the emulator bridge. Nothing on the Mac is exposed to the network.

**APK:**
- release build: `Adhyay-Workspace/demo-evidence-2026-12-15/apk/` (see `BUILD-MANIFEST.md`);
- fallback: the D-02 debug APK in the same folder.

## 5. The journey

1. Launch and sign in (create a throwaway account on the Auth Emulator).
2. Profile → Guided study setup → Class 7, English → Finish. Home.
3. Learn → Choose class and subject → official NCTB textbooks → *Science* → Add (downloads from NCTB and checks the SHA-256; 46.9 s including polling in D-04, so allow at least a minute and add it before going on stage).
4. Open → NCTB edition → *Science* → Chapter Fourteen → Page 167 → Original page. Scroll through the page list. Open the PDF before class as the first render can require another network wait.
5. Use Ask about this section. Scroll to see all eight modes. Ask "What is global warming?" Open a citation and its page, then go back.
6. Guide me → “Why is the earth getting warmer?” → inspect the hint → Show me the answer.
7. New conversation → History → reopen the question.
8. Practice: the NCTB chapter shows "No practice questions for this chapter yet". Return to Learn. If it resumes the reader, go Back once and scroll to the top. Use Change class or subject, then Class 6, English, demo-original-2026 and Water changes (not NCTB), then start practice, answer, leave one blank, submit, and show the results (Correct / Incorrect / Not answered) with an explanation and its evidence.
9. Progress: the reading and the practice score.
10. After the live questions, sign out. A second account sees none of the first account's library, conversations or progress.

## 6. Say it accurately

- **AI Teacher answers on NCTB books:** textbook sentences, selected and checked against the page ("The textbook's own words"). No large language model writes them.
- **Practice:** uses questions written for the demonstration book. NCTB practice is not available. A pilot exists but is disabled until NCTB permission for third-party AI processing is recorded.
- **AppLink:** provider-blocked. No SMS or USSD is delivered.
- **Performance:**
  - one learner on a warm server: 0.2–2.5 s per answer;
  - the first answer of a session, under emulator load: 5–14 s;
  - 20 learners: p95 8.9 s, above the 6 s target (`docs/v2/d03/D03-PERFORMANCE.md`).
- **CI:** GitHub Actions is blocked by billing. Every result here is a local run.

## 7. Recovery

| Problem | Do |
|---|---|
| An answer times out ("Try again") | Tap Try again. The question is kept and the second attempt is normally fast. Check that nothing heavy runs on the Mac |
| The app can't reach the server | `curl -s http://127.0.0.1:8303/ready`, then `adb reverse --list` (it must show 8303 and 9099). Re-run the two `adb reverse` lines |
| Sign-in fails | The Auth Emulator on 9099 is down: start it with `scripts/ops/start_integration_stack.sh` |
| The NCTB download fails | No internet. Use a book added earlier, or the demonstration book |
| The API won't start | `scripts/ops/check_services.sh` and fix what it reports (Docker/Qdrant, PostgreSQL) |
| The release APK misbehaves | Install the fallback debug APK from the same folder |
