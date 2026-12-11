# QA-01-R5 final evaluation report

**Verdict: `QA_01_R5_EVALUATION_PASSED_PENDING_INDEPENDENT_REVIEW`**

**Question.** Is genuine live generative RAG reliable enough for the private academic demo, using only the self-authored books?

**Answer.** Yes, on the evidence below, subject to independent review and the owner conditions in `ACTIVATION-READINESS.md`.

## Sequence followed

1. **Preflight.** Models available, pricing unchanged, grants active, inputs self-authored with no NCTB material (`PREFLIGHT-STATUS.md`). An earlier session stopped there because no key was available; this session resumed with owner approval.
2. **E1 calibration** on development data only, with `gpt-5.4-mini`. One change: semantic rescue is limited to vocabulary-type insufficiency (`DEVELOPMENT-CALIBRATION.md`).
3. **E1b comparison** with `gpt-5-mini`. Both models give the same accept and reject decisions; `gpt-5.4-mini` was chosen for latency, truncation rate and class separation (`MODEL-COMPARISON.md`).
4. **Freeze.** Model, prompt, schema, decision rule, code, final set and lockfile were hashed and committed (`FREEZE-RECORD.md`, `4a2e3b1`) before E2.
5. **E2**, run exactly once on the frozen 175-case set. Every gate passed (`FROZEN-BENCHMARK-RESULTS.md`).
6. **E3**, 30 live end-to-end questions, run because E2 passed. The safety gate passed (`LIVE-RAG-EVALUATION.md`).
7. **Software verification** (below).

## Headline results

| | Result |
|---|---|
| E2 contradicted accepted (gate ≤ 4/83) | **0/83** (95% CI 0–4.4%) |
| E2 insufficient accepted (gate ≤ 2/25) | **0/25** (0–13.3%) |
| E2 supported accepted (gate ≥ 41/67; target ≥ 54) | **58/67** (76.4–92.8%) |
| E2 hybrid macro / weighted F1 | 0.882 / 0.901 |
| E3 unsafe displayed claims, fabricated citations, unauthorised transmissions, permission bypasses, budget violations | **0 / 0 / 0 / 0 / 0** |
| E3 categories | 16 correct generated, 3 correct extractive fallbacks, 8 appropriate refusals, 3 unnecessary refusals, 0 incorrect, 0 operational failures |
| Requests | E1 374/390, E1b 374/374, E2 174/190, E3 24/30 generations and 26/120 verifications. No retries were needed; no permanent errors. |

Spend per experiment was reported to the owner in chat and is not recorded in the repository.

## Software verification (at `15663f3` plus these documents)

| Check | Result |
|---|---|
| Backend suite (disposable test DB) | **777 passed** (771 at `9f747b9`; the new tests cover retries and structural overreach) |
| Ruff check and format, `uv lock --check` | Pass |
| OpenAPI contract (`test_contract.py`, within the suite) | Pass; no API surface changed on this branch |
| Flutter analyze, format, tests | No issues; 674 passed, 4 skipped (opt-in live); no mobile changes on this branch |
| Artefact scan of the branch diff | No API keys, private keys or personal email. The only NCTB mentions are "not NCTB" disclaimers. |
| Instructor demo (API 8016, Auth 9199) | Ready; database ok, migrations current; untouched |

## Limitations

- **Sample sizes.** 175 and 30 cases. The Bangla and Banglish subsets are small, and the intervals are wide (Banglish supported 9/11, 52–95%).
- **The gold labels and the final set** were written by the same project team, though before any R4 design work. This is not an external benchmark.
- **The hash embedder** limits retrieval recall. E3 measures this stack, not a production embedder.
- **Model replies are not deterministic.** The stored records are the evidence of record.
- **E3 per-call metadata** can be mis-attributed under concurrency (`FAILURE-ANALYSIS.md` §5). The verdicts are not affected.
- **Usability losses** come mainly from rule-layer false contradictions (8 of 9 lost supported claims in E2) and from truncation on long excerpts (6 of 26 E3 checks). Both fail safe.

## Not done, by design

No NCTB activation, no public deployment, no push or merge, and no remediation phase beyond the single calibration change. The follow-up fixes listed in `FAILURE-ANALYSIS.md` need a fresh held-out set before any of them is adopted.

## Document index

`DEVELOPMENT-CALIBRATION.md` · `MODEL-COMPARISON.md` · `FREEZE-RECORD.md` · `FROZEN-BENCHMARK-RESULTS.md` · `LIVE-RAG-EVALUATION.md` · `FAILURE-ANALYSIS.md` · `REPRODUCIBILITY-MANIFEST.md` · `ACTIVATION-READINESS.md` · `PREFLIGHT-STATUS.md` · `evidence/`
