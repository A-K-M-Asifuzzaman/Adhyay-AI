# Screen and design inventory

**No Figma file exists for this project.** The course asks for a Figma file with light and dark designs and five annotated screens (§7.2); that item is **missing**.

What does exist, and must not be presented as a Figma deliverable:

- **Phase 0A design boards:** static images made before implementation, outside this repository.
- **Golden images:** rendered by the test suite from the real widgets (`apps/mobile/test/visual/goldens/`).
- **Device screenshots:** captured by integration tests on simulators and emulators (`docs/screenshots/`, `docs/phase-b2/evidence/`).

A team member can build the Figma file from these screenshots. The identity (**Jamdani**: tokens, type, components, layout) is documented in `docs/design/JAMDANI.md`, with the code in `lib/app/theme/` and `lib/shared/widgets/jamdani.dart`.

## Screens

"States" lists what each screen shows besides its normal content. **L** = loading, **E** = error with retry, **∅** = empty.

| # | Screen | Route | States | Evidence |
|---|---|---|---|---|
| 1 | Sign in / create account / reset password | `/sign-in` | L, E (localised auth errors), reset-sent confirmation | Device journeys (`docs/development/evidence/`) |
| 2 | Home | `/home` | L, E, ∅ (no class chosen) | Goldens `home_*` |
| 3 | Learn: library, book identity, offline card | `/learn` | L, E, ∅; offline: not downloaded, downloading with progress, downloaded, damaged, rights-restricted, update available, offline copy in use | Goldens `learn_*`; `b2-01`, `b2-02`, `b2-11` |
| 4 | Choose class, medium and subject | `/learn/choose` | L, E, ∅ (no book for that choice) | Device journeys |
| 5 | Reader (section) | `/learn/chapter/:c/section/:s` | L, E, missing section, PDF-only section; "Mark chapter as read" at a chapter's end | Goldens `reader_*`, `reader-pdf-only_*`; `b2-12` |
| 6 | Original source page | `/learn/page/:p`, `/teacher/source/:id`, `/practice/source/:id` | L, E, source removed, quote mismatch shown as unverified | Goldens `source-citation_*`; `b2-13` |
| 7 | PDF zoom viewer | full-screen dialog | L, E (text fallback) | `docs/phase-0i/evidence/zoom/` |
| 8 | AI Teacher | `/teacher` | ∅, sending, streaming draft, answered with sources, abstained, failed with Retry/Edit, stopped | Goldens `teacher-answer_*` |
| 9 | Photo question | `/teacher/photo` | ∅ saved list; preview; denied; no camera; too large; failed; saved | `b2-09`, `b2-10` |
| 10 | Practice | `/practice` | Demo build: explains that practice needs the server; L, E, ∅ history, no questions for a chapter | `b2-03` |
| 11 | Practice attempt | `/practice/set/:a/attempt/:t` | L, E; question view with counter; review with unanswered marked; confirm dialog; submitting; submit failed with retry | `b2-04`, `b2-05`, `b2-06` |
| 12 | Practice result | `/practice/set/:a/result/:t` | L, E | `b2-07` |
| 13 | Progress | `/practice/progress` | L, E, ∅ (nothing recorded) | `b2-08` |
| 14 | Profile and settings | `/profile` | Theme, language, sign out, licences | Device journeys |

## Layout and accessibility coverage

| Condition | How it is checked |
|---|---|
| Phone 390×844, small phone 320×640, tablet 1024×1366, landscape 700×450 | Goldens for every screen family. Wide layouts (≥ 840 dp available) are two-pane: Home, Practice, reader beside original page, attempt beside navigator, result in two columns |
| 200 % text | Goldens at `320-200pct` and `700x450-200pct`; Practice (question, review, confirm dialog, result) and photo screen at 200 %. Any overflow fails the test. The practice confirmation dialog overflowed at 320dp/200 % and was fixed |
| Light and dark | Goldens `*_390-light` / `*_390-dark` |
| Tap targets and labels | `androidTapTargetGuideline`, `labeledTapTargetGuideline` on the reset, practice and photo screens |
| Bangla interface | Every string is in `app_bn.arb`; layout tests load the real Bengali fonts |

B2 screens have their own goldens: `test/visual/b2_goldens_test.dart` covers Practice, question, result, progress, photo, sign-in, chooser and profile, in light, dark, 320dp at 200% and tablet (32 images). Both golden sets were redrawn for the Jamdani identity and reviewed screen by screen.
