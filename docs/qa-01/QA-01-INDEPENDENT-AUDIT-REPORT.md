# QA-01 independent engineering, security and release-readiness audit

**Engineering verdict: `QA_01_CHANGES_REQUIRED`**

| | |
|---|---|
| Repository | `/Volumes/ssd(mac)2/Adhyay-Workspace/Adhyay-AI-publish` (private) |
| Audited commit | `f362a8c2cf36aa2f037136608a461a6c28a398cf` (`feature/ui-07-final-quality-assurance`) |
| Audit branch | `audit/qa-01-independent-release-review`, created at the audited commit. Documentation only; no production change. |

**Separate decisions:** academic submission **not ready**; physical-device verification **pending**; NCTB activation **not authorised**; public release **blocked**. See [RELEASE-GATE-MATRIX.md](RELEASE-GATE-MATRIX.md).

An engineering approval, when given, does not authorise activating NCTB content or releasing the app publicly.

## How the audit worked

Earlier reports were treated as claims. The audit worked in the following isolated environments:

| Environment | Purpose |
|---|---|
| Worktree `Adhyay-AI-qa01` | Mutation testing and documents |
| Worktree `Adhyay-AI-qa01-live` | A clean copy at the audited commit for the live stack |
| Databases `adhyay_qa01_*` | Disposable audit data |
| Ports 8000 / 9099 | The audit's own API and Auth Emulator |

The instructor demonstration (8016/9199, `adhyay_instructor_ui06r3`, its simulator and emulator) was **not touched**. The audit verified afterwards that its processes kept their identities and stayed ready. All content was self-authored demonstration material; all learners were synthetic; no paid API was called; nothing was pushed.

The audit then did the following:

1. **Baseline verified:**
   - HEAD exactly `f362a8c`, clean;
   - visibility `PRIVATE`;
   - `1f13365`, `d83ed8d`, `7d4656c` and `0af21ce` are ancestors;
   - remote has only `dev` and `main`;
   - 25 references recorded before the audit.
2. **Suites reproduced** from machine-readable output (see [TEST-INVENTORY-VERIFICATION.md](TEST-INVENTORY-VERIFICATION.md)).
3. **Source reviewed:** authentication, the settings guards, the app factory, the rights engine, the tutor (generation, recheck, replay, metering), practice and grading, the reader, citations, PDFs and offline packs, progress, client lifecycle privacy, offline ledgers, sign-out, startup, and build configuration ([ARCHITECTURE-REVIEW.md](ARCHITECTURE-REVIEW.md)).
4. **Adversarial runs:**
   - 39 controlled mutants (28 backend, 11 client);
   - the four opt-in live tests;
   - 19 HTTP probes, including concurrent submissions and idempotency races, cross-account access, forged and expired emulator tokens, prompt injection, oversized bodies and live withdrawal;
   - grounding probes;
   - a status-bar harness;
   - a production-configuration probe ([ADVERSARIAL-TEST-RESULTS.md](ADVERSARIAL-TEST-RESULTS.md)).
5. **Dependency advisories** queried at OSV for all 168 locked packages; secrets scanned in the tree and the entire history ([DEPENDENCY-SECURITY-REVIEW.md](DEPENDENCY-SECURITY-REVIEW.md)).
6. **Academic deliverables** checked against what exists ([ACADEMIC-READINESS-REVIEW.md](ACADEMIC-READINESS-REVIEW.md)).
7. **UI quality:**
   - the 33 actual UI-07 captures inspected as images;
   - status-bar and keyboard harnesses on the real app ([UI-QUALITY-REVIEW.md](UI-QUALITY-REVIEW.md)).
8. **Remediation proposals,** ordered by risk ([PRIORITIZED-REMEDIATION-PLAN.md](PRIORITIZED-REMEDIATION-PLAN.md)). Handover documents are in [`../handover/`](../handover/).

## Claims checked

| Claim | Result |
|---|---|
| 669 Flutter passes, 4 skips | **Reproduced** (669 passed, 4 skipped, exit 0) |
| 189 goldens, counted within the 669 | **Reproduced** (189 tagged; 480 + 189 = 669) |
| 615 backend passes | **Reproduced** (615 passed, 0 skipped, exit 0) |
| Four local live checks | **Reproduced** on an audit-only stack (4 passed) |
| Riverpod 3.5.0 lock fixes the overlay assertion | Lock entries verified; regression test present and passing. The upstream root cause was not re-derived. |
| Security baseline preserved | Every live and HTTP probe of rights, withdrawal, isolation and assessment integrity passed. 35 of 39 mutants were detected. Of the 4 survivors, 3 are test gaps on correct code and 1 is near-equivalent. |
| "No baseline test missing" (UI-02) | **Partly accurate.** Nothing was silently dropped, but six tests were renamed without disclosure (QA01-I02). |
| Instructor session runs the pinned package | **Not accurate.** It runs from the development checkout (QA01-L04); the backend code is identical today. |
| Dark iOS Teacher status-bar issue | **Confirmed from actual captures, on iOS and also Android** (QA01-L08). Flutter's requested style is correct; the native root cause is not yet identified. |
| Academic checklist (UI-07) | **Accurate:** debug-signed APK, no Figma link, 16-page report, single-contributor history, no reviewed PRs |

## Findings

Full detail, reproduction steps and regression tests are in [SECURITY-FINDINGS.md](SECURITY-FINDINGS.md).

| ID | Severity | Title |
|---|---|---|
| QA01-H01 | **High** | `certifi` 2026.7.22 trusts compromised emSign intermediates; affects production TLS for Firebase key fetches and OpenAI |
| QA01-M01 | **Medium** | The learning API exists only in demo mode; production registers 1 of 29 operations, and the body limit is demo-only |
| QA01-M02 | **Medium** | Grounding accepts negated or reversed model claims (dormant until generative tutoring is enabled) |
| QA01-L01 | Low | No test protects reloading the reading place on account change (mutant F11 survived) |
| QA01-L02 | Low | No test protects the per-excerpt limit on citations under whole-page grants (M12 survived; regression test written and verified) |
| QA01-L03 | Low | Destructive backend test fixtures have no database-name guard on a server shared with the demo database |
| QA01-L04 | Low | The instructor session runs from the mutable development checkout |
| QA01-L05 | Low | CI gaps: no run since 28 Nov, silent OCR skips, goldens never in CI, unenforced Flutter lock, tag-pinned actions |
| QA01-L06 | Low | `pytest` 8.4.2 tmpdir advisory (development only) |
| QA01-L07 | Low | No test protects the 16 KiB request-body middleware (M26 survived; behaviour verified correct) |
| QA01-L08 | Low | Dark status-bar icons over dark AI Teacher screens after text input (actual iOS and Android captures) |
| QA01-L09 | Low | Instructor launcher cannot recover a half-failed session (observed; API restored from the pinned package, accounts preserved) |
| QA01-I01 to I05 | Info | Emulator auth is not a security boundary; undisclosed test renames; stale `docs/testing.md` counts; bearer-whitespace check untested (M21, near-equivalent); UI-06-R2 percentage claims within noise |

No Critical finding. No exploitable defect was found in the delivered demonstration configuration.

## Why `CHANGES_REQUIRED`, not `APPROVED`

- **QA01-H01:** a High-rated advisory sits on the dependency path every production deployment would use for authentication.
- **QA01-M01:** the production configuration cannot serve the application.
- **QA01-M02:** must be closed before generative tutoring.

None needs a redesign. The three test gaps (L01, L02, L07) should be closed at the same time, because they protect account-isolation and rights terms.

**Not a reason for the verdict:** the code's security properties held well. Rights, withdrawal, isolation and grading survived every probe, and the suite detected 35 of 39 deliberate weakenings. The 4 survivors expose no live defect.

## Prioritised remediation plan

| # | Finding | Change | Effort | Verification |
|---|---|---|---|---|
| 1 | H01 | `uv lock --upgrade-package certifi` (≥ 2026.10.18); add an OSV check of both lockfiles to CI | Small | OSV query clean; backend suite passes |
| 2 | M01 | Register the learning handlers whenever authentication is configured; keep demo content and the deterministic tutor behind the demo flag; apply the body limit unconditionally; document the production posture | Medium | Test: production config registers every learning operation; 20 KB POST → 422; full suites |
| 3 | M02 | Before enabling the OpenAI tutor, add a polarity, comparative and antonym guard (English and Bangla) or an entailment step; otherwise present `model_cited` claims as unverified paraphrase | Medium | Negation and reversal cases return False; grounding suite passes |
| 4 | L01, L02, L07 | Add the account-switch reading-place test, `test_qa01_gaps.py`, and a padded-body test like `body_limit_probe.py` | Small | Mutants F11, M12 and M26 are killed |
| 5 | L03 | Database-name guard in the destructive fixtures | Small | Fixture refuses a demo database name |
| 6 | L04 | Restart the instructor session from the pinned package before the assessed demo; correct the guide | Small | API's working directory inside `Instructor-Demo/runtime` |
| 7 | L05, L06 | Install Tesseract and Poppler in CI; macOS golden job; `--enforce-lockfile`; SHA-pin actions; pytest ≥ 9.0.3; run CI before merging | Small–medium | Green CI on the integrated branch |
| 8 | L08 | Shell-level `AnnotatedRegion` from the theme brightness; re-assert after the keyboard hides | Small | Native capture after typing shows light icons |
| 9 | H1, H2, H4 | Confirm or dismiss on an audit simulator or device | Small | Recorded evidence |

The academic and release gates (signed APK, Figma link, report length, real team contributions and reviews, physical-device profiling and spoken accessibility, production Firebase and HTTPS backend) are owner and team actions. They are not engineering remediation, and this audit does not perform them.

## Restrictions honoured

- No production code changed.
- The audit branch adds documents and audit scripts only.
- Every mutant was reverted, and each harness checks the tree is clean.
- No feature work, no NCTB processing, no paid calls, no production services.
- No push, merge, deployment, visibility change or history rewrite.
- The instructor demonstration was not interrupted.
- The audit did not begin remediation.
