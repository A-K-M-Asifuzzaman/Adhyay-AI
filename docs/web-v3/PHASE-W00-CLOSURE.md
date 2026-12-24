# W00 phase closure

| Item | Value |
|---|---|
| Phase | W00 Foundation, system audit and master architecture |
| Date | 24 December 2026 (Asia/Dhaka) |
| Baseline | `dev` at `5ad28fb` |
| Branch | `feature/web-v3-w00-architecture` |
| Status | Independently audited on 24 December 2026; changes were requested and made. Waiting for a closure review, a person's acceptance of the ADRs and the owner decisions below |

## Deliverables

| Deliverable | Location |
|---|---|
| Executive vision | [00](00-EXECUTIVE-VISION.md) |
| Existing system audit with component classification | [01](01-EXISTING-SYSTEM-AUDIT.md) |
| Product requirements (modules A to H, cross-cutting, out of scope) | [02](02-PRODUCT-REQUIREMENTS.md) |
| Competitive positioning | [03](03-COMPETITIVE-POSITIONING.md) |
| System architecture | [04](04-SYSTEM-ARCHITECTURE.md) |
| Data architecture | [05](05-DATA-ARCHITECTURE.md) |
| API contracts | [06](06-API-CONTRACTS.md) |
| Advanced RAG architecture and experiment plan | [07](07-ADVANCED-RAG-ARCHITECTURE.md) |
| Adaptive learning architecture | [08](08-ADAPTIVE-LEARNING-ARCHITECTURE.md) |
| Web information architecture, routes and journeys | [09](09-WEB-INFORMATION-ARCHITECTURE.md) |
| Design system strategy | [10](10-DESIGN-SYSTEM-STRATEGY.md) |
| Security, privacy and threat model | [11](11-SECURITY-PRIVACY-THREAT-MODEL.md) |
| Performance and scalability | [12](12-PERFORMANCE-AND-SCALABILITY.md) |
| Testing and AI evaluation | [13](13-TESTING-AND-AI-EVALUATION.md) |
| Content permissions and review | [14](14-CONTENT-PERMISSIONS-AND-REVIEW.md) |
| Deployment and operations | [15](15-DEPLOYMENT-AND-OPERATIONS.md) |
| Implementation roadmap W00 to W11 | [16](16-IMPLEMENTATION-ROADMAP.md) |
| Risk register | [17](17-RISK-REGISTER.md) |
| Acceptance criteria and quality gates | [18](18-ACCEPTANCE-CRITERIA.md) |
| Baseline evidence | [evidence/W00-BASELINE.md](evidence/W00-BASELINE.md), [load output](evidence/load-model-free-5ad28fb.json) |
| Architecture decision records | [ADR index](../adr/README.md), ADRs 0009 to 0018 (all Proposed), [review packet](../adr/REVIEW-PACKET-0009-0018.md) |

## Evidence produced in W00

All on 24 December 2026, at `5ad28fb`, on the development machine (Apple M3 Pro, 18 GB).

- Backend: 1,455 tests passed, 0 failed, 0 skipped. Lint, format, OpenAPI validity and drift checks pass.
- Mobile: 671 passed, 4 skipped; analyze and format clean. Goldens were not run locally; CI shows 1 passed and 284 failed.
- CI on the W00 branch: backend tests 1,454 passed and 1 skipped, but the backend job fails at the OSV step because of three advisories published after the last `dev` run (D-09). Mobile passes; goldens fail as on `dev`.
- Model-free multi-user load at 1, 5, 10 and 20 learners: no unexpected statuses, full learner isolation, cross-account reads denied, turn p95 from 82 ms to 634 ms, queue wait p95 up to 570 ms at 20 learners.
- Web feasibility probes: no CORS on the API, every operation needs a bearer token (so `EventSource` cannot be used), the stream replays a finished turn, the official PDF host does not allow cross-origin reads.

Not measured in W00: real model latency, live generation, phone performance, coverage percentages. Those figures are cited from earlier reports and labelled [R].

## Decisions requested from the owner

| # | Decision | Recommendation | Needed before |
|---|---|---|---|
| 1 | Accept, amend or reject ADRs 0009 to 0018 after independent review | Review all ten; 0009, 0010, 0011, 0015 are needed first | W01 |
| 2 | Enable secret scanning, push protection and Dependabot alerts on the public repository | Enable now | W01 |
| 3 | Protect `dev` and `main` (required checks, one review, no force-push) | Enable now | W01 |
| 4 | Merge or close PR #20 (showcase hardening) | Decide before W01 so 3.0 starts from one baseline | W01 |
| 5 | Send one written permission request to NCTB covering AI processing, display on the web and practice derived from textbooks | Send it ([14](14-CONTENT-PERMISSIONS-AND-REVIEW.md)) | W03 |
| 6 | Whether the learner-provided copy path in [ADR 0014](../adr/0014-official-textbooks-on-the-web.md) may be enabled | Legal opinion first | W03 |
| 7 | Hosting provider and region | Choose by data residency advice and latency to Bangladesh | W10, ideally earlier |
| 8 | Sign-in methods beyond email (phone number, Google) and accounts for students without email | Decide with the school partner | W02 |
| 9 | Consent age, guardian consent flow and the legal reviewer | Appoint a reviewer | W02 |
| 10 | Default answer generator and whether a hosted generator may be used with a cap; whether that amends ADR 0003 | Keep local by default; compare in W09 | W09 |
| 11 | Whether to offer a clearly labelled general-guidance tier when the textbook has no answer (RAG-14) | Not before W09 evaluation | W04 |
| 12 | Whether teachers may ever see AI Teacher conversations | Decided: no (below) | n/a |
| 13 | Analytics: none, or privacy-preserving aggregate analytics without third-party scripts | Aggregate only, self-hosted | W10 |
| 14 | Whether to keep the personal email metadata in published commit history | Keep history; use the noreply address from now on | Any time |
| 15 | Whether the learner-copy basis may stay in use, and whether offline text under it counts as redistribution ([14](14-CONTENT-PERMISSIONS-AND-REVIEW.md#what-the-code-allows-today)) | Get a legal opinion; until then no public release that relies on it | Any public release |
| 16 | Whether teachers may see one student's results on work they assigned | Class-level results only until decided | W08 |
| 17 | Upgrade the Firebase project to Identity Platform, which authenticator-app MFA requires | Upgrade before staff accounts exist | W02 |
| 18 | Agree the budgets and Vite fallback triggers in [ADR 0009](../adr/0009-web-frontend-nextjs.md#performance-budgets) | Agree | W01 |

## Owner decisions received on 24 December 2026

| # | Decision | State |
|---|---|---|
| 1 | The preferred architecture is Next.js and TypeScript, FastAPI, PostgreSQL, Qdrant, Python AI services and hardened Firebase authentication, with the mobile app kept | Direction confirmed. The ADRs stay Proposed until a person accepts them, starting from the [review packet](../adr/REVIEW-PACKET-0009-0018.md) |
| 2, 3 | Enable repository security features and protect `dev` and `main` | Applied and read back on 24 December. Details are in the W00-G01 hardening report |
| 4 | Evaluate PR #20 | Assessed in the W00-G01 hardening report. Merging is still the owner's decision |
| 5, 6 | Redistribution and practice derived from official textbooks stay behind documented permission | Confirmed. Offline text on the learner-copy basis does not clearly fit this and needs decision 15. The request to NCTB and the legal opinion are still open |
| 12 | Student conversations are private by default; teachers see authorised learning aggregates only | Decided; written into ADR 0013 and TCH-11 |
| 14 | History is not rewritten; future commits use the GitHub noreply address | Decided |

Decisions 7 to 11, 13 and 15 to 18 are still open.

## W01 readiness

**W01 is not ready to start.** It can start when all of these are true:

- the W00-G01 remediation (PR #25) is merged with the owner's written approval of the Pillow exception;
- this pull request has passed a closure review and is merged;
- a person has accepted ADRs 0009, 0010 and 0015 and the content security policy part of 0011;
- the owner has decided what happens to PR #20.

The learner-copy security review does not block W01, which shows no book text. It must be closed before W02.

The original entry tasks were (1 and 2 are addressed in PR #25, 3 is done):

1. Recover the mobile golden tests on the CI runner (D-01), so CI is green before web jobs are added.
2. Clear the OSV failure (D-09): upgrade pypdf and transformers, re-run the backend suite, and decide how to handle the pillow advisory until a fix is released.
3. A short spike comparing TypeScript generators on the real contract ([ADR 0015](../adr/0015-contract-first-typescript-client.md)). This needs permission to download the candidate tools from the npm registry.
4. Choose the component primitive library and Bangla interface font through the checks in [10](10-DESIGN-SYSTEM-STRATEGY.md).

The contract and identity verification that W01 needs already exist.

## Limitations

- The audit read the code and re-ran the tests and the model-free load harness; it did not exercise live models, a phone or a browser against the API.
- Recorded quality figures come from project-written evaluation sets that teachers have not reviewed.
- Capacity numbers in [12](12-PERFORMANCE-AND-SCALABILITY.md) are a model built on stated assumptions, not a measurement of classrooms.
- Legal and safeguarding statements are engineering assumptions marked **[review]** until a qualified reviewer confirms them.
- Competitor statements in [03](03-COMPETITIVE-POSITIONING.md) are categorical and were not checked against named products.
