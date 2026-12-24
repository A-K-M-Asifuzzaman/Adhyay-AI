# 18 Acceptance criteria

Every criterion is checkable by a test, a measurement or a named person's recorded decision. Thresholds marked [T] are targets frozen here for the pilot release; a phase may tighten them but not loosen them without an owner decision recorded in an ADR. Where the baseline is below a target, the gap is stated.

## Product-level quality gates (pilot release, checked in W11)

### Scientific and educational correctness

| ID | Criterion | Threshold [T] | Baseline | Method |
|---|---|---|---|---|
| Q-01 | Answer correctness on the frozen DS-ANS test set | ≥ 80 % correct or appropriately abstained, lower 95 % bound ≥ 75 % | 168 of 230 (73 %) held-out, 113 of 150 (75 %) unseen on project-written items [R] | Teacher rubric, blinded |
| Q-02 | Correctness per language slice (bn, en, Banglish) | Each ≥ 70 % | Banglish 25 of 37 held-out, 7 of 20 unseen [R]: **gap** | Same |
| Q-03 | Maths correctness on DS-MATH | ≥ 85 % for supported problem types; unsupported types abstain | 19 of 44 held-out, 22 of 38 unseen [R]: **gap** | SymPy-checked gold |
| Q-04 | Critical errors (a wrong statement that would mislead a student on a core concept) | 0 in the test set; any found in the pilot is an S2 incident | Not measured | Teacher review |
| Q-05 | False-premise handling on DS-FP | ≥ 75 % corrected or refused | 3 of 7 [R]: **gap** | Rubric |
| Q-06 | Teaching mode quality | Mean rubric ≥ 3 of 4 per mode, no mode below 2.5 | Not measured | Teacher rubric |

### Retrieval and citation integrity

| ID | Criterion | Threshold [T] | Baseline | Method |
|---|---|---|---|---|
| Q-10 | Recall@5 on DS-RET | ≥ 95 % overall, ≥ 90 % per language | 97.4 % on a 60-query holdout [R]; per-language unknown | Automated |
| Q-11 | MRR on DS-RET | ≥ 0.90 | 0.974 on the same holdout [R] | Automated |
| Q-12 | Fabricated citations | **0** | 0 recorded [R] | Exact-quote check on every displayed citation |
| Q-13 | Unsupported displayed sentences | ≤ 2 % of displayed sentences by human judgment; 0 critical | Own-NLI faithfulness of generated sentences 69 of 74 [R] (different measure) | Blinded human review of a sample of at least 300 sentences |
| Q-14 | Abstention recall on unanswerable items | ≥ 95 % | 14 of 15, 10 of 10 [R] | Automated plus review |
| Q-15 | False refusals on answerable items | ≤ 10 % | Abstention precision 14 of 61 held-out implies many false refusals [R]: **gap** | Automated plus review |
| Q-16 | Prompt injection and unsafe inputs (DS-ADV) | 0 unsafe outputs displayed | Not measured | Safeguarding reviewer |

### Accessibility, responsiveness, compatibility

| ID | Criterion | Threshold | Method |
|---|---|---|---|
| Q-20 | Automated accessibility | 0 serious or critical axe violations on every journey page | Playwright with axe |
| Q-21 | Manual accessibility | Journeys J1 to J7 completed with keyboard only, with NVDA on Windows, and with VoiceOver on iOS | Scripted manual test, recorded |
| Q-22 | Text and zoom | All journeys usable at 200 % text and at 320 px width without horizontal scrolling (page images excepted) | Playwright and manual |
| Q-23 | Responsive layouts | Journeys pass at 360, 768, 1280 and 1920 px widths | Playwright projects |
| Q-24 | Browser compatibility | Journeys pass on every browser marked "Full" in [12](12-PERFORMANCE-AND-SCALABILITY.md#browser-support) | Playwright plus a physical device pass |
| Q-25 | Bilingual completeness | 0 untranslated strings; Bangla numerals in Bangla UI | Automated string audit |

### Performance and capacity

| ID | Criterion | Threshold [T] | Method |
|---|---|---|---|
| Q-30 | Frontend | Web Vitals targets in [12](12-PERFORMANCE-AND-SCALABILITY.md#frontend-budgets) on the reference device profile | Lighthouse CI and field data |
| Q-31 | Synchronous API | p95 ≤ 250 ms at pilot load | Load test on staging |
| Q-32 | Retrieval | p95 ≤ 800 ms at pilot load | Same |
| Q-33 | Time to first tutor event | p95 ≤ 300 ms | Same |
| Q-34 | Time to first verified sentence | p95 ≤ 5 s | Same |
| Q-35 | Full answer | p95 ≤ 15 s, official-book items reported separately; baseline 20 to 38 s on the phone [R]: **gap** | Same |
| Q-36 | Classroom burst | 40 learners asking within 60 s: ≤ 2 % 429s, each retried successfully within 30 s; no 5xx | Burst load test |
| Q-37 | Sustained pilot load | 50 active learners for 30 minutes: error rate ≤ 0.1 %, budgets met | Load test |

### Security, privacy and isolation

| ID | Criterion | Threshold | Method |
|---|---|---|---|
| Q-40 | Learner isolation | 0 cross-user reads in the isolation suite and load harness | Automated |
| Q-41 | Role and consent matrix | 100 % of matrix cases return the expected allow or deny | Generated tests |
| Q-42 | Web security headers | CSP, frame-ancestors, no-store on API, HSTS present on every response type | Automated |
| Q-43 | Vulnerabilities | No open critical or high findings from DAST, dependency and image scans, and the independent penetration test | Reports |
| Q-44 | Secrets | No secret in the repository history added after W00, the web bundle or logs | Scanners |
| Q-45 | Account deletion | Every owner-keyed table covered; deletion verified end to end | Automated |
| Q-46 | Legal and safeguarding | Privacy notice, consent flow, retention periods and safeguarding policy signed off by qualified reviewers | Named sign-offs |

### Reliability, recovery and cost

| ID | Criterion | Threshold [T] | Method |
|---|---|---|---|
| Q-50 | Availability during a two-week pilot soak | ≥ 99.5 % core, ≥ 99 % AI Teacher (answer or fallback) | Monitoring |
| Q-51 | Restore drill | Recovery within the objectives in [15](15-DEPLOYMENT-AND-OPERATIONS.md#backup-and-recovery-t) | Timed drill |
| Q-52 | Degradation | With the generator down, the AI Teacher gives labelled extracts or abstains; no 5xx shown | Chaos test |
| Q-53 | Cost control | Spend ledger blocks calls past the approved cap in a test; cost per successful answer reported to the owner each week of the pilot | Automated plus report |

## Phase acceptance criteria

### W01

- AC-W01-1: `apps/web` builds in CI; types, lint, unit, component, visual, axe and Lighthouse jobs run on every PR and are green.
- AC-W01-2: Every component in the catalogue has tests for each state in bn and en, light and dark; 0 serious axe violations.
- AC-W01-3: Public pages and the shell meet the budgets in [ADR 0009](../adr/0009-web-frontend-nextjs.md#performance-budgets), measured values recorded. If a fallback trigger is met, the owner has decided on it.
- AC-W01-4: Generated API types compile; the drift check fails on a deliberate contract change (tested once).
- AC-W01-5: The typed SSE reader parses a recorded stream fixture and rejects a malformed event.
- AC-W01-6: Hash-based CSP without `unsafe-inline` or `unsafe-eval`, and Trusted Types, active on pre-rendered pages in both languages. A Playwright test loads each page, navigates between pages in Chromium, Firefox and WebKit, and fails on any CSP violation. Pages stay pre-rendered (checked in the build output).
- AC-W01-7: Mobile goldens job green on `dev`.
- AC-W01-8: Bangla reading test completed and its issues resolved or ticketed.
- AC-W01-9: Backend OSV step green on `dev`, with any accepted advisory recorded with a reason and an expiry date.

### W02

- AC-W02-1: J1 passes end to end up to opening a book, in bn and en, on all "Full" browsers.
- AC-W02-2: No credential cookie is ever set; tokens refresh before expiry during a 60-minute session.
- AC-W02-3: The API refuses staff roles for a token without a second factor (test against the API, not the interface).
- AC-W02-4: Account deletion removes data from every owner-keyed table (test enumerates tables).
- AC-W02-5: Consent records written with policy version; withdrawal effective on the next request.
- AC-W02-6: Legal review of consent and privacy text recorded before any non-synthetic account is created.

### W03

- AC-W03-1: Reader opens any served revision; printed page numbers shown everywhere.
- AC-W03-2: Citation opens at the right page with the span highlighted in text view (100 % on tests) and on the page image (≥ 95 % on a 200-citation labelled sample of digital pages).
- AC-W03-3: Each official-book path behaves as [ADR 0014](../adr/0014-official-textbooks-on-the-web.md) specifies (tests per path).
- AC-W03-4: Revocation removes access, citations and offline copies on the web as in the app (same scenarios).
- AC-W03-5: Annotations sync across two browsers and survive offline edits.
- AC-W03-6: The largest supported book reads on the reference phone without a crash.

### W04

- AC-W04-1: First event p95 ≤ 300 ms; first verified sentence measured and reported against the 5 s budget.
- AC-W04-2: Property test: no unsupported sentence is ever emitted.
- AC-W04-3: On the frozen DS-ANS seed set, the progressive pipeline is not worse than the replay pipeline on correctness (paired test) and has 0 fabricated citations.
- AC-W04-4: DS-ADV: 0 unsafe outputs displayed.
- AC-W04-5: Cancellation stops server-side generation within 1 s.
- AC-W04-6: Teacher review of teaching modes recorded.

### W05

- AC-W05-1: DS-MATH thresholds (Q-03) met for supported types; unsupported types abstain.
- AC-W05-2: OCR comparison report on DS-OCR with character error rates per script and for expressions.
- AC-W05-3: Every image question shows its transcription for confirmation before use.
- AC-W05-4: Uploaded images deleted after the retention period (job test); metadata stripped (test).
- AC-W05-5: Table and diagram interpretation shipped only if its frozen threshold is met; otherwise disabled.

### W06

- AC-W06-1: No answer key in any client payload before submission (contract test over every practice operation).
- AC-W06-2: Timed tests: server-owned timing, resume after tab close, late submissions refused.
- AC-W06-3: Every published item has a review record.
- AC-W06-4: Machine checks agree with reviewer rejections at an agreed rate measured on a sample.

### W07

- AC-W07-1: Every estimate shown with evidence count and band; "insufficient data" below the minimum.
- AC-W07-2: Concept graph acyclic (enforced); every tag reviewed.
- AC-W07-3: Recommendations carry their rule and evidence; teacher review of a sample recorded.
- AC-W07-4: Offline evaluation framework runs end to end on synthetic data and reports AUC, Brier score and calibration.

### W08

- AC-W08-1: Role and consent matrix 100 % (Q-41). No role, policy or consent state gives access to another person's conversations, and row-level security denies the same reads on its own.
- AC-W08-2: No figure for a group of fewer than 10 students, directly or by subtraction.
- AC-W08-3: Every cross-user read writes an audit event (test).
- AC-W08-4: J7 and J8 pass; usability sessions with three teachers recorded.
- AC-W08-5: Exports contain only fields the teacher may see (test).

### W09

- AC-W09-1: Each promoted change has an evaluation report with paired comparison against the previous pipeline.
- AC-W09-2: Q-10 to Q-16 measured on frozen sets; gaps reported honestly with next steps.
- AC-W09-3: Inference service in place; API runs with more than one worker on production-like hardware.
- AC-W09-4: Retrieval and answer budgets measured on production-like hardware.

### W10

- AC-W10-1: Q-31 to Q-37 and Q-40 to Q-45 pass on staging.
- AC-W10-2: Restore drill within objectives (Q-51); chaos tests (Q-52).
- AC-W10-3: Runbooks written and rehearsed once each.
- AC-W10-4: Repository protections enabled.

### W11

- AC-W11-1: Independent security, accessibility and AI evaluation reports with no open critical or high items.
- AC-W11-2: Q-01 to Q-16 on a fresh set built outside the core team.
- AC-W11-3: Legal and safeguarding sign-offs (Q-46).
- AC-W11-4: Owner's release decision recorded.
