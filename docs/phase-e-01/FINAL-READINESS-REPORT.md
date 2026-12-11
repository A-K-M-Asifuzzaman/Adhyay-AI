# Phase E-01 final readiness report

**Verdict: `PHASE_E_01_AWAITING_INDEPENDENT_REVIEW`**

The review package is complete. Claude's own re-verification of the R5 evidence passes. The trace defect is fixed without changing any decision. Activation is prepared but not performed. The verdict cannot be "ready for authorised activation" until someone independent of the implementation approves the evaluation, and the owner approves the runtime budget and authorises activation.

## Commits

| Commit | Content |
|---|---|
| `82db64dda668f4b53bec54a6385a34d699b5a15e` | R5 head (baseline; unchanged) |
| `75b662b5bea9ffaff59150cf0f9b7ee99bdaaf43` | Each verification record is bound to its own call (`judge_traced`); E3 runner uses immutable IDs; concurrency regression tests |
| `458c9e3496e81ec4db3abb17392d844c4c7c5b15` | E3 runner records each turn's own generation usage; no cap default in code; offline R5 evidence verifier and its evidence |
| `ef847d8b4b59d4678dd38830ac2eaef1c90972d0` | Presentation and viva notes updated with the R4/R5 facts |
| (this commit) | The seven Phase E-01 documents |

Branch `feature/phase-e-01-review-preparation`. Nothing pushed, merged or deployed. No paid call, no NCTB processing, no grant change, no key rotation.

## Test results (actual)

| Suite | Result |
|---|---|
| Backend (`pytest`, disposable database `adhyay_e01_test`) | **789 passed** (777 at R5 plus 12 new trace-integrity tests) |
| Ruff check and format; `uv lock --check` | Pass |
| Flutter analyze, format, tests | No issues; **674 passed, 4 skipped** (the opt-in live tests); the golden tests run inside this suite. No mobile code changed. |
| Offline R5 evidence verifier | **61/61 checks pass**; 65/65 with the owner-approved caps supplied at run time |
| Replay of all stored replies (E1 373, E1b 373, E2 174) | **920/920** reproduce their stored verdicts |
| Instructor demo | API 8016 ready (database ok, migrations current); Auth 9199 up; AVD `Adhyay_Demo_Android` present. Not modified. |

## Evidence verified (self-check, not independent)

- **Freeze.** The final-set hash and all 8 frozen file hashes match. No change between the freeze and the E2 record. The final set shares no claim with the development data.
- **All 175 E2 outcomes re-decided.** The acceptance counts, confusion matrix and per-class precision, recall and F1 match the report exactly.
- **Truncated and failed replies.** All are kept in the denominators and none counts as support. The one truncated E2 case cannot change any gate.
- **E3.** 25/25 citations are exact, hash-matched page spans. 32/32 displayed AI sentences re-pass the frozen rule. The classification agrees with the returned answers. Only books with an active grant naming OpenAI were used, and nothing from NCTB.

Details: `EVALUATION-EVIDENCE-VERIFICATION.md`, `TRACE-INTEGRITY-REPORT.md`.

## Remaining blockers before activation

1. **Independent review** of `INDEPENDENT-REVIEW-PACKAGE.md`. Required.
2. **Owner approval of the runtime budget** (`RUNTIME-BUDGET-POLICY.md`; values given to the owner directly), then implementation of the listed gaps:
   - extractive fallback when the budget is exhausted;
   - total ceiling;
   - per-session ceiling;
   - per-learner daily limit;
   - concurrency limit.
3. **Explicit activation authorisation,** and a separate live stack, so the permanent instructor demo is untouched.
4. **Small app change:** show `support_status`, so verified AI explanations and textbook excerpts are labelled differently. Also correct the answer note wording.
5. **Owner decision** on the cost fields inside `docs/qa-01-r5/evidence/e3-records.json` (the no-money rule) and on the 44 local commits authored with a personal email, both before any push.

## Academic delivery

See `ACADEMIC-DELIVERY-CHECKLIST.md`. The outstanding items are team-owned:

- the report's placeholders;
- the Figma file and its View link;
- the signed APK;
- the physical-device run;
- each member's own contributions and reviewed PRs;
- rehearsal.

None of them can be completed by Claude without fabricating evidence.

## Known limitations (unchanged from R5)

- Small, self-authored test sets.
- Rule-layer false contradictions on Bangla number words, synonyms and passive voice.
- Truncation of semantic checks on long excerpts.
- The fallback shows unrelated excerpts.
- Hash-embedder retrieval misses some paraphrases.
- The R5 API key was shared in chat and is not rotated.
