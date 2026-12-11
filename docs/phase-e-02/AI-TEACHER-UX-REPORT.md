# Phase E-02 AI Teacher UX report

**Commit:** `f184c90`, plus renders in `8f19443`. The existing Aurora Forest screens are kept; this phase adds no new screens.

## Response states

The app reads `claims[].support_status` and the new `notice` field (`TutorAnswer.kind`). An older server that sends neither is read as textbook words.

| State | When | Label (English / Bangla) | Icon |
|---|---|---|---|
| A. Checked AI explanation | Any claim is `model_cited` | AI explanation, checked against the cited pages / এআই ব্যাখ্যা, উদ্ধৃত পৃষ্ঠার সাথে মিলিয়ে দেখা | fact_check_outlined |
| B. Textbook words | Only `excerpt_only` claims, with no notice | The textbook's own words / বইয়ের নিজের কথা | menu_book_outlined |
| C. Insufficient evidence | No claims and no notice | The existing "Your book doesn't answer this" view | search_off |
| D. AI unavailable | `notice = ai_unavailable` | AI explanation unavailable right now / এই মুহূর্তে এআই ব্যাখ্যা পাওয়া যাচ্ছে না | cloud_off_outlined |
| E. Limit reached | `notice = usage_limit` | AI explanation limit reached / এআই ব্যাখ্যার সীমা শেষ | hourglass_bottom_outlined |

- **Wording.** Each label carries one detail line. The word "verified" is never used as a promise: state A says "checked against the cited pages", and its detail line says the check can miss mistakes and invites the learner to open the page.
- **Demo answers.** Prepared demo answers keep their existing "Prepared demonstration answer" badge and show no state label, so no existing golden image changed (`git diff a59ec9a --stat -- apps/mobile/test/visual/goldens` lists only the 8 new files). A textbook-mode notice is never shown with the demo badge.
- **Accessibility.**
  - The label is one semantic node: title plus detail, as a live region.
  - The icon and colour repeat the text and never carry meaning on their own.
  - Colours come from the palette, which is contrast-tested.
- **Dark mode and reduced motion.** Both are covered; the label has no animation.

## Requirements and how they are checked

| Requirement | Evidence |
|---|---|
| Bangla and English | `answer_kind_test.dart`: every state in both locales |
| Correct citation numbering | The same tests: visible `[1]`/`[১]` marks and evidence plates numbered 1..n in first-use order |
| Real source-page navigation | `a checked AI explanation opens the cited page` (SourcePageScreen), plus the existing `reader_journey_test` |
| Loading states | Unchanged stage labels: sending, searching, checking, writing (existing tests) |
| No duplicate requests on repeated taps; safe cancellation | Existing `aurora_teacher_test`: double tap starts once; Stop discards; Retry reuses the turn |
| Backgrounding and resuming | `a live answer and its label survive backgrounding and resuming` (no second request) |
| Dark mode | `dark theme renders every state`, and goldens in Day and Night |
| Reduced motion | Tests run with reduced motion on; the label is static |
| Default state never looks like live AI | `prepared demo answers keep the demo label and no AI label` |

**Renders.** `apps/mobile/test/visual/goldens/teacher-{checked,textbook,unavailable,limit}-state_390-{light,dark}.png` (8 new goldens), copied to `docs/design/figma/screens/06-teacher/`. They were rendered in local-demo mode, so the demo banner is visible; an API deployment shows no banner.

## Not done

- No native run on the Android emulator or iOS simulator in this phase. The instructor AVD was not disturbed, and the widget and golden tests cover the UI. A native check belongs to the activation smoke test.
- The `usesApi` mode was not rendered in goldens, because it needs a signed-in test harness.
