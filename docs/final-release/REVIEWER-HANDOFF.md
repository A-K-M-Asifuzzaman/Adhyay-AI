# Independent reviewer handoff: academic release candidate 2

**Approval: PENDING.** The implementation and every check below were done by Claude, an AI coding assistant. None of it is independent. Live generative AI stays off until a reviewer outside the work approves.

## What to review

| Item | Value |
|---|---|
| Candidate | Local tag `academic-release-rc2`, branch `feature/phase-e-03-academic-release` (not pushed). `academic-release-rc1` (`09be073`) is unchanged |
| Changes since RC1 | Two integration tests updated to the current theme names (no app change); a report build option for a 15-physical-page variant; the report's Abstract brought up to date; documentation. No change to the app, backend, AI, retrieval or verification |
| Last application-code commit | `16ad602` (Android signing configuration and release scripts) |
| Shareable copy | `Adhyay-AI-Final-Delivery/review/adhyay-academic-release-rc2.tar.gz` (sanitised; scan passes; `.sha256` beside it) |
| Signed APK | `adhyay-v1.0.0-2-academic-demo-api8016-signed.apk`, SHA-256 `8d2a0ebc9b418c01d5e118239de85f4e8392636405e0ab260fc997d58202f426` |

## Reproduce offline (no paid calls)

```sh
uv sync --frozen && createdb adhyay_review_test
export ADHYAY_TEST_DATABASE_URL=postgresql+psycopg:///adhyay_review_test
uv run pytest -q                                                    # expect 840 passed
PYTHONPATH=. uv run python scripts/eval/verify_r5_evidence.py --out /tmp/r5.json   # expect 61/61
cd apps/mobile && flutter test                                      # expect 703 passed, 4 skipped
cd ../.. && scripts/release/verify-apk.sh <signed apk> academic-demo   # identity, policy, signer, no keys
```

## Check these claims

1. **Frozen benchmark, run once.** The R5 benchmark accepted 0/83 contradicted, 0/25 unsupported and 58/67 supported claims (`docs/qa-01-r5/FROZEN-BENCHMARK-RESULTS.md`; raw replies in `evidence/e2-records.json`). The live run of 30 questions showed 0 unsupported sentences and 0 fabricated citations (`docs/qa-01-r5/LIVE-RAG-EVALUATION.md`).
2. **Spending can't exceed its limits.** Every live answer reserves its worst case under one lock before any call, and every failure falls back to the textbook (`services/api/ai_ledger.py`, `tutor.live_answer`; `test_runtime_budget.py`).
3. **Access control holds.** Authorisation is checked before and after an answer; the fallback never bypasses it (`test_fallback_never_bypasses_authorisation`).
4. **The academic-demo APK is isolated.** It permits cleartext only to the device's loopback and uses the test sign-in only for `demo-` projects. A normal release refuses both (`build_profile.dart`, `network_*.xml`, `build_profile_test.dart`; `docs/phase-e-03/SIGNED-DEMO-BUILD.md`).
5. **Live AI is gated.** It needs activation, an independent review reference, every limit and a passing preflight; it is never used on the instructor profile (`settings.live_limits`, `live_preflight.py`, `demo-service.sh`).

## Known limitations

- Small, self-authored evaluation sets.
- Some correct Bangla sentences are rejected (number words, synonyms).
- Retrieval can surface an unrelated passage for some out-of-scope questions.
- Practice exists only for Water changes.
- NCTB permission is pending.
- No physical-phone test yet.
- The repository history still contains a personal email address and spend amounts (`docs/phase-e-02/REPOSITORY-PRIVACY-REPORT.md`).

## After approval

The five-question live smoke test (`docs/phase-e-03/LIVE-ACTIVATION-PREFLIGHT.md`) needs its own spending approval from the owner. Its maximum is given to the owner directly, not in the repository.

Record your verdict in the sign-off table of `docs/phase-e-02/INDEPENDENT-REVIEW-CHECKLIST.md`.
