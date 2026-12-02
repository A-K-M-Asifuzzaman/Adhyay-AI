# Finding closure matrix

**Allowed classifications:** Fixed and verified · Partially remediated · Not reproducible · Deferred with justification · Blocked by external requirement.

Commits are on `feature/qa-01-r1-confirmed-remediation`.

## High and Medium

| ID | Severity (QA-01) | Reproduced? | Root cause | Correction | Changed files | Regression evidence | Residual risk | Closure |
|---|---|---|---|---|---|---|---|---|
| H01 | High | Yes: locked and installed certifi 2026.7.22 contained `emSign ECC Root CA - G3` | Stale transitive pin | certifi 2026.10.23 (affected roots absent); OSV check in CI | `uv.lock`, `test_dependency_security.py`, `ci.yml`, `scripts/ci/osv_check.py` | Regression test; OSV query of 168 packages: 0 advisories | The pinned instructor runtime keeps 2026.7.22. Not exploitable there (no outbound TLS); refresh at the next package rebuild. | **Fixed and verified** |
| M01 | Medium | Yes: production registered 1 of 29 operations; body limit demo-only | One `demo_enabled` flag controlled route registration, demo content, the tutor, labelling and request limits | `learning_routes` setting (needs real identity; Firebase in production); body limit everywhere; tutor disabled without a provider; truthful capabilities | `settings.py`, `app.py`, `tutor.py`, `reader.py`, `test_production_capability.py` | 11 tests; mutants N08–N10 killed; N07 equivalent | Production also needs a real Firebase project, HTTPS deployment, rights grants and an approved tutor provider (none authorised) | **Partially remediated:** architecturally prepared, operationally blocked |
| M02 | Medium | Yes: held-out false acceptance 20/27 contradicted | Lexical overlap used as a proxy for support | `claim_check.assess`: rule-based verdicts (numbers/units, negation, opposites and converses, subject–object swap, added universals or causes, new vocabulary) | `claim_check.py`, `grounding.py`, `test_claim_support.py`, fixtures, `scripts/eval/claim_support_eval.py`, `test_rag.py` (fixtures corrected, assertions added) | Held-out (frozen first): 0/27 contradicted, 0/9 insufficient accepted, 11/13 supported accepted; dev 0/34, 0/11, 17/17; mutants N03–N06 killed | Not semantic entailment. Contradictions outside the rule classes could pass. Generative tutoring stays disabled. | **Partially remediated** |

## Low

| ID | Reproduced? | Root cause | Correction | Evidence | Residual | Closure |
|---|---|---|---|---|---|---|
| L01 | Yes (mutant F11 survived) | No test of account switching | `reading_place_isolation_test.dart` (A→B→A; burst switch) | F11 killed by both tests | — | **Fixed and verified** |
| L02 | Yes (M12 survived) | Only excerpts-only grants were tested | `test_citation_limits.py`: below, at and above a limit; code points; Bangla; multi-citation; held quotes | M12 killed | — | **Fixed and verified** |
| L03 | Yes (inspection: silent default `adhyay_test`, no checks before downgrade) | No guard on destructive fixtures | `db_safety.py`: explicit URL; no production; name pattern plus deny-list; local host; ownership marker (empty databases auto-claimed). Same rules in the live Flutter tests. | 16 negative-control tests with sentinel databases; no-URL collection fails; N01 and N02 killed | An operator can still mark a wrong database deliberately | **Fixed and verified** |
| L04 | Yes (instructor API ran from the development checkout) | The session was started from the development tree | Demo now runs `Instructor-Demo/runtime` (516 files byte-identical to `0af21ce`); `PINNED-DEMO-MANIFEST.json`; new launchers | Running API working directory: `…/Instructor-Demo/runtime`; manager status | — | **Fixed and verified** |
| L05 | Yes (CI stale, silent skips, unpinned, goldens never run) | Workflow gaps; no pushes | Workflow: SHA-pinned actions, Tesseract and Poppler, `-rs`, OSV check, `--enforce-lockfile`, macOS golden job | Every CI job reproduced locally (see final verification) | **Never run on GitHub**: no push authorised | **Blocked by external requirement** (remote run); local parity verified |
| L06 | Yes (pytest 8.4.2, GHSA-6w46-j5rx-g56g) | Old development pin | pytest 9.0.3 (only pytest in `uv.lock`) | Backend 671 passed under 9.0.3; OSV clean | — | **Fixed and verified** |
| L07 | Yes (M26 survived) | Untested middleware | `test_request_limit.py`: exact boundary, multibyte, chunked, misleading Content-Length, malformed input | M26 and N08 killed | — | **Fixed and verified** |
| L08 | Yes, natively, on both platforms (after the reader's Warm paper) | No app-level overlay style; the last app bar's request persisted | `AnnotatedRegion` at the app root, derived from the theme; any screen's own app bar still decides | Native before and after on the iOS simulator and an isolated Android emulator, across 13 steps; widget test fails without the fix | Physical-device check pending | **Fixed and verified** (simulator and emulator) |
| L09 | Yes (observed: START refused while the old emulator ran) | Launcher treated the surviving emulator as a conflict; no supervision | `demo-service.sh` (idempotent; ownership-checked; nohup; supervisor; lock; account export) deployed to the package | Rehearsal 21/21 twice; real recoveries at 17:31 and 22:56 (surviving emulator reused, accounts intact); launchd mode verified on the rehearsal stack | The shell supervisor died in the 22:55 mass kill, so automatic recovery from that event needs the LaunchAgent (`7fbdd6f`, not installed: owner approval). Cause of the deaths undetermined. | **Fixed and verified** (launcher recovery); automatic mass-kill recovery pending owner approval |

## Informational and hypotheses

| ID | Status |
|---|---|
| I01: emulator auth is not a security boundary | By design for the local demo. Production now refuses emulator identity for learning routes too. **Deferred with justification.** |
| I02: undisclosed test renames | R1 reports name-level inventories (0 missing). **Fixed (documentation).** |
| I03: stale `docs/testing.md` | Updated with the R1 counts. **Fixed.** |
| I04: bearer whitespace untested (M21) | Test added; M21 killed. **Fixed and verified.** |
| I05: R2 performance deltas within noise | Needs profile-mode device runs (QA-02). **Deferred with justification.** |
| H1: startup retry with real plugins | Not exercised (needs fault injection after native initialisation). **Not reproducible** in this phase; remains a hypothesis. |
| H2: Android 12 and older snapshots | Only android-36 images installed. **Blocked by external requirement** (device or image). |
| H4: question field under the keyboard | iOS native: field visible above the keyboard. Android: inconclusive (system stylus sheet). **Not reproducible** on iOS. |
