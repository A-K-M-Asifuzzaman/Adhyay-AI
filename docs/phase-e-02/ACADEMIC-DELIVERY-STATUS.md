# Phase E-02 academic delivery status

Nothing below was fabricated. Items that only teammates, the owner or the instructor can supply remain open and are named as such.

## Final report (`docs/report/`)

Rebuilt to **16 PDF pages: a title page plus 15**, the same as before. The DOCX is regenerated too.

Additions and corrections:

- §8.3 covers the R4/R5 verification and the E3 live run. It states plainly that these were self-verified and that an independent review is pending.
- §5 now describes the current Aurora Forest design (the old text described the superseded Jamdani design); the ER figure shows the full current schema.
- The live-AI limitation and the design-file paragraph are updated.

### Placeholders (15 marked places)

| Placeholder | Class | Status |
|---|---|---|
| Team names, IDs and roles (4) | Teammates' actual information | Open |
| Instructor name and title | Owner | Open |
| Submission date | Owner | Open |
| Figma View link (2 places) | Genuine external link | Open: the file does not exist yet |
| Signed APK link | Genuine external link | Open: needs the team's key |
| Instructor: FastAPI acceptable | Owner (instructor's reply) | Open |
| Instructor: emulator acceptable | Owner (instructor's reply) | Open |
| Instructor: server-side authorisation satisfies §2.9 | Owner (instructor's reply) | Open |
| Teacher review outcome | Repository evidence | **Filled:** no completed review is recorded as of 4 Dec 2026 |
| NCTB permission status | Repository evidence | **Filled:** no permission recorded; books hidden and never sent to AI |
| Branching and review practice | Repository evidence plus team | **Partly filled** with verified facts (branches, one open PR, no reviewed PRs); the team adds its task tracking |
| Physical-device results | Teammate's actual run | Open |
| Individual contributions and table | Teammates' actual contributions | Open |

**Note for the team.** The report's screenshots (`figures/ipad.png`, `teacher-android.png`, `features-ios.png`) date from 28 November, before the Aurora redesign. Recapture them (`TEAM-TASKS.md` T5).

## Figma (`docs/design/figma/`)

- **Rebuilt for Aurora Forest:**
  - tokens are exported from the running theme by a Flutter test that fails on drift;
  - 74 current renders, including the four new AI Teacher states in Day and Night;
  - `DESIGN-SPECIFICATION.md` covers every area the brief lists, plus components and states.
- Stale Jamdani tokens and vectors were removed.
- **No Figma integration is available, so there is no Figma file and no View link.** None is cited anywhere. Empty, loading and error frames must be captured by the team (T2).

## Signed Android APK

- `docs/release/signing.md` covers key creation, `key.properties`, build, `apksigner` and `keytool` verification, checksum, naming and installation.
- The new `docs/release/INSTRUCTOR-BUILDS.md` explains:
  - that a release APK (HTTPS only, no Auth Emulator) cannot reach the local demo;
  - the exact debug build and `adb reverse` commands for the instructor backend (8016 and 9199);
  - how to scan any APK for secrets.
- No key was generated or changed. The pinned instructor APK was scanned (read-only) and holds no API key strings.

## Team collaboration (`docs/course/TEAM-TASKS.md`)

Ten genuine tasks (T1–T10), each with acceptance criteria and a reviewed-PR definition: own account, another member's approval with a specific comment, passing checks, and no secrets or amounts. Two of them (T7, T8) touch verification or retrieval and say what evaluation they need.

## Viva

- `docs/course/demo-script-7min.md` gives a timed seven-minute script built on the verified runbook steps, with an optional live segment that is gated.
- `docs/course/viva-qa.md` now holds **33** questions with answers covering architecture, RAG, database, security, budget, fallback, verification results and limits.
- Three earlier answers were corrected because they overstated reviewed PRs, described the demo build wrongly, or predated R5.
- `docs/course/presentation.md` already carries the R4/R5 facts (E-01).

## Still with the team, owner or instructor

Figma file and link; signing key and signed APK; physical-device run; recaptured screenshots; real names, roles, contributions and reviewed PRs; instructor confirmations; submission date; peer evaluation.
