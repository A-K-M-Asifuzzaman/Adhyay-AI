# Independent reviewer handoff: academic release candidate 3

**Approval: PENDING.** The implementation and every check below were done by Claude, an AI coding assistant. None of it is independent. The RC2 adversarial self-review ended `RC2_INDEPENDENT_REVIEW_BLOCKED` for exactly that reason. Live generative AI stays off until a reviewer outside the work approves.

## What to review

| Item | Value |
|---|---|
| Candidate | Local tag `academic-release-rc3`, branch `feature/phase-e-03-academic-release` (not pushed). Tags `academic-release-rc1` (`09be073`) and `academic-release-rc2` (`972aeb8`) are unchanged |
| Changes since RC2 | One code commit, `0772315`: every paid AI path needs the full activation gate; the NCTB evaluation tool lost its paid mode; paid indexing needs the owner's approved ceiling; 42 regression tests. The instructor demo's backend was upgraded to that commit. Documentation corrected. No change to retrieval, verification rules, prompts, models or thresholds |
| Instructor demo backend | Application commit `0772315`, extractive-only, on the internal disk (`docs/final-release/RC3-CLOSURE.md` §2) |
| Shareable copy | `Adhyay-AI-Final-Delivery/review/adhyay-academic-release-rc3.tar.gz` (sanitised; scan passes; `.sha256` beside it) |
| Signed APK (unchanged since RC1) | `adhyay-v1.0.0-2-academic-demo-api8016-signed.apk`, SHA-256 `8d2a0ebc9b418c01d5e118239de85f4e8392636405e0ab260fc997d58202f426`, signed with the team's upload key |

## Reproduce offline (no paid calls)

```sh
uv sync --frozen && createdb adhyay_review_test
export ADHYAY_TEST_DATABASE_URL=postgresql+psycopg:///adhyay_review_test
uv run pytest -q                                                    # expect 882 passed
uv run pytest services/api/tests/test_paid_activation_gate.py       # expect 42 passed
PYTHONPATH=. uv run python scripts/eval/verify_r5_evidence.py --out /tmp/r5.json   # expect 61/61
cd apps/mobile && flutter test                                      # expect 703 passed, 4 skipped
cd ../.. && scripts/release/verify-apk.sh <signed apk> academic-demo   # identity, policy, signer, no keys
```

## Check these claims

1. **Frozen benchmark, run once and unchanged.** R5 accepted 0/83 contradicted, 0/25 unsupported and 58/67 supported claims (`docs/qa-01-r5/FROZEN-BENCHMARK-RESULTS.md`; raw replies in `evidence/e2-records.json`). The RC3 change touches configuration only; the saved replies replay to the same decisions. The live run of 30 questions showed 0 unsupported sentences and 0 fabricated citations (`docs/qa-01-r5/LIVE-RAG-EVALUATION.md`).
2. **No paid path without its gate.** Generation and claim checks need activation, a review reference, every limit, a key and the ledger; the app never enables paid embeddings; owner-run tools need an approval variable and a cap (`settings.py`, `docs/phase-e-03/LIVE-ACTIVATION-PREFLIGHT.md` scope table; `test_paid_activation_gate.py`).
3. **Spending can't exceed its limits.** Every live answer reserves its worst case under one lock before any call; the per-learner limit is a rolling 24 hours; every failure falls back to the textbook (`services/api/ai_ledger.py`, `tutor.live_answer`; `test_runtime_budget.py`).
4. **Access control holds.** Authorisation is checked before and after an answer; no paid path bypasses it (`test_fallback_never_bypasses_authorisation`, `test_an_unauthorised_source_is_never_sent_to_the_verifier_or_the_generator`).
5. **The academic-demo APK is isolated.** Cleartext only to the device's loopback; the test sign-in only for `demo-` projects; a normal release refuses both (`build_profile.dart`, `network_*.xml`, `build_profile_test.dart`).
6. **The demo shows what this release describes.** The instructor demo runs `0772315` and passed the rehearsal and post-cutover checks with the signed APK (`RC3-CLOSURE.md`).

## Known limitations

- Small, self-authored evaluation sets; E3 was classified by the same agent that built the system.
- Some correct Bangla sentences are rejected (number words, synonyms).
- Retrieval can surface an unrelated passage for some out-of-scope questions.
- Practice exists only for Water changes.
- NCTB permission is pending.
- No physical-phone test yet.
- The older debug APK and iOS build in the demo package (built from `0af21ce`) were not re-run against the upgraded backend; the API change since then is additive only.
- The repository history still contains a personal email address and spend amounts (`docs/phase-e-02/REPOSITORY-PRIVACY-REPORT.md`).

## After approval

The five-question live smoke test (`docs/phase-e-03/LIVE-ACTIVATION-PREFLIGHT.md`) needs its own spending approval from the owner. Its maximum is given to the owner directly, not in the repository.

Record your verdict in the sign-off table of `docs/phase-e-02/INDEPENDENT-REVIEW-CHECKLIST.md`.
