# Aurora Forest: design specification for the Figma file

**Status:** Figma-ready specification and assets. **This is not a Figma file and there is no View link yet.** No authorised Figma integration is available to this project, so the file is built by the team (see `MANUAL-TRANSFER-GUIDE.md`). Never put a link in the report or README until the team has created and shared the real file.

**Source of truth: the Flutter code.**

- `tokens/aurora-forest.tokens.json` is exported from the running theme by `apps/mobile/test/design/figma_tokens_export_test.dart`. That test fails if the file drifts from the code, so the values below are the ones the app uses.
- `screens/` holds the reviewed golden renders, copied by `apps/mobile/tool/figma/export_design_package.py`. There are 74 renders, listed in `screens/index.json`.

## 1. Screen inventory

Phone renders exist at 390 pt light and dark. Most flows also have 320 pt at 200% text, a 700×450 landscape at 200% text, and a tablet render.

| Area (course outline) | Figma page / frame | Render(s) in `screens/` | Notes |
|---|---|---|---|
| Authentication | 01 Auth / Sign in | `01-auth/sign-in__*` | Password reset and sign-up are built from the same components (no separate render) |
| Onboarding | 02 Onboarding / Choose class and book | `02-onboarding/choose__*` | Class, medium and book selection |
| Home dashboard | 03 Home | `03-home/home__*` | Continue reading, today's practice, progress summary |
| Library, subject and chapter selection | 04 Learn | `04-learn/learn__*` | Book, chapter and section lists |
| PDF reader | 05 Reader | `05-reader/reader__*`, `reader-pdf-only__*` | Text beside the original page; page-only mode |
| AI Teacher | 06 Teacher | `06-teacher/teacher-answer__*`, `source-citation__*` | Answer with numbered citations; the cited page with its highlighted span |
| AI Teacher response states | 06 Teacher / States | `06-teacher/teacher-{checked,textbook,unavailable,limit}-state__390-{light,dark}` | See §6; rendered in local-demo mode, so the demo banner shows |
| Practice | 07 Practice | `07-practice/practice__*`, `practice-question__*` | Question list and one question |
| Results | 07 Practice / Result | `07-practice/practice-result__*` | Server-graded result |
| Learning analytics | 08 Progress | `08-progress/progress__*` | Progress by chapter |
| Photo question | 09 Photo | `09-photo/photo__*` | Photo stays on the device |
| Profile and settings | 10 Profile | `10-profile/profile__*` | Language, theme, reduced motion, sign out |
| Empty, loading and error states | 11 States | None | Build from the components in §5 (`AuroraEmptyState`, `AuroraLoadingState`, `AuroraErrorState`, `AuroraPermissionState`); the team captures the screens from the running app |

## 2. Colour

### App palette (`AdhyayPalette`, used by every screen)

| Token | Day | Night |
|---|---|---|
| `canvas` | `#E7F0EA` | `#06120E` |
| `surface` | `#F7FBF8` | `#0D2219` |
| `surfaceMuted` | `#DDEAE2` | `#132E24` |
| `border` | `#C2D5CA` | `#24473A` |
| `outlineStrong` | `#5B7869` | `#7FA594` |
| `textPrimary` | `#0D241B` | `#EEF6F0` |
| `textSecondary` | `#3A584B` | `#B9D2C4` |
| `action` | `#0A5A40` | `#86E3BE` |
| `onAction` | `#FFFFFF` | `#04231A` |
| `actionSoft` | `#CFE8DB` | `#1D4A3B` |
| `actionInk` | `#0A5A40` | `#9AEBCB` |
| `science` | `#2A6FB8` | `#9BCDFF` |
| `signal` | `#8A4B00` | `#E9C57E` |
| `onSignal` | `#FFFFFF` | `#241800` |
| `highlight` | `#F5E2B0` | `#3B3216` |
| `danger` | `#B3261E` | `#FF9C92` |
| `success` | `#136B3F` | `#79DBA2` |
| `ink` | `#0D241B` | `#000000` |
| `accent` | `#E2B45C` | `#E9C57E` |
| `onAccent` | `#1E1600` | `#241800` |
| `hero` | `#0B3A2C` | `#10402F` |
| `onHero` | `#F3F8F4` | `#EEF6F0` |
| `region1` | `#0A5A40` | `#86E3BE` |
| `region2` | `#B07A12` | `#E9C57E` |
| `region3` | `#2A6FB8` | `#9BCDFF` |
| `region4` | `#B8456A` | `#F4A3B5` |
| `region5` | `#6A55C9` | `#C6B6FF` |
| `region6` | `#3E9A78` | `#5FC2A0` |

### Aurora semantic colours (`AuroraTokens`, shell and glass surfaces)

| Token | Day | Night |
|---|---|---|
| `ink` | `#0D241B` | `#EEF6F0` |
| `inkMuted` | `#3A584B` | `#B9D2C4` |
| `inkFaint` | `#6F8B7E` | `#7E9A8B` |
| `accent` | `#0A5A40` | `#86E3BE` |
| `onAccent` | `#FFFFFF` | `#04231A` |
| `accentSoft` | `#0A5A4024` | `#86E3BE2E` |
| `highlight` | `#6B4705` | `#E9C57E` |
| `success` | `#136B3F` | `#79DBA2` |
| `warning` | `#7D5400` | `#F2C65A` |
| `danger` | `#B3261E` | `#FF9C92` |
| `info` | `#1B5C9E` | `#9BCDFF` |
| `canvas` | `#E7F0EA` | `#06120E` |
| `glassFill` | `#FFFFFFA6` | `#0C2A218C` |
| `glassFillStrong` | `#FFFFFFD1` | `#0A231BC2` |
| `glassSolid` | `#F7FBF8F5` | `#0D261DF2` |
| `rim` | `#FFFFFFE6` | `#FFFFFF38` |
| `hairline` | `#0D241B1A` | `#FFFFFF1F` |
| `scrim` | `#0D241B66` | `#020806A6` |
| `focusRing` | `#0A5A40` | `#B8F5DA` |

Contrast is enforced by `apps/mobile/test/theme/contrast_test.dart`: at least 4.5:1 for text and 3:1 for component edges.

## 3. Typography

Inter is used for Latin text, with Noto Sans Bengali as its fallback for Bangla; reading text uses Tiro Bangla. All are bundled and licensed under SIL OFL 1.1.

| Style | Family | Size / line height | Weight |
|---|---|---|---|
| `headlineMedium` | AnekBangla | 30.0px / 1.2 | 600 |
| `titleLarge` | AnekBangla | 21.0px / 1.3 | 700 |
| `titleMedium` | Inter | 16.0px / 1.5 | 600 |
| `bodyLarge` | Inter | 17.0px / 1.6 | 400 |
| `bodyMedium` | Inter | 15.0px / 1.55 | 400 |
| `bodySmall` | Inter | 13.0px / 1.5 | 400 |
| `labelLarge` | Inter | 15.0px / 1.33 | 700 |
| `labelMedium` | Inter | 13.0px / 1.38 | 500 |

## 4. Spacing, radius, size and motion

- **Space:** `xs` 4.0px, `sm` 8.0px, `md` 12.0px, `lg` 16.0px, `xl` 24.0px, `xxl` 32.0px, `gutter` 20.0px, `maxContentWidth` 720.0px.
- **Radius:** `card` 22.0px, `control` 16.0px, `auroraSm` 12.0px, `auroraMd` 18.0px, `auroraLg` 26.0px, `auroraXl` 32.0px.
- **Size:** `minTouch` 48.0px, `iconSm` 18.0px, `iconMd` 22.0px, `iconLg` 28.0px; every control is at least 48 × 48.
- **Breakpoint:** `wide` 840.0px; at this width the teacher shows its sources beside the answer.
- **Motion:** fast 160ms, base 320ms, slow 560ms; 0ms (OS setting or in-app "Reduce motion").

## 5. Components (Figma component → code)

| Component | Code | Variants to build |
|---|---|---|
| Button | `shared/widgets/adhyay_button.dart` | Primary, secondary, text; with icon; disabled |
| Card | `shared/widgets/adhyay_card.dart` | Default |
| Text field | `shared/widgets/adhyay_text_field.dart` | Empty, filled, error |
| Evidence plate | `shared/widgets/evidence_plate.dart` | Numbered source with "Open page N"; source credit; unavailable |
| Answer kind note | `features/tutor/presentation/teacher_screen.dart` (`AnswerKindNote`) | Checked explanation, textbook words, unavailable, limit reached |
| Demo notice and badge | `shared/widgets/notices.dart` | Collapsed and expanded |
| Section header and tile | `shared/widgets/section_header.dart`, `section_tile.dart` | — |
| Hero panel | `shared/widgets/jamdani.dart` (`HeroPanel`) | Sign-in and result heroes |
| Diamond-knot marker | `shared/widgets/section_tile.dart`, `features/home/presentation/atlas_map.dart` | Current (`accent` fill) and other (`surface` fill), `textPrimary` outline 1.6; vectors in `vectors/diamond-knot-*.svg` |
| Navigation | `design/aurora/aurora_navigation.dart` | Bar (phone), rail (wide) |
| Glass panel, glass button, icon button, pressable | `design/aurora/aurora_glass.dart` | Default, raised |
| Subject card, book card, stat card, chart card, progress ring | `design/aurora/aurora_content.dart`, `aurora_data.dart` | — |
| Search field, assistant orb, modal sheet | `design/aurora/aurora_content.dart` | — |
| Empty, loading, error and permission states | `design/aurora/aurora_content.dart`, `shared/widgets/states.dart` | Each with title, body and one action |

## 6. AI Teacher response states (Phase E-02)

Each state is a single label above the answer, with an icon, a title and one line of detail. The icon and colour repeat what the text says; they never carry meaning on their own, and screen readers read the label as one unit. The label never promises more than was checked: "checked against the cited pages", not "verified" or "correct".

| State | Icon | English title | Bangla title | Shown with |
|---|---|---|---|---|
| A. Checked AI explanation | fact_check_outlined | AI explanation, checked against the cited pages | এআই ব্যাখ্যা, উদ্ধৃত পৃষ্ঠার সাথে মিলিয়ে দেখা | Generated sentences with numbered citations |
| B. Textbook words | menu_book_outlined | The textbook's own words | বইয়ের নিজের কথা | Excerpts with numbered citations |
| C. Insufficient evidence | search_off | Your book doesn't answer this | তোমার বইয়ে এর উত্তর পাইনি | Edit question; suggestions |
| D. AI unavailable | cloud_off_outlined | AI explanation unavailable right now | এই মুহূর্তে এআই ব্যাখ্যা পাওয়া যাচ্ছে না | Excerpts, or C when there are none |
| E. Limit reached | hourglass_bottom_outlined | AI explanation limit reached | এআই ব্যাখ্যার সীমা শেষ | Excerpts, or C when there are none |

Prepared demo answers keep their existing "Prepared demonstration answer" badge and show no state label.

## 7. Navigation flows (prototype links), from `lib/app/router.dart`

Four tabs share one bottom navigation bar on phones and a rail at ≥ 840 pt: Home, Learn, AI Teacher, Practice. Profile opens from the avatar button on every tab. Signing out returns to Sign in.

| From | Action | To (route) |
|---|---|---|
| Sign in (`/sign-in`) | Sign in or create account | Home (`/home`) |
| Home | "Ask your AI teacher" card / "Browse the catalogue" | AI Teacher (`/teacher`) / Learn (`/learn`) |
| Learn: library (`/learn`) | "Choose class and subject" | Class, medium and subject (`/learn/choose`), then back to the library with the book |
| Learn: book | "Open chapter", or a section in the chapter list | Reader (`/learn/chapter/:chapterId/section/:sectionId`) |
| Reader | "Original page N" | Original page (`/learn/page/:pageId`) |
| Reader | Teacher icon / "Ask about this section" | AI Teacher with that chapter as context |
| AI Teacher | Send question | Answer in one of the states in §6 |
| AI Teacher answer | "Open page N" on a source | Cited page (`/teacher/source/:citationId`) |
| AI Teacher | Camera icon | Photo question (`/teacher/photo`) |
| Practice (`/practice`) | "Start practice" | Question (`/practice/set/:assessmentId/attempt/:attemptId`), then "Review answers", then "Submit answers" (confirmation dialog) |
| Practice: submitted | — | Result (`/practice/set/:assessmentId/result/:attemptId`); explanations link to the cited page (`/practice/source/:citationId`) |
| Practice | "Your progress" | Progress (`/practice/progress`) |
| Any tab | Avatar | Profile and settings (`/profile`): theme (System, Light, Dark), lightweight appearance, reduce motion, language (Device, English, বাংলা), sign out |

## 8. Component states to build

| Component | States (each in Day and Night) |
|---|---|
| Button | default, pressed, disabled, loading |
| Text field | empty, focused, filled, error ("Something went wrong."), password visibility toggle |
| Choice chips (class, medium, theme, language) | unselected, selected (check mark) |
| Practice option | unselected, selected; after submission: correct, incorrect |
| AI Teacher answer | demo (badge "Demonstration"), A–E (§6), loading stages (sending, searching, checking, writing), offline ("You seem to be offline", Try again / Edit question) |
| Library | loading (spinner), empty ("Choose your class"), book card |
| Practice chapter card | ready ("Start practice"), no questions ("No practice questions for this chapter yet.", Try again) |
| Sign in | normal, test-authentication notice (academic-demo build only), "Sign-in isn't set up in this build" |

Captured references for most of these states are in `docs/screenshots/e03-android-academic-demo/`; frame them beside the golden renders.

## 9. Assembly order for the team (about one working day)

1. Create the file "Adhyay AI – Aurora Forest (CSE 464)". Import `tokens/aurora-forest.tokens.json` with Tokens Studio, or create the variable collection by hand from §2, with modes Day and Night.
2. Create text styles from §3, and number variables for spacing and radius from §4.
3. Build the components in §5 and §8, with variants, in a "Components" page. Import `vectors/diamond-knot-*.svg` for the markers.
4. Pages 01–11 from §1: place each render in `screens/` as a locked reference layer, and rebuild the frame on top of it with the components.
5. Wire the prototype links in §7, starting at Sign in.
6. Add at least 5 annotations (for example: the citation check, the answer states, the refusal, server grading, offline reading).
7. Share as "Anyone with the link can view". Put the **real** View link in `README.md` and the report, then tick `FIGMA-DELIVERY-CHECKLIST.md`.
