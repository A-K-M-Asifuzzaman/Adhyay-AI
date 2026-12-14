# Adhyay AI showcase handover

15 December 2026, Dhaka. Showcase at 1:30 PM. Claude Code owns independent review and release acceptance.

## Checkpoints and deliverables

- Branch `feature/instructor-mandatory-completion`. Recovered base `e63507d502aa0649342373f3e7c5977583923403`. All eight workstream tips were already integrated.
- App checkpoint `d8aa410eabe61366125ddad01493efce34d3aa28`. Backend checkpoint `f9ecc5e585ee42466c8272992b7d124b94c05016`, verified locally and pushed before this handover. The mobile tree is identical across the two.
- The Android candidate is at `~/Adhyay-Codex-Delivery/adhyay-flagship-arm64-release-TESTSIGNED-d8aa410.apk`. SHA-256 `c49b7ce3a2463383e948e8db981cbce4dcc1ee198c0e7b96f9c3a7e0a518625b`. ARM64 release mode, Android debug-signed, local test auth. Package `bd.adhyay.adhyay.academicdemo` and API port 8311. Signature, network policy and credential-string check passed.
- Review from `~/Adhyay-Codex-Delivery/Adhyay-AI`. The external SSD disconnected during the sprint. The original flagship checkout may still hold an overlapping uncommitted diff based on `e63507d`. Inspect it before any later merge. The old `Adhyay-AI-integration` has separate pre-existing changes.
- The protected APKs and manifest are at `~/Adhyay_AI_SHOWCASE_2026-12-15/01_APPLICATION_APK`. The primary `66adf53` and fallback `43bce71` use API 8303, which still reports ready.

## Implementation and evidence

- The local teacher generates citation-checked explanations in Explain, Explain simply, Step by step, Deep dive and Summarize. Guide and Test Me retain verified source-based hints and reveal rules. Known demonstration questions such as “What does evaporation do?” retrieve from their exact self-authored source blocks before calling the local model. The final targeted teacher and architecture run passed 24 tests. See `services/api/tutor.py`, `generative_teacher.py`, and the Flutter tutor screen.
- Typed and learner-confirmed problems use the deterministic math engine. Verified work can carry an interactive visualization and checked model explanation. Standalone Solve displays the same validated payload. Exact chapter numbers now use the book contents numbering and constrain page and exercise resolution. See `services/api/reference.py`, `visualization.py`, and `study_tools.py`.
- Chapter availability comes from the publishable practice bank and appears consistently in the online catalogue and offline pack. The app suppresses unavailable practice and refreshes learning analytics after grading. See `practice_bank.py`, `reader.py`, `practice_screen.dart`, and `core/progress/practice_repository.dart`.
- Flutter analysis passed. Focused widget suites passed 43 + 62 tests. The first full backend run passed 1,437 and exposed two integration regressions, both fixed and covered by follow-up runs of 278 and 145 tests. After bypassing the shared index for local-only books, the focused corpus, RAG and teacher suites passed 74 tests and the final corpus-only check passed 7. The historic held-out and unseen evaluations under `docs/v2/flagship/eval` predate these changes.
- The candidate ran on emulator-5582. The Solve screen completed a live request and displayed worked steps and the answer. An offline banner appeared during a backend restart, and the app reached the recovered backend afterwards. Final Android tutor, visualization interaction, practice and reconnect acceptance is still open. The earlier Android journeys in the showcase package cover the previous APK.
- Live HTTP checks verified a locally generated answer with one verified citation for “What does evaporation do?”, plus linear solving, factorisation and the linear follow-up. The printed-page probe resolved the requested page and confirmed typed input in English- and Bangla-version maths. Other live tutoring probes recorded timeouts and extractive fallbacks. Rehearse the chosen generative question on device before presenting it.
- OpenAI spend for this sprint was **$0**. Existing persistent spending gates and mock-transport tests cover live paid requests. The candidate uses local generation, embeddings, reranking and verification, with hosted inference and NCTB question generation disabled. The 8,138 restricted candidates remain unavailable to learners.
- Recovered the pinned BGE snapshot and all 160 approved PDF blobs to the internal drive with exact SHA-256 matches. Qdrant still reports 65,116 points. No re-embedding or revision writes were needed. All ten class and version catalogue views returned 200. Catalogue coverage and answer quality remain distinct.

## Start and verify

The installed Android candidate expects PostgreSQL `adhyay_flagship` via the local port 55480 socket, Qdrant 6333/6334, the Firebase Auth Emulator on 9099, and the recovered Ollama server on 11435. Check the API at `http://127.0.0.1:8311/ready`. On this Mac, start the API with `~/Adhyay-Codex-Delivery/start-candidate.zsh`. Its `ADHYAY_BLOB_DIR` defaults to the recovered cache. Keep API 8303 and its APKs available for fallback.

`qwen3.5:2b-q8_0` matches the previous evaluated model digest `0689d44085e0`. To restart its isolated service, use the following command in a separate terminal.

```sh
OLLAMA_HOST=127.0.0.1:11435 OLLAMA_MODELS="$HOME/Adhyay-Codex-Delivery/ollama-models" \
  OLLAMA_MAX_LOADED_MODELS=1 OLLAMA_NUM_PARALLEL=1 \
  /Applications/Ollama.app/Contents/Resources/ollama serve
```

```sh
adb reverse tcp:9099 tcp:9099
adb reverse tcp:8311 tcp:8311
adb install -r "$HOME/Adhyay-Codex-Delivery/adhyay-flagship-arm64-release-TESTSIGNED-d8aa410.apk"
```

To rebuild, run from `apps/mobile` with Android Studio's JBR and the Android SDK configured. Let Flutter resolve dependencies in release mode so the generated plugin registrant excludes the integration-test plugin.

```sh
flutter build apk --release --split-per-abi --target-platform android-arm64 \
  --android-project-arg adhyayTestSigning=true --dart-define=ADHYAY_BUILD=academic-demo \
  --dart-define=ADHYAY_DATA_SOURCE=api --dart-define=ADHYAY_API_BASE_URL=http://127.0.0.1:8311 \
  --dart-define=ADHYAY_AUTH_EMULATOR=127.0.0.1:9099 \
  --dart-define=ADHYAY_FIREBASE_PROJECT_ID=demo-adhyay-local \
  --dart-define=ADHYAY_EDITION_ID=demo-original-2026 --dart-define=ADHYAY_TURN_TIMEOUT_SECONDS=55
```

For focused checks, use the existing tests and a disposable PostgreSQL database.

```sh
python -m pytest -q services/api/tests/{test_architecture,test_offline_pack,test_flagship_reasoning,test_generative_teacher,test_runtime_budget,test_practice_authorization}.py
python -m scripts.ops.flagship_b_live --api http://127.0.0.1:8311 --owner-confirm
```

## Release acceptance

- Confirm a local generated answer and exact source citation on Android, an extractive fallback, and a contextual follow-up. Sample Bangla, English and Banglish. Check more than one class and curriculum version.
- For Class 9 English Mathematics, page 19 Q1(a), verify the page reference and compare any provisional reading to the official page before confirming. The earlier 2B run could not read the full expression. A verified solve on a learner-typed expression proves the fallback pathway only.
- Verify an interactive math visual, a server-graded demonstration practice attempt, refreshed My learning, tutor history, downloaded reading during disconnection, and recovery after restoring the 8311 reverse mapping.
- Keep Arabic/Pali re-OCR, exhaustive scanned exercise coverage, full human validation, offline generation and production signing out of the acceptance claim. The frozen unseen run's question file is still on the detached SSD.
