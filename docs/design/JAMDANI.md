# Jamdani: Adhyay's visual identity

Jamdani is named after Bangladesh's hand-woven muslin (UNESCO Intangible Cultural Heritage), whose patterns are woven into an indigo ground with brighter supplementary threads. It replaced the earlier "Living Atlas" look (pale teal, Tiro Bangla headings).

**Source of truth: the code.** Tokens are in `apps/mobile/lib/app/theme/palette.dart`, typography and component themes in `theme.dart`, and motif widgets in `lib/shared/widgets/jamdani.dart`. Rendered references: `apps/mobile/test/visual/goldens/` (30 journey goldens and 32 for the B2 screens). **There is no Figma file**; one can be built from these.

## Colour

| Token | Jamdani Day | Jamdani Night | Use |
|---|---|---|---|
| `canvas` | `#F6F1E6` cotton | `#0E0B22` | Page background |
| `surface` | `#FFFCF5` | `#18143A` | Cards, inputs, sheets |
| `textPrimary` / `ink` | `#16113A` indigo ink | `#F5F2FF` / `#000000` | Text / signature outline and hard shadow |
| `action` | `#3522C7` electric indigo | `#FFC23A` marigold | Primary buttons, selected nav, chips |
| `accent` | `#FFB81C` marigold | `#FFC23A` | Badges, knots, tallies, labels on hero |
| `hero` | `#1E1758` | `#2A2170` | Indigo hero panels (both themes) |
| `signal` | `#B23A0E` terracotta | `#FF8F63` | Citation reference marks |
| `highlight` | `#FFE4AE` marigold wash | `#4D3A12` | Behind a cited passage |

Rules:

- Every text and boundary pair is tested by `test/theme/contrast_test.dart`: 4.5:1 for text and 3:1 for component edges. This covers text on the hero and text on marigold.
- Marigold is never body text on Day surfaces (2.3:1). It is a fill, with indigo text on it.

## Type

| Role | Face | Setting |
|---|---|---|
| Display, headlines, page and app-bar titles | **Anek Bangla** (variable, OFL 1.1), Bangla and Latin | `wght` 800 (titles 700); 34/30/24/21 px; scaled with the OS up to 1.5×, then held |
| UI body, labels, buttons | Inter, with Noto Sans Bengali for Bangla | 17/15/13 px body; labels 600–700 |
| Textbook passages | Tiro Bangla | 19/1.75. A book should still feel like a book |

## Form

- **Signature surface:** a 1.5 px ink outline plus a hard, unblurred 4 px shadow (`inkShadow`), like cut paper on a page. Use it only for the one or two things a screen is about: the hero, the active practice card, the selected answer, the chapter to revise.
- **Hero panel** (`HeroPanel`): an indigo ground with a woven diamond field that fades in from the lower trailing corner, clear of the text. Primary buttons inside it are marigold; secondary buttons are outlined in light.
- **Controls:** pill buttons with a 52 px minimum height; inputs with a 1.5 px outline and a 16 px radius; cards with a 22 px radius.
- **Motif:**
  - a woven band under every page title;
  - diamond knots for sections (filled marigold when current);
  - the Home map river drawn as a stitched thread;
  - the score tally (`DiamondTally`) as diamonds, marigold for correct answers.

  Every motif is decorative and excluded from semantics; the same information is always present as text.

## Layout

- **Phone:** one column, gutter 20, reading measure 720.
- **Wide (≥ 840 dp of available width):** two columns, main 640 and aside 360.
  - Home: journey beside chapters and how-it-works.
  - Practice: chapters beside progress and history.
  - Reader: text beside its original pages.
  - Attempt: question beside a live navigator.
  - Result: two columns of explanations.
- Text scaling to 200% is covered by goldens at 320 dp and at 700×450 landscape.
