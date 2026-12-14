# Flagship: plan for 14–15 December 2026

Showcase: **15 December 2026, 1:30 PM (Asia/Dhaka)**. Branch with the new work: `flagship/h-local-teacher` (from `bf9dae0`).

## Rule for showcase day

The verified fallback is not touched: API on `:8303` with `ADHYAY_TUTOR=demo`, the `66adf53` release APK rehearsal,
branch `release/demo-2026-12-15` (`2aa1e12`). Everything below runs on a **second** API port and a **separate**
database. If any step below fails, the showcase uses the fallback unchanged.

## Status, honestly split

| Item | State | Evidence |
|---|---|---|
| Local Qwen3.5 9B/2B AI Teacher (`ADHYAY_TUTOR=local`), loopback only, verified claims, 2B fallback, excerpt fallback | Implemented and unit-tested in the cloud | `services/api/tests/test_local_tutor.py`, 33 passed (fake Ollama). **Not yet run against real Qwen.** |
| App shows local answers as live, not demo | Implemented | `models.dart` one-line change. **Flutter tests not run** (no Flutter in the cloud) |
| Eval records who produced each answer | Implemented | `scripts/eval/flagship/run.py`; rescoring the saved baseline works |
| Book PDFs with inert form fields accepted; forms that can act still refused | Implemented and unit-tested | `services/api/tests/test_pdf_forms.py`, 7 passed; with the old rule 1 fails |
| The 2 link-only books (Class 6 Sanskrit, 9–10 History & World Civilization) | **Ready, not applied** | Needs the local check in step 6 |
| Universal access, references, maths + SymPy, 7 visualisations, offline, 8,138 practice items | Done by earlier workstreams A–G | See `A-` … `G-NOTES.md`; not re-run by me |
| Paired 231-question run on the new code | **Needs local run** (step 4) | Only the old-code baseline exists |
| Unseen evaluation set | **Not started** | Needs questions written by someone who has not seen the 231 |
| Maths-specific scan recognition | **Proposed** | Today: Tesseract photo OCR only |

## Steps on the Mac (in order; stop at the first failure)

### 1. Bring the branch in (2 min)

```sh
cd adhyay   # repo root on the ssd(mac)2 volume
git fetch origin
git switch feature/instructor-mandatory-completion
git status --short          # must be clean; otherwise commit or stash first
git merge --no-ff origin/flagship/h-local-teacher
```

If your local branch has commits after `bf9dae0`, the merge may conflict only in files listed in `git diff --stat bf9dae0 origin/flagship/h-local-teacher`.

### 2. Backend tests (A1)

```sh
uv run pytest -q services/api/tests/test_local_tutor.py services/api/tests/test_pdf_forms.py
uv run pytest -q
uv run ruff check services contracts scripts
```

Pass: the first line all green; the full run no worse than before the merge (compare with `git stash`-free run on `bf9dae0` if anything fails).

### 3. Flutter (regression)

```sh
cd apps/mobile && flutter analyze && flutter test && cd -
```

Pass: no new analyzer issues; all tests pass.

### 4. Real model and paired evaluation (A2–A5 in `H-NOTES.md`)

Only with the Mac otherwise quiet. Run A2–A4 from `H-NOTES.md`, then the same 231 questions twice on the new code:

```sh
# demo tutor on the new code (separates reasoning gains from generation)
flagship-coord/heavy.sh 3600 python -m scripts.eval.flagship.run --api http://127.0.0.1:8304 \
  --split heldout --out docs/v2/flagship/eval/flagship-heldout-demo
# local Qwen tutor
flagship-coord/heavy.sh 3600 python -m scripts.eval.flagship.run --api http://127.0.0.1:8305 \
  --split heldout --out docs/v2/flagship/eval/flagship-heldout-local
```

(`heavy.sh` is the local helper from `eval/PROTOCOL.md`; it is not in the repo.) Commit both outputs as one checkpoint. Report the
numbers as they come out, next to `eval/BASELINE.md`; do not call the AI Teacher ready unless the local run has no
answers with unsupported shown claims and p95 latency stays under the app's 40 s wait.

### 5. Emulator check (A6)

The A6 steps in `H-NOTES.md`: one grounded answer, one abstention, then stop Ollama and confirm the app shows the
excerpt fallback, not an error.

### 6. The two link-only books (optional, after the showcase)

Check each PDF without opening its pages in any hosted service:

```sh
uv run python -c "import sys; from services.api.sources import check_book_pdf; print(check_book_pdf(open(sys.argv[1],'rb').read()))" PATH/TO/BOOK.pdf
```

If it passes, re-run the same N-01 library import that refused them (`docs/v2/PROGRESS-CHECKPOINT.md`, N-01B), export with
`scripts/n01_library_chunks.py`, then index with `services.ingestion.corpus_index` (it skips stored points, so the 65,116
existing embeddings are reused). Use the flagship database, never `adhyay_d03_demo_test` before the showcase. Finish with
`corpus_index --verify`.

### 7. Optimised APK

```sh
cd apps/mobile
flutter build apk --release --target-platform android-arm64 --obfuscate --split-debug-info=build/symbols \
  -PadhyayTestSigning=true \
  --dart-define=ADHYAY_BUILD=academic-demo --dart-define=ADHYAY_DATA_SOURCE=api \
  --dart-define=ADHYAY_API_BASE_URL=http://127.0.0.1:8303 --dart-define=ADHYAY_AUTH_EMULATOR=127.0.0.1:9099 \
  --dart-define=ADHYAY_FIREBASE_PROJECT_ID=demo-adhyay-local --dart-define=ADHYAY_EDITION_ID=demo-original-2026 \
  --dart-define=ADHYAY_TURN_TIMEOUT_SECONDS=40
cd - && scripts/release/verify-apk.sh apps/mobile/build/app/outputs/flutter-apk/app-release.apk academic-demo
```

`-PadhyayTestSigning=true` gives a debug-signed TEST build, as in the `66adf53` rehearsal; use
`scripts/release/build-academic-demo.sh` instead for the team key. Keep `build/symbols` with the APK. Compare its size
with the `66adf53` APK and record both in `BUILD-MANIFEST.md`. The new APK replaces the rehearsal APK on the device only
after the D-01 journey passes with it (`DEMO-RUNBOOK.md` §3).

## Decisions only the owner can make

1. Show the local AI Teacher live, or keep the showcase on the verified demo tutor and mention the local one.
2. Practice items: confirm the rights boundary and finish the 40-item review (`E-REVIEW-FORM.csv`) before calling them integrated.
3. App: the global `providerRetry` fix and showing `OfflineBanner` app-wide (G-NOTES).
4. Whether to import the two form-field books before or after the showcase (recommended: after).
