# QA-01-R3 final closure report

**Verdict: `QA_01_R3_CHANGES_REQUIRED`**

**One change is required:**
- **What:** the claim validator (M02) fails two of the three acceptance criteria that were fixed before its one-time unseen evaluation.
- **Effect on the demo:** none. It does **not** affect the private instructor demonstration, where the AI Teacher answers only with exact cited excerpts (checked by equality, not by this validator).
- **What it blocks:** live generative answers (Phase E).

Everything else in scope was fixed and verified.

**Who verified what:**
- **Implementation and verification:** Claude. This is **not** an independent approval.
- **QA-01-R2 evidence:** also produced by Claude (`RECOVERED-INDEPENDENT-EVIDENCE.md`).

## Commits

**Branch:** `feature/qa-01-r3-targeted-closure`, from QA-01-R2 `64085bd`.
- **Code-freeze commit (all suites):** `e2f381e8b87a61b18cb6445861c16475143fe461`.
- **Later commits:** documentation and evidence only.

| Commit | Change |
|---|---|
| `7d6fa5b` | Final unseen claim set frozen before any validator change |
| `ab096ee` | R2-01: the test-database guard judges the database actually reached |
| `94a3d6c` | Forged token without Firebase credentials: 401/503, never 500 |
| `b6ac261` | Clause-level claim validator; D1–D7 |
| `ece37e1` | BM25 on content words (cause of the journey stop) |
| `e169e3e` | Exact-marker test (kills R2-05) |
| `062f39c`, `c8b628c` | Unseen protocol frozen: validator hashes and criteria |
| `e2f381e` | STOP holds under a launchd-run supervisor |

**R2 audit:** `audit/qa-01-r2-independent-remediation-verification` at `b5ed27e`, verdict `QA_01_R2_CHANGES_REQUIRED`.

## Finding status

| Finding | Status | Evidence |
|---|---|---|
| R2-01 database URL redirect | **Fixed and verified.** 14 tests failed before and pass after; the 16 R2 attacks behave as expected. | `DATABASE-SAFETY-CLOSURE.md` |
| Firebase HTTP 500 (pre-existing) | **Fixed and verified.** M21–M24 still killed. | `test_production_capability.py` |
| Launchd STOP undone (R1 `7fbdd6f`) | **Fixed and verified** on a disposable stack | `DEMO-RELIABILITY.md` §4 |
| Journey stop ("From 2 pages") | **Fixed at the cause** (retrieval). Assertion unchanged; iOS and Android journeys pass. | `NATIVE-VERIFICATION.md` |
| R2-05 test gap | **Fixed** | `test_db_safety.py` |
| M02 validator D1–D7 | **Improved, not closed.** Unseen: 6/46 contradicted and 0/16 unsupported accepted, 21/40 supported accepted (R1 on the same set: 14/46, 1/16, 18/40). Criteria: contradicted ≤ 5% **FAIL**; unsupported ≤ 10% PASS; supported ≥ 60% **FAIL**. | `RAG-RELIABILITY-REPORT.md` |
| M02 D8 (paraphrase) | Open. A semantic layer was evaluated (local 2B model): it rescues paraphrases but admits 6/22 unsupported claims, so it is not adopted. | same |
| Verbatim generated quotes (found in R3) | Open. 19 of 122 demo blocks are rejected when a block is compared with itself (R1: 18). This affects only future generated answers. Fix: accept a claim that exactly equals a whole cited sentence. | same |
| SIGBUS demo crashes | **Cause located, not proven.** First instruction of psycopg's `PGconn.socket` getter, code page loaded from the external USB SSD, under extreme memory pressure. Recovery verified; mitigations are owner decisions. | `DEMO-RELIABILITY.md` |
| Android AVD | **Recovered.** Non-destructive stable clone `Adhyay_Demo_Android`; original untouched. | `NATIVE-VERIFICATION.md` |

## Test results at `e2f381e`

| Suite | Result |
|---|---|
| Backend: `uv sync --locked`, `make check` (ruff, format), `uv lock --check`, OpenAPI drift | All clean |
| Backend pytest (disposable `adhyay_r3_final_test`) | **707 passed, 0 skipped, 0 failed.** R1 had 671; 0 removed, 36 added: 19 database safety, 13 claim support, 3 production capability, 1 RAG. |
| Flutter: pub get (enforced lockfile), l10n, format (151 files), analyze | All clean |
| Flutter test (all) | **674 passed, 4 skipped** (the opt-in live tests); 0 removed against R1 |
| Goldens | **189 passed** (included in the 674) |
| Live Flutter tests (disposable stack, marked database) | **4/4** |
| Native authenticated journey, iOS (iPhone 17 Simulator, isolated) | **Pass**, 15/15 phases |
| Native authenticated journey, Android (isolated AVD clone) | **Pass**, 15/15 phases (second attempt; the first was blocked by a system dialog) |
| Demo rehearsal (disposable) | 21/21; progress survives recovery; STOP holds under launchd mode |
| Backend mutants (R2 run at `e02af87`) | 50/55: original 28/28; R1-new 9/10 (N07 equivalent, 216 configurations); R2 13/17 |
| R2 survivors re-checked at R3 | R2-05 killed (`e169e3e`); R2-13 killed; R2-12 near-equivalent; R2-14 equivalent in effect (dead check) |
| R3 claim-validator mutants (targeted: claim, RAG and grounding tests) | 11/12 killed. R3-C11 (subject inheritance) survives; it is redundant with clause scoring. |
| Flutter mutants (original F01–F11 + R2-F1) at `e2f381e` | **12/12 killed** (F01–F11 11/11; R2-F1, the status-bar fallback, killed by `status_bar_test`). Baseline 485 passed + 4 skipped (goldens excluded); worktree clean afterwards. **Original 39:** 28 backend (at `e02af87`; M21–M24 re-checked at R3) + 11 client (at `e2f381e`) = **39/39**. |
| Unseen RAG evaluation (one run) | See the M02 row |
| OSV (R2, 3 Dec 2026) | 168 packages, 0 advisories; the lockfiles have not changed since |

## Remaining blockers

**Live RAG integration (Phase E):**
1. Written NCTB authorisation, then recorded grants and human-reviewed text. Without it, use the self-authored demo books.
2. Approval of a generation provider:
   - **paid:** key, cap and verified price; or
   - **local:** a session with the demo stopped. On this host, loading even a 2B model drove swap to its limit.
3. The validator reliability gate:
   - contradiction acceptance on unseen data must fall from 13% to at most 5%, without rejecting good answers;
   - needs D8 paraphrase handling (a stronger local judge such as the 9B model, evaluated on **new** unseen data);
   - needs the verbatim-sentence rule;
   - needs number-as-entity and role handling (u016, u024, u055, u058, u082, u088).
4. Permission before any textbook text is sent to an external embedding or generation service.

**Academic delivery:**
1. A team-signed APK. The current APK is signed with the Android Debug certificate.
2. A Figma View link (none exists).
3. The final report cut from 16 to at most 15 pages.
4. Genuine teammate contributions. GitHub has one collaborator; the log has two author-name spellings.
5. Genuine reviewed pull requests. One PR is open, with 0 reviews.
6. Demo and viva rehearsal, including Android on `Adhyay_Demo_Android`.
7. A physical-device check.
8. A push, so that CI runs remotely (not authorised in this phase).

## Instructor demonstration

| Item | State |
|---|---|
| API | Ready on 8016, from the pinned runtime |
| Supervisor | Running |
| Auth Emulator | 9199; accounts kept since 2 Dec |
| iOS simulator | "Adhyay UI-06 Audit Phone" booted |
| Android | Not running; ready as `Adhyay_Demo_Android` |
| Pinned package | Unchanged. No R3 code was deployed into it, and no LaunchAgent was installed. |

**Before the session:**
- close other heavy applications;
- keep local models off;
- consider moving the runtime's venv to the internal disk (owner decision).
