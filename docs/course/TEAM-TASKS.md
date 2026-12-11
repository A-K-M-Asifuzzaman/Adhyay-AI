# Team tasks with reviewed-PR acceptance criteria (Phase E-02)

Each task is real, unfinished work that one teammate can do from their own GitHub account through a pull request into `dev`. A different teammate reviews it. **Nobody does a task for someone else, commits under someone else's name, or approves their own pull request.** Claude does not take these tasks.

## How every task is accepted

A pull request is merged only when **all** of these hold:

1. It is authored from the teammate's own GitHub account, on a `feature/…`, `fix/…` or `docs/…` branch, with conventional commit messages.
2. Another teammate approved it in GitHub's review UI, after leaving at least one specific comment or question. A bare approval does not count.
3. The checks in `.github/pull_request_template.md` are ticked honestly. Unticked items are explained.
4. For code:
   - `uv run pytest -q` (backend), `flutter analyze` and `flutter test` (app) pass;
   - every new behaviour has a test.
5. Nothing in the diff contains a key, a password, a personal email address or any spend amount.
6. The report's "Individual contributions" table links the PR and states what the author did. It never states work they did not do.

## Tasks

| # | Task | Suggested owner skills | Done when | Size |
|---|---|---|---|---|
| T1 | **Build the Figma file** from `docs/design/figma/` (Aurora Forest): variables Day and Night, components, all flows, prototype links, at least 5 annotations. Then share a View link | UI/UX | `FIGMA-DELIVERY-CHECKLIST.md` fully ticked; the real View link is in the README and the report | 2–3 days |
| T2 | **Empty, loading and error frames** (missing renders): capture them from the running app and add them to the Figma file | UI/UX, Flutter | Frames exist in the Figma file for the Library, Reader, Teacher and Practice states | 0.5 day |
| T3 | **Team-signed release APK** (`docs/release/signing.md`, `INSTRUCTOR-BUILDS.md`) | Android | The `apksigner` output shows the team certificate; SHA-256 recorded; APK on the GitHub Release; link in the README and report | 0.5 day |
| T4 | **Physical Android run** of `docs/demo/physical-device-checklist.md` | Testing | Checklist filled with the real device model and Android version; failures reported as issues | 0.5 day |
| T5 | **Recapture report screenshots** after the Aurora redesign (`docs/report/figures/`, `docs/screenshots/`). The current ones predate it | Flutter, docs | New captures from an emulator or device, honestly captioned; report rebuilt at 15 pages or fewer | 0.5 day |
| T6 | **Update the demo runbook's visual descriptions.** The diamond knots in the chapter list are still current; the "diamond tally" on the result screen is not, because it is now a progress ring. Also swap step 9's "Why is the sky blue?" for a question that refuses on every demo book | Docs | Every step describes what the current app shows; verified once on the emulator | 2 hours |
| T7 | **Bangla number words** in the deterministic checker (`services/api/numeric.py`): দুটি, তিনটি, shatti, and so on, so they match digits | Python | Unit tests for each word. **This touches verification:** it must not change any decision on the consumed benchmark without a fresh held-out evaluation, so ship it behind a test-only flag or plan a new evaluation | 1 day |
| T8 | **Fallback relevance:** show only cited or top-ranked excerpts in the extractive fallback, rather than every retrieved passage | Python | Tests show unrelated excerpts dropped. A retrieval or verification change needs the same evaluation care as T7 | 1 day |
| T9 | **README team table, roles and peer evaluation** | Everyone | Real names, IDs, roles and GitHub profiles; peer-evaluation form submitted | 1 hour each |
| T10 | **Viva preparation:** each member reads `docs/course/viva-qa.md` and the module they will present, and adds one question they expect, with its answer | Everyone | One PR per member to `viva-qa.md`, reviewed by another member | 1 hour each |

## Phase E-03 additions: acceptance criteria by kind of work

| Work | Accepted when |
|---|---|
| **Figma assembly** (T1, T2) | Every item in `FIGMA-DELIVERY-CHECKLIST.md` is ticked; the frames follow `DESIGN-SPECIFICATION.md` §1, §7, §8 and §9; a teammate who did not build it clicks through the prototype from Sign in to Result and confirms every link works; the View link opens without a sign-in request |
| **Report and screenshot verification** (T5) | A teammate other than the editor compares every figure with the running app, checks every number in §8 and §11 against `docs/qa-01-r5/` and `docs/phase-e-03/`, confirms the PDF is no more than a title page plus 15, and confirms no placeholder holds invented information |
| **Physical Android testing** (T4) | The academic-demo APK is installed on a real phone over USB with `adb reverse`; `docs/demo/physical-device-checklist.md` is filled with the real model and Android version; each failure becomes an issue; no "passed" is recorded for a step that was not run |
| **Release packaging** (T3) | The key holder builds the academic-demo APK as in `docs/phase-e-03/SIGNED-DEMO-BUILD.md`; `scripts/release/verify-apk.sh <apk> academic-demo` exits 0 and shows the team certificate (not `CN=Android Debug`); the SHA-256 and certificate fingerprint are published next to the file |
| **Documentation review** (any PR touching `docs/`) | The reviewer checks claims against the repository: every command runs, every path exists, and every number has a source. No amounts, keys or personal email addresses appear |
| **Code review** (any PR touching `apps/`, `services/`, `scripts/`) | The reviewer runs the relevant suite locally; reads every changed line; confirms new behaviour has a test; confirms nothing touches the frozen verification (`semantic_verifier.py`, `claim_check.py`, prompts, models, retrieval) without the evaluation note required by T7/T8 |

