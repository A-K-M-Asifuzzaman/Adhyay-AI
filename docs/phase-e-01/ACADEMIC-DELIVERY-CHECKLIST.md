# Phase E-01 academic delivery checklist

**Rule:** nothing in this list may be fabricated. That covers teammate work, reviews, signatures, links, device results and instructor confirmations. An item owned by "Team" can only be completed by the named people.

| # | Deliverable | Current state (verified 4 Dec 2026) | What remains | Owner |
|---|---|---|---|---|
| 1 | **Final report, at most 15 pages** | Draft in `docs/report/`: `REPORT.md`, built DOCX and PDF; 15 body pages plus title and references. **15 highlighted placeholders** remain: team names and IDs, instructor, date, Figma link, APK link, instructor confirmations, NCTB status, branching practice, physical-device results, per-member contributions. | Fill the placeholders with real facts; add a short paragraph on the R4/R5 verification (the source text is in `docs/qa-01-r5/FINAL-EVALUATION-REPORT.md`); rebuild with `build_report.py`; check the page count | Team (facts); Claude can draft the R5 paragraph on request |
| 2 | **Figma design inventory and View link** | A Figma-ready package in `docs/design/figma/` (tokens, vectors, screen exports, `MANUAL-TRANSFER-GUIDE.md`, `FIGMA-DELIVERY-CHECKLIST.md`). **No Figma file or View link exists yet.** | The team builds the file in Figma (all screens, prototype arrows, styles, light and dark, at least 5 annotations) and pastes the real View link into the README and the report | Team |
| 3 | **Team-signed Android APK** | Procedure in `docs/release/signing.md` and `docs/release/android.md`; the signing guard refuses the debug key | Generate the team keystore (kept out of Git), build the release APK, record its SHA-256, attach it to the GitHub release | Team (key holder) |
| 4 | **Physical Android verification** | Checklist in `docs/demo/physical-device-checklist.md`. **Not yet run on a physical device**; all evidence so far is from the emulator and simulator. | Run it on a real phone; record the device model, Android version and results; replace the placeholder in the report | Team |
| 5 | **Genuine teammate contributions** | Every commit so far comes from the project lead's account (compliance matrix row 4) | Each member contributes their own work from their own account through a PR, following `CONTRIBUTING.md` | Each member |
| 6 | **Genuine reviewed pull requests** | Remote has `main` and `dev`; one PR (`Release v1.0.0`, dev → main) is open with no review. The QA-01 and Phase E branches are local and unpushed. | The owner decides what to push. Teammates review PRs into `dev`. **Note:** 44 local commits carry the personal email address as author; decide how to handle them before pushing. | Owner and team |
| 7 | **Final presentation** | `docs/course/presentation.md`, 16 slides with speaker notes. Updated in this phase with the R4/R5 verification facts and an honest note that they were not independently verified. | Turn it into slides; each presenter rehearses their part | Team |
| 8 | **Instructor demonstration script** | `docs/demo/runbook.md`, `docs/demo/README.md` and `scripts/demo/` (permanent instructor demo: API 8016, Auth 9199, AVD `Adhyay_Demo_Android`). A live-AI segment is drafted in `LIVE-TEACHER-INTEGRATION-PLAN.md`, to be used only if activation is authorised. | Rehearse; decide whether the live segment is included | Team and owner |
| 9 | **Viva questions and technical explanations** | `docs/course/viva-qa.md`, updated in this phase with how claims are verified and how the evaluation was run, including its limits | Each member reads the modules they will explain, and their tests | Each member |
| 10 | Group roles, README team table, peer evaluation | Placeholders only | Fill in real names, roles and profiles; submit the peer-evaluation form | Team |
| 11 | Instructor confirmations (FastAPI acceptable, emulator acceptable, server-side authorisation in place of Security Rules) | Asked in the draft report; no answers recorded | Ask the instructor; record the replies verbatim | Team |

## What Claude may still do on request (no fabrication involved)

- Draft the report's R4/R5 paragraph and figures from the committed evidence.
- Turn `presentation.md` into a slide deck once the team confirms names and roles.
- Re-check the instructor demo's health before the session.
