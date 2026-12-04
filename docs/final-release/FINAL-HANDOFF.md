# Final academic release handoff (4 Dec 2026, release candidate 3)

**Status: `RC3_READY_PENDING_INDEPENDENT_REVIEW`** (academic release ready; team actions and an independent review pending)

The application, the signed academic-demo APK, the instructor demo (now running the RC3 backend) and the academic materials are complete. Release candidate: local tag `academic-release-rc3` (RC1 and RC2 unchanged). What remains needs real people: team information and contributions, the Figma file and its link, a physical-phone run, instructor confirmations and the independent review. Live AI stays **off**.

## Where everything is

| Artefact | Location | Notes |
|---|---|---|
| Delivery folder (outside Git) | `/Volumes/ssd(mac)2/Adhyay-Workspace/Adhyay-AI-Final-Delivery/` | Index in its `README.md` |
| Signed academic-demo APK | `…Final-Delivery/apk/adhyay-v1.0.0-2-academic-demo-api8016-signed.apk` (also in `~/Adhyay-AI-Instructor-Demo/builds/`) | SHA-256 `8d2a0ebc9b418c01d5e118239de85f4e8392636405e0ab260fc997d58202f426`; team-signed; install steps in `apk/INSTALL.md` |
| Final report | `docs/report/Adhyay-CSE464-Final-Report.pdf` and `.docx` (16 pages: title page plus 15) **and** `Adhyay-CSE464-Final-Report-15pp.pdf` and `.docx` (**15 physical pages including the title**; same content, title sharing page 1). Both copied to `…/report/` | 13 placeholder lines remain for team, instructor and links |
| Screenshots | `docs/screenshots/e03-android-academic-demo/` (22), `…/evidence/signed-apk-journey/` (13, the exact signed APK), `…/evidence/ios-simulator/` (19 iPhone simulator screens: reader journey in Bangla 10, shell journey in English 9), `…/evidence/rc3-instructor-backend/` (signed APK against the upgraded backend) | Aurora Forest, current build |
| Architecture and database diagrams | `docs/report/figures/architecture.png`, `er-diagram.png`; Mermaid in `docs/data-model.md` | Generated from the code |
| Figma assembly package | `docs/design/figma/` (copied to `…/design/figma/`) | `DESIGN-SPECIFICATION.md` §9 gives the assembly order. **No Figma file or link exists yet** |
| Seven-minute demo script | `docs/course/demo-script-7min.md` | |
| Viva: 33 questions and answers | `docs/course/viva-qa.md` | |
| Team tasks and contribution checklist | `docs/course/TEAM-TASKS.md` | Acceptance criteria per kind of work |
| Demo launcher | **`~/Adhyay-AI-Instructor-Demo/START_ADHYAY_DEMO.command`** on the internal disk (STOP and CHECK beside it) | Backend: application commit `0772315` (RC3), extractive-only; `RC3-BACKEND-UPGRADE.md` beside it; record in `RC3-CLOSURE.md` |
| Independent review entry point | `docs/final-release/REVIEWER-HANDOFF.md` | Release candidate: tag `academic-release-rc3` (RC1 and RC2 unchanged); sanitised snapshot in `…/review/` |
| Live activation procedure | `docs/phase-e-03/LIVE-ACTIVATION-PREFLIGHT.md` | Gated for every paid path; off |

## Test results

| Check | Result |
|---|---|
| Backend (RC3 code commit `0772315`) | 882 passed (840 plus 42 activation-gate tests) |
| Flutter (RC3) | 703 passed, 4 opt-in live tests skipped |
| Offline R5 evidence checker | 61/61 |
| Signed APK | Signature, identity, network policy and no-secrets checks pass; device journey passes (sign-in, library, reader, PDF page, AI Teacher, practice, server grading, profile, sign-out) on the Android 16 emulator |
| Instructor demo after the RC3 backend upgrade | See `RC3-CLOSURE.md` §2: rehearsal on a copy, then cutover; data, PDFs and APK checksum unchanged |

## Known limitations (also in the report, §14)

- Retrieval can surface an unrelated passage for some out-of-scope questions ("Why is the sky blue?").
- Practice questions exist only for Water changes.
- Rule-layer false rejections remain (Bangla number words, synonyms).
- NCTB permission is pending.
- The evaluation sets are small and self-authored, with no independent or teacher review yet.
- No physical-phone test.
- The external SSD disconnects intermittently. The instructor demo no longer depends on it (moved to the internal disk and verified). The delivery folder and repository are still on the SSD.

## Remaining human actions

1. **Team:** names, roles and IDs; individual contributions with links to their own pull requests; reviewed pull requests; peer evaluation (`TEAM-TASKS.md`).
2. **Team:** build the Figma file from the package and share the real View link.
3. **Team:** physical-phone run on the Nothing Phone (3a) Pro with `docs/demo/PHYSICAL-TEST-NOTHING-PHONE-3A-PRO.md`, recorded in the checklist.
4. **Owner or instructor:** instructor name, submission date and the three instructor confirmations in the report; then rebuild the PDF.
5. **Owner:** publish the APK (for example, a GitHub Release, once the history question is decided) and put the link in the report.
6. **Owner:** the history decision before any push (`docs/phase-e-02/REPOSITORY-PRIVACY-REPORT.md`).
7. **Independent reviewer:** `docs/final-release/REVIEWER-HANDOFF.md` (release candidate 3). Required before live AI.
8. *(Optional, after 7)* Live AI smoke test with its own spending approval.
