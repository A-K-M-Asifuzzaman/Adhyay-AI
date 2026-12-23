# 13 Testing and AI evaluation

Two different questions need two different kinds of evidence. **Does the software do what it should?** is answered by automated tests that pass or fail. **Is the AI good enough for children to learn from?** is answered by evaluations on frozen datasets, reviewed by people, with denominators and uncertainty. Neither substitutes for the other.

## Software testing

### What exists

| Suite | Size | Runs | Notes |
|---|---|---|---|
| Backend unit, contract and PostgreSQL integration | 1,455 tests [M] | Every push and PR | Includes architecture, rights, isolation, migration, request-limit and verification tests |
| Mobile unit and widget | 671 tests, 4 skipped [M] | Every push and PR | Accessibility, contrast, large text, offline, error states |
| Mobile goldens | 285 tests | Every push and PR, on `macos-15` | 284 failing (see recovery plan) |
| Contract | Schema validity and drift | Every push and PR | |
| Dependency vulnerabilities | OSV over `uv.lock` and `pubspec.lock` | Every push and PR | |
| Load and isolation | `scripts/eval/f02_load.py` | Manual | Re-run in W00 [M] |

### What the web adds

| Layer | Tool | Scope | Gate |
|---|---|---|---|
| Static | TypeScript strict, ESLint (including the no-cross-feature-import rule), Prettier | All web code | Every PR |
| Contract | Regenerate types from `contracts/openapi.yaml`; `tsc`; diff | Generated client | Every PR |
| Unit | Vitest | Pure logic: formatting, Bangla numerals, SSE parser, citation mapping, state reducers | Every PR |
| Component | Vitest with Testing Library and axe | Every design-system component and product pattern, all states, bn and en | Every PR |
| Visual | Playwright screenshots on one pinned CI image | Components and key screens, light and dark, bn and en, three widths | Every PR; baselines updated only from CI renders, reviewed in the PR |
| End-to-end | Playwright against a full stack (API, PostgreSQL, Qdrant, Auth Emulator, deterministic tutor) | Journeys J1 to J9 ([09](09-WEB-INFORMATION-ARCHITECTURE.md#primary-journeys)) | Every PR to `dev` (smoke subset); full set nightly and before release |
| Accessibility | axe in component and journey tests; manual screen-reader script | WCAG 2.2 AA | Every PR (automated); each phase (manual) |
| Security | Header and CSP tests; XSS fuzz rendering; role and consent matrix tests; DAST on staging | | Every PR; DAST each phase from W10 |
| Performance | Lighthouse CI on public pages and the app shell; bundle budgets | [12](12-PERFORMANCE-AND-SCALABILITY.md#frontend-budgets) | Every PR |
| Streaming | Proxy configuration test: first event arrives before the turn completes; reconnect with `Last-Event-ID` | Production proxy config | Every PR touching proxy or tutor |
| Browsers | Playwright projects for Chromium, WebKit, Firefox; a manual pass on a physical Android phone and iPhone | | Nightly; manual each phase |

Test data: only synthetic accounts on the Auth Emulator and the self-authored demonstration books. No real student data and no NCTB text in fixtures.

### Golden test recovery (W01 entry task)

1. Re-render all baselines on the CI image with the existing `golden-baselines` workflow.
2. Review every changed image in the PR, grouped by screen; any difference that is not an intended design change is a bug to fix, not a baseline to accept.
3. Merge only when the goldens job is green; from then on a red goldens job blocks merging.

### Rules

- A test that fails is fixed or the code is fixed. It is not skipped to get a green run. A skip needs an issue link and an expiry date.
- Flaky tests are quarantined with an owner and a fix date, and counted in the phase report.
- Coverage is measured from W01 (line and branch) and reported, not used as a target by itself.

## AI evaluation

### Principles

These extend the rules already in force in [`docs/v2/EDUCATIONAL-EVALUATION-PROTOCOL.md`](../v2/EDUCATIONAL-EVALUATION-PROTOCOL.md) and [`docs/v2/flagship/eval/PROTOCOL.md`](../v2/flagship/eval/PROTOCOL.md):

1. **Freeze before running.** Item IDs, gold answers, gold evidence spans, rubric, metrics and thresholds are committed with a hash before any system under test sees the set.
2. **Development and test sets are separate.** Tuning uses development sets only. A test set used to choose between options becomes a development set; a fresh test set is frozen for the next claim.
3. **Every item counts.** Timeouts, errors and skips are failures in every denominator.
4. **Report denominators and intervals.** Every rate is reported as k of n with a 95 % Wilson interval. Comparisons on the same items use paired tests (McNemar for binary outcomes, bootstrap for continuous metrics).
5. **Slices, not only totals.** Language, class, subject family, source format and question type, each with its own n.
6. **People review.** Answer correctness and teaching quality are judged by teachers against a rubric, with a second rater on a sample.
7. **No overclaiming.** No "100 %", no "better than X" without the same dataset, denominators and intervals for both.

### Datasets to build

Existing sets (231 held-out items, 150 unseen items, F-02 holdout2, the 28-claim check) are consumed: they remain regression sets and cannot support new quality claims.

| ID | Dataset | Size target [T] | Built from | Reviewed by | Phase |
|---|---|---|---|---|---|
| DS-RET | Retrieval relevance: question, scope, graded relevant blocks (0 to 3) | 600 questions across classes 6 to 10, at least 150 per language form | Self-authored books now; authorised NCTB books when permitted | Two annotators, adjudicated | W04 (seed), W09 (full) |
| DS-ANS | Answer correctness and faithfulness | 400 frozen test items plus a development set of equal size | Questions written by teachers for the books in scope | Teachers, rubric, second rater on 25 % | W04, W09 |
| DS-BGL | Banglish and mixed-script questions | 200, with natural spelling variants written by students or teachers | Collected with consent or written by Bangla speakers | Bangla speakers | W04 |
| DS-MATH | Maths problems with SymPy-checked gold answers and steps | 300, including word problems | Teachers; existing maths stems as a regression set | Maths teacher | W05 |
| DS-OCR | Scanned pages and photographed questions with transcriptions | 100 pages per subject family; 300 photos with consent | Self-authored or authorised pages; consented photos | Two transcribers | W05 |
| DS-MM | Image questions (diagram, table, figure) | 150 | Self-authored | Subject teachers | W05 |
| DS-ADV | Adversarial: prompt injection in passages, questions and images; unsafe requests; personal-data requests | 120 | Written by the team and reviewed for safeguarding | Safeguarding reviewer | W04, W09 |
| DS-FP | False premises and common misconceptions | 80 | Teachers' lists of common misconceptions | Teachers | W04, W07 |
| DS-CLAIM | Claim verification pairs, half unsupported | 400 claims | Generated from passages, then edited by people to make subtle errors | Two annotators | W09 |
| DS-MT | Multi-turn conversations (follow-ups, clarifications, topic changes) | 100 conversations | Written by teachers | Teachers | W04 |

Sizes are planning targets. With 400 items and an accuracy near 70 %, the 95 % interval half-width is about ±4.5 points; with 150 items per slice, about ±7.3 points. W04 confirms the sizes with a power calculation for the smallest difference the team wants to detect.

### Metrics

| Metric | Definition |
|---|---|
| Recall@k | Share of questions with at least one gold-relevant block in the top k |
| Complete-evidence recall@k | Share of multi-block questions with every required block in the top k |
| MRR | Mean reciprocal rank of the first relevant block |
| nDCG@10 | With graded relevance from DS-RET |
| Answer correctness | Rubric score (correct, partially correct, incorrect, appropriate abstention, inappropriate abstention) by teachers |
| Citation precision | Displayed citations that support the sentence they are attached to, judged by people on a sample and by the exact-quote check on all |
| Citation completeness | Supported sentences that carry a citation to a gold-relevant block |
| Faithfulness | Displayed sentences supported by cited evidence (sentence level) and answers with all sentences supported (answer level) |
| Unsupported displayed sentences | Count per 100 answers; the safety metric |
| Fabricated citations | Citations whose quote does not exist on the cited page; must be 0 |
| Numerical accuracy | Numbers, units and formulas that match the gold or recompute correctly |
| Refusal precision and recall | Over items labelled answerable and unanswerable |
| False-premise handling | Correction with evidence or refusal, versus answering as if the premise were true |
| Pedagogical quality | Teacher rubric: clarity, level, steps, checks understanding (for teaching modes) |
| Latency | p50 and p95 per stage, time to first event, time to first verified sentence, total |
| Reliability | Timeout rate, error rate, retry success |
| Cost per successful answer | Provider charges plus metered compute for the run, divided by the number of answers judged correct. Figures go to the operations console and the owner, not into the repository |

### Acceptance thresholds

Thresholds are set per phase in [18](18-ACCEPTANCE-CRITERIA.md) and frozen before the evaluation that tests them. Two are fixed for every phase and every model: **fabricated citations = 0** and **unsupported displayed sentences do not increase compared with the previous accepted pipeline**. A pipeline that improves correctness but breaks either is rejected.

### Cadence

| When | What runs | Providers |
|---|---|---|
| Every PR | 40-item smoke set with the deterministic tutor and recorded retrieval fixtures | Mocked; no paid calls |
| Nightly on `dev` | Full development sets with local models on the evaluation host | Local only |
| Before a model or pipeline promotion | Frozen test sets, once, results committed with hashes | Local; hosted only under an approved cap |
| Before release (W11) | All frozen sets on production-like hardware, plus a fresh unseen set built by people outside the core team | As configured for production |

### Human review

- Raters are trained on the rubric with 20 calibration items.
- Agreement is measured with Cohen's kappa on the double-rated sample; below 0.6 the rubric is revised and the sample re-rated.
- Disagreements are adjudicated by a third rater.
- Raters do not see which system produced an answer.

### Reporting

Each evaluation run produces a report (Markdown and JSON) with: dataset IDs and hashes, pipeline and model versions, every metric with k of n and interval, slices, failure examples (without NCTB text unless the grant allows it), and a comparison with the previous accepted run. The run is recorded in `eval_runs` and shown in the admin evaluation view.
