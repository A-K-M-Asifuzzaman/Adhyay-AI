# Phase E-03 academic release report

**Verdict: `PHASE_E_03_READY_PENDING_OWNER_ACTIONS`**

Everything that can be done without the team's signing key, real team information, external links, an independent reviewer or your authorisation is complete. The evaluated RAG architecture is unchanged.

## Commits

Branch `feature/phase-e-03-academic-release`, from `6245e33`; nothing pushed.

| Commit | What |
|---|---|
| `2f793bd` | Isolated academic-demo release build: own ID and label, loopback-only cleartext, test auth only for `demo-` projects |
| `5f8ef6d` | Launcher: Python environment on the internal disk (opt-in), keep-awake tied to the supervisor; `verify-apk.sh` |
| `26e4c32` | Figma: the diamond-knot marker restored, in Aurora colours (an E-02 statement corrected) |
| `d9797aa` | 22 current Android screenshots from the academic-demo release artefact |
| `fd6654f` | Launcher: preflight-gated live stack (`ADHYAY_DEMO_LIVE_ENV`), never on the instructor profile, key isolated |
| `e895f88`, `f1d588c` | Release snapshots leave out the unsanitised R5 records and are scanned (final implementation commit `f1d588c7af898288a0d2d491dff4dc40a681c737`) |
| `fb08e8e` | Report: current screenshots, architecture, test results, review history; title page plus 15 pages |
| `8f4462a`, `0a9cb94` | Figma navigation, states and assembly order; demo-script corrections; team acceptance criteria |
| this commit | The six Phase E-03 documents and the checkpoint |

## Tests at the final implementation commit

| Suite | Result |
|---|---|
| Backend (pytest) | **840 passed** |
| Ruff check and format; `uv lock --check` | Pass |
| Offline R5 evidence checker | **61/61** |
| Flutter analyze and format | No issues |
| Flutter tests | **703 passed**, 4 skipped (opt-in live) |
| Demo launcher rehearsal (isolated stack, internal-disk environment) | **21/21**, run twice |
| Live-stack gates (dummy key, no question asked) | Instructor refused; insecure or in-repository file refused; failed preflight blocks the start; passed preflight starts; rollback works; key in no log; 0 ledger rows |
| Academic-demo release artefact on the Android 16 emulator | Full journey passed; the normal release with the same settings refused test auth and sent nothing |
| Snapshot scan | HEAD passes; a 28-Nov commit with spend fails (negative control) |

RAG decision logic was not modified: no change to `semantic_verifier.py`, `claim_check.py`, `grounding.py`, prompts, models, retrieval, thresholds or authorisation in this phase.

## Deliverables

| Requirement | Where | State |
|---|---|---|
| Signed academic-demo APK | `SIGNED-DEMO-BUILD.md` | Configured and verified on a debug-signed TEST artefact. **Signing needs your key** |
| Demo reliability | `DEMO-STABILITY-REPORT.md` | Findings separated into confirmed and hypothesis; migration rehearsed; **instructor migration needs your authorisation** |
| Screenshots | `docs/screenshots/e03-android-academic-demo/` | 22 Android captures. iOS was not recaptured (no UI driver on the simulator in this phase; earlier iOS runs remain in `docs/screenshots/ios/`, pre-Aurora) |
| Report | `docs/report/` | Updated; 13 placeholder lines remain for real people and links |
| Figma-ready package | `docs/design/figma/` | Specification with inventory, tokens, type, spacing, components and states, navigation, AI Teacher states and an assembly order. **No Figma integration, so no file and no link** |
| Reviewer handoff | `INDEPENDENT-REVIEW-HANDOFF.md` | Ready; approval pending |
| Live activation | `LIVE-ACTIVATION-PREFLIGHT.md` | Prepared and gated; **off** |
| Privacy | `.gitattributes`, `scripts/privacy/release-snapshot.sh` | The current tree still **tracks** the unsanitised R5 records (history unchanged); snapshots exclude them. History remediation: `docs/phase-e-02/REPOSITORY-PRIVACY-REPORT.md` |
| Team assignments | `docs/course/TEAM-TASKS.md` | Tasks and acceptance criteria per kind of work |

## Unresolved defects

1. **Extractive refusal.** "Why is the sky blue?" returns water-cycle passages on the Science and Maths book (word overlap). This predates this phase and was not fixed, because retrieval is frozen. The demo script now uses a question that refuses.
2. **Practice coverage.** Practice questions exist only for the Water changes book (instructor and rehearsal databases). The demo script says so.
3. **Instructor API stops.** The cause is not proven, and the supervisor's silent exit is unexplained. The mitigation awaits authorisation.
4. Known since R5: rule-layer false contradictions; truncation on long excerpts; unrelated excerpts in the fallback.
