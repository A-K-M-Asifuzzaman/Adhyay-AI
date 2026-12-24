# 17 Risk register

Likelihood (L) and impact (I) are rated 1 (low) to 3 (high); score is L × I. Owners are roles until people are named. The register is reviewed at every phase gate; closed risks stay listed with the evidence that closed them.

## Open risks

| ID | Risk | L | I | Score | Mitigation | Owner | Phase |
|---|---|---|---|---|---|---|---|
| R-01 | NCTB has not granted permission for AI processing, display or redistribution of its textbooks; the web cannot serve them the way the app does | 3 | 3 | 9 | One written request ([14](14-CONTENT-PERMISSIONS-AND-REVIEW.md)); [ADR 0014](../adr/0014-official-textbooks-on-the-web.md) paths that work without a grant; product value from project-written and openly licensed content | Owner | Before W03 |
| R-02 | Public repository with secret scanning, push protection and Dependabot alerts disabled | 2 | 3 | 6 | All three enabled and read back on 24 December 2026; no open secret alerts. Still to do: CI secret scan on the web bundle | Owner | Mitigated |
| R-03 | No branch protection and no reviews: 19 merged PRs with 0 reviews | 3 | 2 | 6 | Both branches protected on 24 December 2026: pull requests, green checks, no force-push, one approval. Administrators can bypass the approval inside a pull request, because there is no active second reviewer yet | Owner | Reduced; review the bypass when a second reviewer is active |
| R-04 | Full answers on official books take 20 to 38 s on the phone, far above the 15 s budget | 3 | 2 | 6 | Progressive verified streaming ([ADR 0012](../adr/0012-progressive-verified-tutor-streaming.md)); generator comparison; inference service; honest progress states | AI lead | W04, W09 |
| R-05 | Answer correctness 73 to 75 % on project-written items; Banglish and maths far lower | 3 | 3 | 9 | Experiments RAG-01 to RAG-18 with frozen sets; ship only measured improvements; abstain rather than guess | AI lead | W04, W05, W09 |
| R-06 | Classroom bursts: 2 active turns per process means 40 students asking together get many 429s | 3 | 2 | 6 | Inference service and more API workers; admission queue sized by measurement; client retry with honest wait message | Backend lead | W09, W10 |
| R-07 | Mobile golden tests fail on `dev` (284 of 285), hiding visual regressions | 3 | 1 | 3 | Fixed in the W00-G01 remediation pull request, which also lists three visual regressions still to fix | Mobile lead | On merge |
| R-08 | Consent and data protection rules for school-age learners in Bangladesh are not confirmed by a qualified reviewer | 2 | 3 | 6 | Legal review before any real student signs up; conservative defaults (minimisation, no tracking, no ads, short retention) | Owner | Before W02 ends |
| R-09 | Scanned maths pages: exercise text is located but rarely solved (0 of 10 in the coverage run) | 3 | 2 | 6 | OCR comparison; transcription confirmation by the learner; abstain with a page link when unreadable | AI lead | W05 |
| R-10 | Model memory: embedder, reranker, NLI and generator share one process; more workers multiply memory | 2 | 2 | 4 | Inference service ([ADR 0017](../adr/0017-model-provider-independence.md)); measured memory per model | Backend lead | W09 |
| R-11 | Single machine and single region: hardware failure takes the service down | 2 | 2 | 4 | Backups with restore drill; documented rebuild; pilot SLO accepts this | Ops | W10 |
| R-12 | Teachers or schools expect to see students' AI conversations, which conflicts with learner trust and minimisation | 2 | 2 | 4 | Owner decided on 24 December 2026: conversations are private and teachers see aggregates only. Say so to schools before a pilot | Owner | W08 |
| R-13 | Hosted AI providers would receive textbook passages or student text without permission | 1 | 3 | 3 | Rights checks before any third-party call (exists); hosted generation off by default; ledger fails closed | AI lead | All |
| R-14 | A prompt-injection or unsafe input produces harmful displayed output to a child | 1 | 3 | 3 | Passages and student text framed as data; claim verification; safety classifier; DS-ADV gate = 0 unsafe outputs | AI lead | W04 |
| R-15 | Web and app drift apart in behaviour because rules live in clients | 2 | 2 | 4 | All rules server-side; both clients generated from the same contract; shared acceptance scenarios | Tech lead | All |
| R-16 | Evaluation sets leak into development and results overstate quality | 2 | 2 | 4 | Frozen test sets with hashes; dev and test split by source; fresh set built outside the core team for W11 | AI lead | W04 onward |
| R-17 | Small team and many phases: scope grows faster than delivery | 3 | 2 | 6 | Strict phase exclusions; review gates; deferred list in [02](02-PRODUCT-REQUIREMENTS.md#out-of-scope-for-30) | Owner | All |
| R-18 | Commit history includes personal email metadata in a public repository | 3 | 1 | 3 | Owner decides whether to keep it; future commits use the noreply address | Owner | Now |
| R-19 | Bangla typography renders badly on low-end Android browsers (conjuncts, line breaking, font loading) | 2 | 2 | 4 | Reading test in W01; subset fonts; system fallback stack; test on a low-end device | Frontend lead | W01 |
| R-20 | Firebase is a single identity provider; outage or policy change locks learners out | 1 | 3 | 3 | Identity behind the `Principal` boundary (exists); provider export plan; status page | Backend lead | W10 |
| R-21 | Open PR #20 (showcase hardening) diverges from `dev` and later conflicts with 3.0 work | 2 | 1 | 2 | Owner decides to merge or close before W01 starts | Owner | Before W01 |
| R-22 | Codegen tools for the TypeScript client are not yet evaluated on this contract | 2 | 1 | 2 | W01 spike compares tools on the real contract; fallback is hand-written types checked by a test | Frontend lead | W01 |
| R-23 | New advisories make the OSV gate fail on unchanged lockfiles (D-09), and with Dependabot off nobody is told until CI runs | 3 | 2 | 6 | Dependabot is on. Upgrades and dated exceptions are in the W00-G01 remediation pull request. The Pillow exception expires on 16 January 2027 | Backend lead | On merge |
| R-24 | Adhyay already stores, displays and offers offline text from official books on the learner-copy basis, which NCTB has not granted and no lawyer has reviewed | 3 | 3 | 9 | Stated plainly in [14](14-CONTENT-PERMISSIONS-AND-REVIEW.md#what-the-code-allows-today); legal opinion; owner decision on offline text; the web uses the official link only until then | Owner | Before any public release |
| R-25 | The way the server establishes that a learner holds a book is under security review | 2 | 3 | 6 | Separate security change; no web feature relies on the basis until the review is closed | Backend lead | Before W02 |
| R-26 | Next.js framework code uses 120 KB of the 150 KB public-page script budget before any Adhyay code | 2 | 2 | 4 | Bundle budget as a required check; stated fallback to Vite ([ADR 0009](../adr/0009-web-frontend-nextjs.md#when-to-fall-back-to-vite)) | Frontend lead | W01 |
| R-27 | Every API request waits on Firebase for the revocation check, and the cost is unmeasured | 2 | 2 | 4 | Measure in W02; short cache only under the limits in [ADR 0011](../adr/0011-browser-authentication.md) | Backend lead | W02 |

## Closed risks

None yet.
