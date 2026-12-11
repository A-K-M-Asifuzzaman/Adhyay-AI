# Figma delivery checklist (CSE 464 §7.2)

> **Updated in Phase E-02 for the current design, Aurora Forest.** Tokens are in `tokens/aurora-forest.tokens.json` (exported from the running theme); the screen inventory, colours, type, components and the AI Teacher states are in [DESIGN-SPECIFICATION.md](DESIGN-SPECIFICATION.md). Where this guide still names Jamdani-only elements (woven band, diamond tally, hero diamond field, marigold/indigo colours), follow the specification instead: the app no longer draws those. The diamond knot is still used for section and map markers (`vectors/diamond-knot-*`, Aurora colours).

**Figma file status: NOT CREATED.** A team member creates the file in their own Figma account with this checklist, the [transfer guide](MANUAL-TRANSFER-GUIDE.md) and the [specification](README.md).

> **Final Figma View link:** `______________________________________________` *(paste here, in the README and in the report)*

## 0. Package accuracy (verified 2026-11-28)

- **Tokens** are generated from `apps/mobile/lib/app/theme/palette.dart` and `theme.dart` by `apps/mobile/tool/figma/export_design_package.py`. They cannot drift from the app unless someone edits them by hand.
- **Screens** are copies of the reviewed golden images rendered from the real widgets. The 5 Home renders were regenerated in, and the whole suite matches its goldens (`flutter test`: 338 passed).
- **Coverage:** 74 renders across 10 flows, including the four AI Teacher response states in Day and Night: phone Day and Night, 320 dp at 200% text, 700×450 at 200%, tablet, and landscape tablet. The Home, Learn, Reader and Teacher flows also have landscape variants.

## 1. File structure and screen order

Pages, in order: `00 Cover` · `01 Foundations` · `02 Components` · `03 Phone – Day` · `04 Phone – Night` · `05 Tablet` · `06 Large text & landscape` · `07 Flows`.

**Frame naming:** `<Device>/<Mode>/<NN Screen>`, for example `Phone/Day/06 AI Teacher – answer`.

| # | Frame (phone) | Reference render (`screens/`) | Code |
|---|---|---|---|
| 01 | Sign in | `01-auth/sign-in__390-{light,dark}.png` | `features/account/presentation/sign_in_screen.dart` |
| 02 | Choose class, medium, subject | `02-onboarding/choose__390-*.png` | `curriculum/presentation/choose_book_screen.dart` |
| 03 | Home (Learning Atlas) | `03-home/home__390-*.png` | `home/presentation/home_screen.dart` |
| 04 | Learn (library, offline card) | `04-learn/learn__390-*.png` | `curriculum/presentation/learn_screen.dart` |
| 05 | Reader (section) | `05-reader/reader__390-*.png` | `reader/presentation/reader_screen.dart` |
| 06 | Reader, PDF-only section | `05-reader/reader-pdf-only__390-*.png` | same |
| 07 | AI Teacher, answer with sources | `06-teacher/teacher-answer__390-*.png` | `tutor/presentation/teacher_screen.dart` |
| 08 | Original source page (citation) | `06-teacher/source-citation__390-*.png` | `reader/presentation/source_page_screen.dart` |
| 09 | Practice | `07-practice/practice__390-*.png` | `practice/presentation/practice_screen.dart` |
| 10 | Practice question | `07-practice/practice-question__390-*.png` | `attempt_screen.dart` |
| 11 | Practice result | `07-practice/practice-result__390-*.png` | `result_screen.dart` |
| 12 | Progress | `08-progress/progress__390-*.png` | `progress_screen.dart` |
| 13 | Photo question | `09-photo/photo__390-*.png` | `tutor/presentation/photo_question_screen.dart` |
| 14 | Profile and settings | `10-profile/profile__390-*.png` | `account/presentation/profile_screen.dart` |

- **Tablet frames** (iPad Pro, 1024 × 1366 portrait and 1366 × 1024 landscape): 03, 04, 05, 07, 08, 09–14 from `*__tablet.png`, plus 07 and 08 from `*__landscape-tablet-{light,dark}.png`.
- **Large-text frames:** every `*__320-200pct.png` and `*__700x450-200pct.png`.

## 2. Variables and styles (Foundations)

- [ ] Variable collection **Aurora Forest** with modes **Day** and **Night**, holding every colour from `tokens/aurora-forest.tokens.json` (previously `tokens/jamdani.{day,night}.tokens.json`). Names match the code: `canvas`, `surface`, `surfaceMuted`, `border`, `outlineStrong`, `textPrimary`, `textSecondary`, `action`, `onAction`, `actionSoft`, `actionInk`, `science`, `signal`, `onSignal`, `highlight`, `danger`, `success`, `ink`, `accent`, `onAccent`, `hero`, `onHero`, `region1`–`region6`.
- [ ] Number variables: `space/xs 4`, `sm 8`, `md 12`, `lg 16`, `xl 24`, `xxl 32`, `gutter 20`, `maxContentWidth 720`; `radius/card 22`, `radius/control 16`.
- [ ] 13 text styles with the same names as Flutter's `TextTheme`:
  - `displaySmall`, `headlineMedium`, `headlineSmall`, `titleLarge` (Anek Bangla);
  - `titleMedium`, `titleSmall`, `bodyLarge`, `bodyMedium`, `bodySmall`, `labelLarge`, `labelMedium`, `labelSmall` (Inter);
  - `reading` (Tiro Bangla).
- [ ] Effect style `ink-shadow`: drop shadow x 0, y 4, blur 0, spread 0, colour `ink`, 100%.

## 3. Components (names match the Flutter widgets)

| Figma component | Flutter widget | Auto layout | Variants |
|---|---|---|---|
| `AdhyayButton` | `shared/widgets/adhyay_button.dart` | Horizontal; padding 22 / 14; gap 8; min height 52; radius full (pill) | Filled (fill `action`, stroke 1.5 `ink`), Outlined (stroke 1.5 `outlineStrong`), Text; × Default, Pressed, Disabled; with or without icon |
| `IconButton` | Material, themed | 48 × 48 minimum | Plain, Outlined |
| `AdhyayTextField` | `adhyay_text_field.dart` | Padding 16 / 14; radius 16; fill `surface`; stroke `outlineStrong` | Default, Focused, Error (with helper text), Disabled; password with visibility toggle |
| `Chip` | Material `ChoiceChip`, themed | Padding 12 / 10; radius 8; stroke 1.5 | Selected (fill `action`), Unselected |
| `AdhyayCard` | `adhyay_card.dart` | Padding 24; radius 22; fill `surface` | Plain, Signature (stroke 1.5 `ink` plus `ink-shadow`) |
| `HeroPanel` | `jamdani.dart` | Padding 24; radius 22; fill `hero`; gradient (no motif) anchored bottom-right | With primary and secondary buttons |
| `JamdaniBand` | `jamdani.dart` | Default 132 × 12 (code default); under every page title | — |
| `DiamondKnot` | (part of the atlas and band) | 24 × 24 | Filled (current), Open |
| `DiamondTally` | `jamdani.dart` | Wrap; diamond size 18, gap 0.35 × size (about 6) | Correct (marigold), Incorrect (open) |
| `SectionHeader` | `section_header.dart` | Vertical; title plus band; gap 8 | — |
| `SectionTile` | `section_tile.dart` | Horizontal; list-tile padding 16 horizontal, at least 12 vertical (theme); leading knot, title, chevron | Unread, Current, Read |
| `DemoNotice` | `notices.dart` | Horizontal; 4 px marigold left rule; padding 16; expandable | Collapsed, Expanded |
| `DemoBadge` | `notices.dart` | Pill; fill `accent`; label `onAccent` | — |
| `ProfileButton` | `notices.dart` | Circular icon button; fill `actionSoft` (measure from the render) | — |
| `NavigationBar` | Material, themed | Height 72; stadium indicator `action`; 4 destinations | Home, Learn, AI Teacher, Practice selected |
| `NavigationRail` | Material, themed (wide layouts ≥ 840 dp) | Same destinations | — |
| `SourceCard` | inside `teacher_screen.dart` | Vertical; number badge (`signal`), page label, quote (`reading`), "Quote matches the page text" check, Open-page button | Verified, Unverified |
| `LoadingState`, `EmptyState`, `ErrorState` | `states.dart` | Vertical, centred; icon 48; gap 12; ErrorState has "Try again" | — |
| `OfflineCard` | `curriculum/presentation/offline_card.dart` | Card plus download button and progress | Not downloaded, Downloading, Downloaded, Damaged, Update available |

## 4. Responsive annotations (place on the frames)

- **Phone** (< 600 dp): one column, gutter 20, bottom `NavigationBar`.
- **600–839 dp:** one column, centred, maximum width 720.
- **≥ 840 dp:** `NavigationRail` with two columns (main 640 and aside 360):
  - Teacher: answer and Sources;
  - Reader: text and original page;
  - Home: journey and chapters;
  - Practice: chapters and progress;
  - Result: explanations split across the two columns.
- **200% text:** headings stop scaling at 1.5×; body text takes the full factor. Nothing clips (verified by goldens and an Android device check at 360 × 640 dp).
- **Landscape phone 700 × 450:** one column, scrolls; no fixed heights.

## 5. Prototype connections (page `07 Flows`, start frame `01 Sign in`)

| From | Interaction | To |
|---|---|---|
| 01 Sign in → Sign in button | On tap | 02 Choose class |
| 02 Choose → Continue | On tap | 03 Home |
| 03 Home → Open chapter | On tap | 05 Reader |
| 03 Home → Ask the teacher | On tap | 07 AI Teacher |
| 05 Reader → Open original page | On tap | 08 Source page |
| 07 AI Teacher → source card "Open page" | On tap | 08 Source page (back arrow returns to 07) |
| 07 AI Teacher → camera icon | On tap | 13 Photo question |
| 04 Learn → Download for offline reading | On tap | 04 Learn (Downloaded variant) |
| 09 Practice → Start | On tap | 10 Question → Submit → 11 Result |
| 11 Result → explanation source | On tap | 08 Source page |
| 03 Home / Profile → Progress | On tap | 12 Progress |
| NavigationBar items | On tap | 03 / 04 / 07 / 09 |

Use instant transitions: the app honours reduced motion.

## 6. Design decisions to annotate (at least 5 required; 8 provided)

1. **Sign in:** the hero states the promise "Learn from the page, not from guesses", and a permanent notice warns that demo accounts are throwaway. Firebase error codes are never shown raw.
2. **Home:** the subtitle says plainly that this version's books are self-authored demonstrations, not NCTB textbooks. The river map is a decorative stitched thread; the chapter knots repeat their information as text.
3. **AI Teacher:** every claim carries a terracotta [n] that pairs with a numbered source card. "Prepared demonstration answer, not generated live" sits above the answer, not in small print.
4. **Source page:** the printed page label (for example D-8) is shown with the PDF page index, the exact-quote check states its limit ("checks the wording, not whether the answer is right"), and the cited span is highlighted in marigold.
5. **Reader:** Tiro Bangla at 19/1.75 for book text, a measure capped at 720, and the original page one tap away (side by side on tablets).
6. **Practice result:** the score is graded on the server, so no answer key is on the device. The diamond tally is decorative and the score is also given as text.
7. **Photo question:** photos stay on the device, labelled "awaiting AI image support". The app does not pretend to understand images.
8. **Colour and contrast:** marigold is never body text on Day surfaces (2.3:1); it is a fill with indigo text. Every pair is tested (4.5:1 for text, 3:1 for edges).

## 7. Import checklist

- [ ] Fonts installed (Anek Bangla, Inter, Noto Sans Bengali, Tiro Bangla).
- [ ] Tokens imported (Tokens Studio), giving a Day and Night variable collection.
- [ ] 13 text styles and the `ink-shadow` effect created.
- [ ] The `AnswerKindNote` component with its four variants (see `DESIGN-SPECIFICATION.md §6`).
- [ ] The diamond-knot marker component (current and other, Day and Night) from `vectors/diamond-knot-*.svg`.
- [ ] Components in §3 built with variants and auto layout.
- [ ] 14 phone frames in Day; the same 14 in Night (switch the variable mode, then fix anything that does not follow).
- [ ] Tablet frames (at least Teacher and Source page in landscape).
- [ ] At least one 200% text frame (for example 07 AI Teacher at 320 dp).
- [ ] Reference PNGs hidden or deleted after rebuilding. **Final screens are built from components, not pasted screenshots.**
- [ ] Prototype connections from §5; start frame set.
- [ ] 8 annotations from §6.
- [ ] Share → Anyone with the link → **can view**. Paste the link above, in `README.md` and in the report.
- [ ] Each contributor works in their own account, so version history shows real authorship.
