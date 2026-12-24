# 16 Implementation roadmap

Twelve phases, each ending with a review gate. A phase does not start until the previous gate has passed, except where the dependency graph shows parallel work. Requirement IDs refer to [02](02-PRODUCT-REQUIREMENTS.md); acceptance IDs to [18](18-ACCEPTANCE-CRITERIA.md).

## Dependency graph

```mermaid
flowchart LR
  W00["W00<br/>Audit and architecture"] --> W01["W01<br/>Web UI foundation"]
  W01 --> W02["W02<br/>Auth, onboarding, library"]
  W02 --> W03["W03<br/>Reader and citations"]
  W03 --> W04["W04<br/>AI Teacher"]
  W04 --> W05["W05<br/>Maths, OCR, multimodal"]
  W03 --> W06["W06<br/>Practice and assessment"]
  W06 --> W07["W07<br/>Adaptive learning"]
  W02 --> W08["W08<br/>Teacher and admin"]
  W07 --> W08
  W04 --> W09["W09<br/>Advanced RAG and evaluation"]
  W05 --> W09
  W08 --> W10["W10<br/>Production hardening"]
  W09 --> W10
  W10 --> W11["W11<br/>Independent audit and release"]
```

W06 can run beside W04 and W05 once W03 is done. W09's dataset building starts during W04.

## Gates used in every phase

- **Engineering gate:** all automated tests green, including goldens; no skipped test without an issue and expiry; contract drift check green; review approved.
- **Human gates** listed per phase. A human gate is a named person's recorded decision, not a test.
- **Definition of done** applies to the whole phase: deliverables merged to `dev` through reviewed PRs, documentation updated, a phase report with measured results and open issues, and the next phase's entry conditions met.

---

## W00 Audit, architecture and product specification

| Field | Content |
|---|---|
| Scope | Evidence-based audit, baseline tests and performance, product requirements, architecture, ADRs, roadmap, risks, acceptance criteria |
| Dependencies | None |
| Deliverables | `docs/web-v3/`, ADRs 0009–0018, baseline evidence, phase closure |
| Exclusions | Any web code; any change to the backend or the app; deployment |
| Acceptance | All mandated documents exist and are internally consistent; every number labelled [M], [R], [T] or [A] |
| Security | No secrets, no learner data, no NCTB text in documents |
| Evaluation | None new; baseline reproduced |
| Testing | Backend and mobile suites re-run [M] |
| Human gate | Independent architecture review accepts or amends the ADRs; owner answers the decisions in the [closure](PHASE-W00-CLOSURE.md) |
| Rollback | Documentation only; revert the PR |

## W01 Premium web UI foundation

| Field | Content |
|---|---|
| Scope | `apps/web/` scaffold; design tokens; typography and font pipeline; primitives and product patterns in a component catalogue; app shell with navigation for phone, tablet, desktop; i18n (bn, en); light and dark themes; generated API types and SSE reader; CI jobs for the web; golden test recovery for the mobile app; clearing the OSV failure (D-09) |
| Dependencies | W00 accepted |
| Deliverables | Running shell with public landing and catalogue pages, a signed-out app shell, component catalogue, CI (types, lint, unit, component, visual, a11y, Lighthouse, bundle budgets), [ADR 0009](../adr/0009-web-frontend-nextjs.md), [0010](../adr/0010-same-origin-api-routing.md), [0015](../adr/0015-contract-first-typescript-client.md) implemented |
| Exclusions | Sign-in, learner data, reader, AI Teacher |
| Acceptance | AC-W01-* in [18](18-ACCEPTANCE-CRITERIA.md) |
| Security | CSP with script hashes and no `unsafe-inline`, Trusted Types, frame-ancestors, no third-party scripts; bundle secret scan |
| Performance | Frontend budgets in [12](12-PERFORMANCE-AND-SCALABILITY.md#frontend-budgets) on public pages and the shell |
| Evaluation | Bangla reading test with at least five readers |
| Testing | Component tests for every state in bn and en; visual baselines from CI only; axe clean |
| Human gate | Design review against [10](10-DESIGN-SYSTEM-STRATEGY.md); owner approves the visual direction |
| Decisions expected | Component primitive library; styling approach; Bangla interface font; exact browser list |
| Rollback | Web is not deployed; revert PRs |

## W02 Authentication, onboarding and textbook library

| Field | Content |
|---|---|
| Scope | Sign-up, sign-in, reset, sign-out, sign out everywhere; persistence choice; onboarding (class, version, language, consent steps); library and catalogue with availability states; profile and settings; account deletion; roles and memberships data model ([ADR 0013](../adr/0013-server-side-roles-and-cohort-authorisation.md)) without teacher UI; public catalogue endpoint |
| Dependencies | W01 |
| Deliverables | STU-01, STU-03, ADM-06 (deletion), contract operations listed for W02 in [06](06-API-CONTRACTS.md#additions-for-30), migrations for memberships, consents, guardian links, audit events, jobs |
| Exclusions | Teacher features; reader |
| Acceptance | AC-W02-* |
| Security | [ADR 0011](../adr/0011-browser-authentication.md) controls; MFA for staff roles enforced by the API; revocation check measured from the chosen region; deletion covers every owner table (test) |
| Performance | Synchronous budget for catalogue and profile |
| Evaluation | None |
| Testing | E2E J1 to the library; deletion J9; role matrix for student role; isolation tests extended |
| Human gate | Legal review of consent flow and privacy notice text **before** any real student signs up |
| Decisions expected | Sign-in methods beyond email; consent age handling |
| Rollback | Feature flags per route; migrations backward compatible |

## W03 Textbook reader and citation workspace

| Field | Content |
|---|---|
| Scope | Reader with page, text and split views; printed page navigation; search in book and chapter; citation opening with span highlight; block geometry ingestion; annotations (bookmarks, highlights) and notes with anchors; official-book delivery paths ([ADR 0014](../adr/0014-official-textbooks-on-the-web.md)); offline copies where allowed |
| Dependencies | W02 |
| Deliverables | RDR-01 to RDR-04, RDR-06 to RDR-08, STU-04 to STU-07 |
| Exclusions | Equation re-typesetting from scans (W05); AI Teacher panel content (W04) |
| Acceptance | AC-W03-* |
| Security | pdf.js scripting disabled; learner-provided files hashed locally and never uploaded; revocation tests pass on the web |
| Performance | Reader memory and page-turn latency on the reference phone |
| Evaluation | Highlight accuracy on a labelled sample of 200 citations (target ≥ 95 % correctly placed for digital pages) |
| Testing | E2E reading journeys; revocation; offline; large scanned book on a device |
| Human gate | Until the owner and a legal reviewer decide otherwise, official books use the official-link path only. The learner-provided copy path also needs the learner-copy security review to be closed |
| Decisions expected | OPFS versus IndexedDB for offline storage; geometry extraction method |
| Rollback | Delivery paths behind flags; geometry optional per block |

## W04 AI Teacher and contextual conversation engine

| Field | Content |
|---|---|
| Scope | AI Teacher workspace in the web; progressive verified streaming ([ADR 0012](../adr/0012-progressive-verified-tutor-streaming.md)); citation inspector with "why this passage"; teaching modes with generated dialogue and deterministic fallback (RAG-13); clarification; false-premise handling (RAG-17 first pass); safety classifier for off-topic and unsafe inputs; evaluation datasets DS-ANS, DS-BGL, DS-ADV, DS-FP, DS-MT seeded |
| Dependencies | W03 |
| Deliverables | TUT-01 to TUT-11, TUT-13 to TUT-15 |
| Exclusions | General guidance tier (RAG-14) unless approved; image questions |
| Acceptance | AC-W04-* |
| Security | Prompt-injection slice passes with zero unsafe displayed outputs; streaming does not leak unverified text (property test) |
| Performance | Time to first event and first verified sentence budgets |
| Evaluation | Frozen DS-ANS seed set; guardrails: fabricated citations 0, unsupported displayed sentences not above the replay pipeline |
| Testing | Event-order tests; reconnect; cancellation stops generation; E2E J2, J4, J6 |
| Human gate | Teacher review of mode quality on a sample; safeguarding review of refusal and unsafe-input responses |
| Decisions expected | Live event delivery mechanism (row polling or notifications); whether to approve RAG-14 |
| Rollback | Replay path kept behind a flag until the progressive path passes evaluation |

## W05 Mathematical reasoning, OCR and multimodal learning

| Field | Content |
|---|---|
| Scope | Maths workspace (typed, by page and exercise, photographed); image quality gate; OCR comparison (RAG-03); transcription confirmation flow; maths rendering (KaTeX, MathML); table and diagram interpretation only if evaluation passes; re-measure D-03 and D-04 |
| Dependencies | W04 |
| Deliverables | TUT-11, TUT-12, MM-01, MM-02, MM-05, MM-06; MM-03 conditional |
| Exclusions | Handwriting (MM-04) unless a validated set exists |
| Acceptance | AC-W05-* |
| Security | Upload pipeline: decode and re-encode, metadata stripped, size caps, retention job, consent recorded |
| Performance | Image question budget |
| Evaluation | DS-MATH, DS-OCR, DS-MM frozen; thresholds frozen beforehand |
| Testing | Upload fuzzing; E2E J5 |
| Human gate | Maths teacher review of step explanations; privacy review of image handling |
| Decisions expected | OCR engine; whether vision runs locally or through an approved provider |
| Rollback | Image questions behind a flag; typed maths unaffected |

## W06 Practice and assessment platform

| Field | Content |
|---|---|
| Scope | Practice home, chapter practice, all item kinds, timed tests with server-owned timing and resume, attempt history, feedback with sources, question review workflow UI for reviewers, machine checks for items |
| Dependencies | W03 (W04 not required) |
| Deliverables | PRA-01 to PRA-08 |
| Exclusions | NCTB-derived items without permission (PRA-09); rubric grading (PRA-10) |
| Acceptance | AC-W06-* |
| Security | Answer keys never in client payloads before submission (contract test); idempotent submission; timed test tamper checks |
| Performance | Grading budget |
| Evaluation | Item quality: reviewer agreement on a sample; machine-check precision against reviewer decisions |
| Testing | E2E J3; concurrency of submissions; resume after tab close |
| Human gate | Subject teachers approve the initial banks |
| Decisions expected | Bank size per chapter for the pilot |
| Rollback | Item withdrawal path; assessments versioned |

## W07 Adaptive learning and mastery intelligence

| Field | Content |
|---|---|
| Scope | Concept graph and review tools; item concept and misconception tags; evidence-count and BKT models with versioning; misconception tracker; explainable recommendations; spaced revision of missed items; dashboard and progress views; adaptive difficulty |
| Dependencies | W06 |
| Deliverables | ADP-01 to ADP-06, STU-02, STU-08 to STU-10 |
| Exclusions | Learned recommendation policies; fitted models before data exists (ADP-07 is the evaluation framework only) |
| Acceptance | AC-W07-* |
| Security | Estimates are learner data; deletion and consent apply |
| Performance | Dashboard within the synchronous budget |
| Evaluation | Offline evaluation framework ready; run on synthetic data to test the code, not to make claims |
| Testing | Model unit tests (BKT update, insufficient-data rule), recommendation rule tests, graph cycle checks |
| Human gate | Teachers review concept graphs and a sample of recommendations |
| Decisions expected | Data thresholds for fitting (power analysis) |
| Rollback | Model version pinned; previous version selectable |

## W08 Teacher and administration workspaces

| Field | Content |
|---|---|
| Scope | Cohorts, invitations, consent UI, cohort summaries, mastery heatmap, misconceptions, assignments, feedback, coverage, exports; admin: content and review queues, rights, concepts, questions, users, schools, evaluation runs, jobs, audit log |
| Dependencies | W02, W07 |
| Deliverables | TCH-01 to TCH-11, ADM-01 to ADM-08, ADM-10 |
| Exclusions | Intervention suggestions (TCH-07) unless evidence supports them; any view of one student's work or conversations; break-glass access |
| Acceptance | AC-W08-* |
| Security | Row-level security on learner tables before the first cross-user read; role and consent matrix tests; groups under 10 suppressed; audit of every cross-user read; MFA for staff |
| Performance | Cohort views within the synchronous budget for 60-student cohorts |
| Evaluation | Usability sessions with at least three teachers |
| Testing | E2E J7, J8; authorisation matrix; export content checks |
| Human gate | School partner review of teacher views; legal review of teacher access to student data |
| Decisions expected | Whether results of work a teacher assigned may be shown per student (needed for TCH-08) |
| Rollback | Teacher features per school flag |

## W09 Advanced RAG, AI evaluation and performance optimisation

| Field | Content |
|---|---|
| Scope | Experiments RAG-01 to RAG-18 as prioritised by W04 results; inference service ([ADR 0017](../adr/0017-model-provider-independence.md)); generator and embedding comparisons; full DS-RET and DS-CLAIM; PERF-01 to PERF-03 |
| Dependencies | W04, W05 |
| Deliverables | Promoted pipeline version with its evaluation report; `eval_runs`; admin evaluation view |
| Exclusions | Paid provider runs without an approved cap |
| Acceptance | AC-W09-* |
| Security | Adversarial slice re-run on the promoted pipeline |
| Performance | Answer and retrieval budgets on production-like hardware |
| Evaluation | Frozen test sets once per promotion; paired comparisons with the previous pipeline |
| Testing | Provider interface contract tests; regression sets |
| Human gate | Teacher-rated correctness on DS-ANS; owner approves any provider change |
| Decisions expected | Generator and hosting of inference |
| Rollback | Pipeline version switch |

## W10 Production hardening, privacy, security and scalability

| Field | Content |
|---|---|
| Scope | Containers, staging and production environments, proxy, backups and restore drill, monitoring and alerts, runbooks, DAST, rate limits, export (ADM-06), retention jobs, load and burst tests, repository protections, incident and safeguarding procedures |
| Dependencies | W08, W09 |
| Deliverables | ADM-07, ADM-09, ADM-11, ADM-12; [15](15-DEPLOYMENT-AND-OPERATIONS.md) implemented |
| Exclusions | Public launch |
| Acceptance | AC-W10-* |
| Security | DAST clean of high findings; secrets audit; dependency and image scans; restore drill |
| Performance | Capacity targets for the pilot ([12](12-PERFORMANCE-AND-SCALABILITY.md#capacity-targets)) |
| Evaluation | Full evaluation on production hardware |
| Testing | Chaos checks: model service down, database failover to backup, proxy restart during streams |
| Human gate | Owner approves hosting and data residency; legal approves retention periods |
| Decisions expected | Provider, region, observability stack |
| Rollback | Previous image tag; restore from backup rehearsed |

## W11 Independent final audit and production release

| Field | Content |
|---|---|
| Scope | Independent security review and penetration test; independent AI evaluation with a fresh unseen set built outside the core team; accessibility audit; legal and safeguarding sign-off; pilot launch with selected schools |
| Dependencies | W10 |
| Deliverables | Audit reports with remediation; release notes; pilot plan |
| Exclusions | Open public launch unless all gates pass and the owner decides |
| Acceptance | AC-W11-* |
| Security | No open critical or high findings |
| Performance | Pilot SLOs monitored for two weeks before widening |
| Evaluation | Independent results published to the owner with denominators and intervals |
| Testing | Full regression on production |
| Human gate | Owner release decision with all sign-offs attached |
| Rollback | Feature flags off; previous release; pilot pause procedure |

## Sizing

Effort depends on team size, which is not fixed. The relative size of each phase, for planning only: W01 M, W02 M, W03 L, W04 L, W05 L, W06 M, W07 M, W08 L, W09 L, W10 M, W11 M (S, M, L in increasing order). Each phase report re-estimates the rest.
