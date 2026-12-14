# Flagship: plan for 14–15 December 2026

Showcase: **15 December 2026, 1:30 PM (Asia/Dhaka)**. This plan is written against
`feature/instructor-mandatory-completion` at **`a865178`** (also merged into `dev` at `d04811f`). It replaces the plan on
`flagship/h-local-teacher`, whose own AI Teacher is superseded by workstream H's `ADHYAY_TUTOR=local_llm`
(`services/api/generative_teacher.py`). Do not merge `flagship/h-local-teacher`.

## Rule for showcase day

The verified fallback is not touched: API on `:8303` with `ADHYAY_TUTOR=demo`, the `66adf53` release APK rehearsal,
branch `release/demo-2026-12-15` (`2aa1e12`). Everything below runs on another API port and database. If any step
fails, the showcase uses the fallback unchanged.

**Recommendation:** keep the showcase on the demo tutor and present the local AI Teacher as measured work
(`eval/GENERATIVE-BENCH.md`). On the NCTB sample, 2B exceeded the 45 s turn budget on 4 of 46 turns and 9B on 20 of 46,
with other work running; the release APK waits only 40 s.

## Where things stand at `a865178`

| Item | State | Evidence |
|---|---|---|
| Local AI Teacher, `ADHYAY_TUTOR=local_llm`, `qwen3.5:2b` chosen | Merged, benchmarked on the Mac | `H-NOTES.md`, `eval/GENERATIVE-BENCH.md` |
| Scanned maths read, confirmed and solved | Merged (workstream A rounds 3–4, `1455256`) | `A-NOTES.md` |
| App retry fix and app-wide offline banner | Merged (`a690b2b`) | `G-NOTES.md` items now done |
| Generated practice | Merged, NCTB generation **off** behind `ADHYAY_GENERATED_PRACTICE`; 120-item human review sample waits | `E-NOTES.md`, `E-REVIEW-SAMPLE.csv` |
| Paired 231-question run on the new code | **Needs a local run** (step 3) | Only the old-code baseline exists |
| Unseen evaluation set | **Not started** | Needs questions written by someone who has not seen the 231 |
| Two link-only books, local answers labelled live, eval grouping | **On `flagship/h-followups`, not merged** | See below |

## `flagship/h-followups` (4 commits on top of `a865178`)

1. `fix(sources)`: a book PDF with inert form fields is accepted; a form that can act (scripts, submit actions, XFA,
   calculation order) is still refused. This is what kept Class 6 Sanskrit and 9–10 History & World Civilization
   link-only. Tested: `test_pdf_forms.py`, 7 passed (1 fails on the old rule).
2. `feat(eval)` and 3. `feat(eval)`: the 231-question harness records who produced each answer
   (`local:qwen3.5:2b`, `deterministic_demo`), its `answer_kind` and its claim support, and summarises them in one table.
4. `fix(tutor)`: a `local_llm` answer has `Usage.provider = "local"`, but the stream status and the app's `notLive` only
   treated `openai` as live, so a generated answer on the demonstration book showed the **Demo answer** badge.
   Tested: `test_live_label.py`; the backend suites that touch the label fail the same way before and after
   (all from a blocked tokenizer download in the cloud, not the code). **Flutter not run.**

Cloud-tested: `test_generative_teacher.py`, `test_pdf_forms.py`, `test_contract.py`, `test_flagship_reasoning.py`,
`test_slice.py`: 290 passed.

## Steps on the Mac (in order; stop at the first failure)

### 1. Bring the follow-ups in (optional, 2 min)

```sh
cd adhyay && git fetch origin
git switch feature/instructor-mandatory-completion && git status --short   # must be clean
git merge --no-ff origin/flagship/h-followups
```

### 2. Regression

```sh
uv run pytest -q
uv run ruff check services contracts scripts
cd apps/mobile && flutter analyze && flutter test && cd -
```

Pass: no new failures against `a865178`.

### 3. Paired 231-question run on the new code

Mac otherwise quiet. Two dev APIs on the new code against `adhyay_flagship`: `:8304` with `ADHYAY_TUTOR=demo`, and
`:8305` with `ADHYAY_TUTOR=local_llm` (`ADHYAY_LOCAL_LLM_MODEL=qwen3.5:2b`), started as in `H-NOTES.md` (Resume).

```sh
flagship-coord/heavy.sh 3600 python -m scripts.eval.flagship.run --api http://127.0.0.1:8304 \
  --split heldout --out docs/v2/flagship/eval/flagship-heldout-demo
flagship-coord/heavy.sh 3600 python -m scripts.eval.flagship.run --api http://127.0.0.1:8305 \
  --split heldout --out docs/v2/flagship/eval/flagship-heldout-local
```

Compare both with `eval/BASELINE.md` and commit them as one checkpoint. The demo run shows what the reasoning work
(references, maths, scope) changed; the local run adds what generation changes on top.

### 4. Optimised APK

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

`-PadhyayTestSigning=true` gives a debug-signed TEST build, like `66adf53`; `scripts/release/build-academic-demo.sh`
uses the team key. Keep `build/symbols`. The new APK replaces the rehearsal APK on the device only after the D-01 journey
passes with it (`d01/DEMO-RUNBOOK.md` §3).

If the local AI Teacher is shown live after all: run it on its own API with `ADHYAY_TUTOR_TURN_TIMEOUT_SECONDS` of 35 or
less and `ADHYAY_LOCAL_LLM_TIMEOUT_SECONDS` of 20, so a turn ends before the APK's 40 s wait, and expect some answers
to fall back to the textbook's own words.

### 5. The two link-only books (after the showcase)

Check each PDF locally, never in a hosted service:

```sh
uv run python -c "import sys; from services.api.sources import check_book_pdf; print(check_book_pdf(open(sys.argv[1],'rb').read()))" PATH/TO/BOOK.pdf
```

If it passes, re-run the N-01 library import that refused them (`docs/v2/PROGRESS-CHECKPOINT.md`, N-01B), export with
`scripts/n01_library_chunks.py`, and index with `services.ingestion.corpus_index` (it skips stored points, so the
existing 65,116 embeddings are reused). Use `adhyay_flagship`, never `adhyay_d03_demo_test`. Finish with `--verify`.

## Decisions only the owner can make

1. Demo tutor or local AI Teacher on stage (recommended: demo tutor).
2. Generated practice: finish the 120-item review before turning NCTB generation on.
3. Merge `flagship/h-followups`, and import the two books after the showcase.
