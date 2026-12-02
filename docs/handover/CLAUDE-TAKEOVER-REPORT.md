# Claude Code takeover report

**Date:** 2 December 2026. **Taken over at:** `f362a8c` (`feature/ui-07-final-quality-assurance`).

**Audit branch:** `audit/qa-01-independent-release-review`. It adds documents and audit scripts only.

**Verdict of the first assignment (QA-01): `QA_01_CHANGES_REQUIRED`**

## What was done

1. **Repository verified:**
   - correct checkout and remote;
   - HEAD exactly `f362a8c`, worktree clean;
   - visibility private;
   - remote has `dev` and `main` only, so nothing was pushed;
   - all 25 local references preserved;
   - repository-level no-reply identity;
   - no existing `CLAUDE.md`.

   The older `Adhyay-AI-claude` checkout was not used.
2. **Instructor demonstration located and protected** (API 8016, Auth 9199, database `adhyay_instructor_ui06r3`, iOS Simulator and Android emulator). The audit never stopped it or used it for tests. Its API, which ran from the development checkout (QA01-L04), **stopped on its own** some time after 14:58 (no shutdown in its log; cause unknown). The documented START launcher then could not recover it while the old emulator was running (QA01-L09). The API was restored at 16:48 from the **pinned package runtime**, reusing the live emulator, database and accounts. Both apps reconnected, still signed in.
3. **Isolated audit environment:**
   - worktrees `Adhyay-AI-qa01` (audit branch) and `Adhyay-AI-qa01-live` (a clean copy for the live stack, removed afterwards);
   - disposable databases `adhyay_qa01_*` (dropped afterwards);
   - API on 8000 and Auth Emulator on 9099 (stopped afterwards).
4. **QA-01 independent audit completed:**
   - reproduced every suite;
   - 39 security mutants;
   - 19 HTTP probes;
   - grounding, status-bar and keyboard probes;
   - OSV dependency query;
   - secret scan of the tree and all history;
   - source review;
   - the 33 UI-07 captures inspected as images;
   - the R2 performance methodology;
   - NCTB inventory figures (from manifests only);
   - academic deliverables;
   - a check for a physical device.
5. **Documentation created:**
   - eleven QA-01 documents in `docs/qa-01/`, with scripts and raw results in `docs/qa-01/adversarial/`;
   - three handover documents in `docs/handover/`;
   - the repository `CLAUDE.md`.

## What the takeover found

### Claims that held

| Claim | Reproduced |
|---|---|
| 669 Flutter tests passed | Yes |
| 189 goldens, inside the 669 | Yes |
| 615 backend tests passed | Yes |
| Four live checks passed | Yes |
| Static checks and locks clean | Yes |
| Riverpod 3.5.0 lock with a regression test | Yes |
| Rights, withdrawal, isolation, grading and lifecycle-privacy controls | Held under every probe; 35 of 39 mutants detected |
| Photo Question is local-only (no vision) | Matches the code and the UI text |
| Progress is counts only, not mastery | Matches server and UI |
| NCTB figures (162 / 99 / 24,629 / 90,044) | Consistent across manifests; human-verified books: 0 |

### Claims corrected

| Claim | Correction |
|---|---|
| Instructor session runs the pinned package | It runs from the development checkout (QA01-L04) |
| "No baseline test missing" (UI-02) | Six renames were not disclosed (QA01-I02) |
| R2 "+5.7 % warm / −23.7 % cold" | Within noise: n = 5, single cold samples, exit-1 baseline (QA01-I05) |
| "Minor dark iOS Teacher status bar" | Also on Android. Flutter requests the correct style, so the cause is native and still to be traced (QA01-L08). |
| README "Download → Releases" | There are no releases |

### Findings

Full detail is in `docs/qa-01/SECURITY-FINDINGS.md`. There are none at Critical.

| Severity | Finding |
|---|---|
| High | **H01:** `certifi` trusts compromised CA intermediates on the production TLS path |
| Medium | **M01:** the learning API exists only in demo mode; production registers 1 of 29 operations, and the body limit is demo-only |
| Medium | **M02:** grounding accepts negated or reversed generated claims (OpenAI path; dormant) |
| Low | **L01** reading place on account switch untested (F11) |
| Low | **L02** citation excerpt limit untested (M12; regression test written and verified) |
| Low | **L03** destructive test fixtures unguarded |
| Low | **L04** demo runs from the development checkout |
| Low | **L05** CI gaps (no CI since 28 Nov) |
| Low | **L06** pytest advisory |
| Low | **L07** body-limit middleware untested (M26) |
| Low | **L08** status bar |
| Low | **L09** instructor launcher cannot recover a half-failed session (observed during the takeover; API restored) |
| Informational | I01–I05 |
| Hypotheses | H1 startup retry with real plugins; H2 Android < 33 snapshots; H4 Android composer under the keyboard (not reproduced) |

## Status lines

| Area | Status |
|---|---|
| Engineering | `QA_01_CHANGES_REQUIRED` (Wave 1 of the remediation plan) |
| Instructor demo | **Ready** (emulator-based). The API now runs from the pinned package; the Auth Emulator is still the original process. Keep both Terminal windows open. |
| Academic submission | **Not ready:** debug-signed APK, no Figma link, report 16/15 pages, single-contributor history, no reviewed PRs |
| Physical devices | **Pending;** no phone connected |
| NCTB activation | **Not authorised** |
| Public release | **Blocked** |

## Recommended next phase

**QA-01-R1**, limited to the owner-approved items in `docs/qa-01/PRIORITIZED-REMEDIATION-PLAN.md`:
1. Wave 1: H01, M01, M02.
2. Wave 2: the L01, L02 and L07 test gaps and the L08 status bar.

Then **QA-01-R2** independent re-verification. Nothing has been started.
