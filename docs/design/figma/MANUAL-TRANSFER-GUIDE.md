# Building the Adhyay Figma file (manual steps for the team)

> **Updated in Phase E-02 for the current design, Aurora Forest.** Tokens are in `tokens/aurora-forest.tokens.json` (exported from the running theme); the screen inventory, colours, type, components and the AI Teacher states are in [DESIGN-SPECIFICATION.md](DESIGN-SPECIFICATION.md). Where this guide still names Jamdani-only elements (woven band, diamond tally, hero diamond field, marigold/indigo colours), follow the specification instead: the app no longer draws those. The diamond knot is still used for section and map markers (`vectors/diamond-knot-*`, Aurora colours).

CSE 464 §7.2 requires a **real Figma file with a shareable View link**, containing:

- all major screens;
- prototype arrows;
- colour and typography styles;
- light **and** dark designs;
- at least 5 annotated screens.

**None of this exists in Figma yet.** The outline also asks that Figma history shows each member's contribution (§6.1), which is another reason a team member must do this in their own Figma account.

Estimated effort: 3–5 hours for one person.

## 0. Prepare

1. Create a free Figma account (or a student or education plan) and a new design file named **"Adhyay AI – Aurora Forest (CSE 464)"**.
2. Install the fonts locally so text stays editable: Anek Bangla, Inter, Noto Sans Bengali and Tiro Bangla. All are free on Google Fonts, and the same OFL files are in `apps/mobile/assets/fonts/`.
3. Create pages: `Cover`, `Foundations`, `Components`, `Screens – Day`, `Screens – Night`, `Tablet`, `Flows`.

## 1. Colour and typography (Foundations page)

**Option A: Tokens Studio plugin (recommended).**

1. Install *Tokens Studio for Figma*.
2. Choose **Load from file**, then load `tokens/aurora-forest.tokens.json` (groups `palette.day`/`aurora.day` as set `Day`, `palette.night`/`aurora.night` as set `Night`); the old per-mode files as set `Night`.
3. Create **Themes** `Day` and `Night`.
4. Use **Styles & Variables → Create variables** to make one variable collection, *Aurora Forest*, with modes Day and Night.
5. Then **Create styles** for the 13 typography tokens.

**Option B: by hand.**

1. Create a variable collection *Aurora Forest* with modes `Day` and `Night`.
2. Add the colour variables from the tables in `DESIGN-SPECIFICATION.md §2`.
3. Create text styles from `README.md §2`.

**Check:** switching a frame's variable mode from Day to Night must change every colour. That gives the required dark designs without redrawing.

## 2. Components page

Build these as Figma components with variants:

| Component | Variants |
|---|---|
| Button | Filled / Outlined / Text / Icon × Default / Pressed / Disabled. Min height 52, pill radius, 1.5 px ink stroke on Filled |
| Input | Default / Focused / Error / Disabled. Stroke 1.5, radius 16 |
| Chip | Selected / Unselected |
| Card | Plain / Signature (ink stroke 1.5 plus drop shadow: x 0, y 4, blur 0, colour `ink`) |
| HeroPanel | Gradient fill from `hero` (see the sign-in render) |
| NavigationBar (4 items) and NavigationRail | — |
| DemoNotice | — |
| SourceCard | — |
| QuestionCard | Active / Answered / Correct / Incorrect |
| DiamondTally | — |
| States | Loading, Empty, Error + Try again, Offline banner |

Use auto layout, with padding and gaps from the `space` tokens.

## 3. Screens

For each folder in `screens/` (from `screens/index.json`):

1. Create a frame: iPhone 14/15 (390×844) for `390-light`, the same frame in Night mode for `390-dark`, and iPad Pro 11" for the `tablet` and `landscape-tablet` variants.
2. Place the PNG as a locked, 30%-opacity layer named `reference`.
3. **Rebuild the screen on top with your components and styles, then hide the reference.** A screenshot pasted into a frame is not an acceptable design.

Minimum set, phone Day and Night each: Sign in, Choose class, Home, Learn, Reader, AI Teacher answer, Source page, Practice, Practice question, Practice result, Progress, Photo question, Profile. That is 13 screens × 2 modes.

Tablet (Day): Teacher answer and Source page in landscape.

## 4. Prototype arrows (Flows page or directly on screens)

Wire the seven flows in `README.md §6`, using **On tap → Navigate to**, with Smart animate off (the app honours reduced motion). Set the starting point on Sign in.

## 5. Annotations

Add the 7 annotations in `README.md §7` next to their screens, using Figma's annotation tool or a sticky-note component. That is at least 5, as required.

## 6. Share

**Share → Anyone with the link → can view.** Copy the link into:

- `README.md` (section "Design");
- the final report (UI/UX Design);
- `docs/course/compliance-matrix.md` (row 7.2).

## Done when

- [ ] The variable collection has Day and Night modes, with every colour from the specification bound.
- [ ] 13 text styles exist.
- [ ] Components have variants.
- [ ] 13 phone screens in Day and Night, plus 2 tablet screens, are rebuilt (not pasted images).
- [ ] Prototype arrows exist for 7 flows.
- [ ] At least 5 annotations are placed.
- [ ] The View link is in the README and the report.
- [ ] Each team member's work is visible in the version history.
