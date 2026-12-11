# Final regression verification

**Scope.** Code verified at `0123453`. The only later code change, `7fbdd6f`, touches the demo shell script and a launchd template, and is covered by the rehearsal runs below, not by the suites. Everything ran locally under the CI workflow's own commands: no push was authorised, so GitHub Actions never ran (L05).

## Suites: before and after

| Suite | QA-01 audit (`f362a8c`) | QA-01-R1 | Inventory |
|---|---|---|---|
| Backend `pytest -q -rs` | 615 passed, 0 skipped | **671 passed, 0 skipped** | 0 removed, 56 added |
| Flutter `flutter test` | 669 passed, 4 skipped | **674 passed, 4 skipped** | 0 removed, 5 added. The 4 skips are the live tests, which need a backend. |
| Goldens (`--tags golden`) | 189 passed | **189 passed** | unchanged |
| Live Flutter tests (disposable stack, DB `adhyay_qa01r1_live`, marked) | not run in QA-01 | **4/4 passed** | negative control below |

**Backend checks** (all clean):
- `uv sync --locked`;
- `make check`;
- `uv lock --check`;
- OpenAPI contract unchanged.

**Mobile checks** (all clean):
- `flutter pub get --enforce-lockfile`;
- l10n generation unchanged;
- `dart format` (151 files);
- `flutter analyze`.

**Builds:** `flutter build apk --debug` and `flutter build ios --simulator --debug` both succeeded.

**Dependency advisories:** OSV batch query over 168 locked packages (uv and pub) found 0 advisories. certifi is 2026.10.23 and pytest is 9.0.3.

## Mutation testing

Details: `MUTATION-TEST-RESULTS.md`.

| Set | QA-01 | R1 |
|---|---|---|
| Original 39 (M01–M28, F01–F11) | 35/39 killed | **39/39 killed** |
| New R1 guards N01–N10 | — | 9/10 killed; N07 equivalent (explained) |

## RAG claim validation (M02)

| Set | Contradicted accepted | Insufficient accepted | Supported accepted |
|---|---|---|---|
| Held-out, legacy validator | 20/27 | 5/9 | 12/13 |
| **Held-out, new validator** | **0/27** | **0/9** | **11/13** |
| Dev, new validator | 0/34 | 0/11 | 17/17 |

The held-out set was frozen in `a77e8f4` before the rules were written. Its two false rejections, h20 (a synonym) and b17 (a Bangla spelling variant), are reported, not fixed against the held-out set. Latency is about 0.2 ms per claim.

## Database safety (L03)

- 16 tests cover sentinel databases, with the refusal checked before any connection.
- Running pytest with no test URL fails at collection.
- **Live negative control:** the rights test pointed at the unmarked `adhyay_qa01r1_demo` was refused before any statement. Grants were unchanged at 12/12.
- **The instructor database was never used as a target.**

## Demo service recovery (L09, L04)

- **Rehearsal (disposable stack):** 12 scenarios, 21/21 checks, in two consecutive runs. Evidence: `evidence/rehearsal-run{1,2}.txt`.
- **launchd mode, rehearsal stack:** the external supervisor recovered a SIGKILLed API (20430 → 28648).
- **Real recoveries of the instructor demo:**
  - 17:31: emulator restored, API adopted;
  - 22:56: after the mass kill, the surviving emulator was reused with accounts intact, and a new API and supervisor started from the pinned runtime.
- **Instructor state at the close of R1:**
  - API 17238 on 8016, `/ready` reporting database ok and migrations current;
  - supervisor 17270;
  - Auth Emulator 14205 on 9199;
  - iOS simulator "Adhyay UI-06 Audit Phone" booted.
- **Not available:** an Android emulator. It was lost at 22:55; see the owner actions in `DEMO-OPERATIONAL-RELIABILITY.md`.

## Native verification

| Check | iOS (iPhone 17 Simulator, isolated) | Android (disposable AVD, isolated) |
|---|---|---|
| L08 status bar, 13-step probe, before and after the fix | Reproduced before; correct after | Reproduced before; correct after |
| H4 question field above the keyboard | Visible | Inconclusive (system stylus sheet) |
| Authenticated full journey (`aurora_motion_journey`) | **Partial:** it passes up to the tutor answer, then fails waiting for "From 2 pages of the book" | **Not rerun:** the machine was close to swap exhaustion, and the Android emulators had just been killed |

**Why the iOS journey failure is not a regression.** The rehearsal database answers the journey's question with two quotes from one page (D-7, D-7). The f362a8c baseline API, started on port 8046 against the same database, returned the identical grounded answer to both journey questions. The journey's expectation depends on content state that this disposable database does not reproduce. The assertion was **not** weakened. A full native journey on the R1 build remains an open check (`REMAINING-RELEASE-GATES.md`).

## Commands

```
uv sync --locked && make check && uv lock --check
ADHYAY_TEST_DATABASE_URL=postgresql+psycopg://…/adhyay_qa01r1_test uv run pytest -q -rs
uv run python scripts/ci/osv_check.py uv.lock apps/mobile/pubspec.lock
uv run python -m contracts.build && git diff --exit-code contracts/openapi.yaml
cd apps/mobile && flutter pub get --enforce-lockfile && flutter gen-l10n && git diff --exit-code lib/l10n/generated \
  && dart format --output=none --set-exit-if-changed lib test integration_test \
  && flutter analyze && flutter test && flutter test --tags golden
uv run python scripts/eval/claim_support_eval.py services/api/tests/fixtures/claim_support/heldout.jsonl [--validator legacy]
scripts/demo/rehearse-demo-service.sh
```
