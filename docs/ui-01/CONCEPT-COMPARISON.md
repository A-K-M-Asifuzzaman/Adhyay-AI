# Aurora concepts compared

Three directions built on one token system and one component set. This document compares them and recommends one. **The choice is the owner's**, and nothing beyond this comparison depends on it until UI-02 starts.

| | A. Aurora Forest | B. Obsidian Intelligence | C. Celestial Scholar |
|---|---|---|---|
| Idea | A calm study grove at dusk: emerald depths, mint light, academic gold | A precise instrument: charcoal glass, icy-blue signal, data first | A night library: midnight sky, lavender light, ivory pages, serif voice |
| Home | Greeting, a "continue reading" hero with a ring, ask-the-teacher panel, "Today's path" timeline, subject cards | Breadcrumb bar, a "next best action" card, KPI cards with sparklines, study chart, mastery-by-topic meters | Editorial masthead (Bangla date), a constellation learning path, a continue card, an invitation to ask, a thought for the day |
| Library | Shelves of generated covers | Filter chips and a cover grid | One featured book and a reading list |
| AI Teacher | Conversation with cited claims | Split console: answer and evidence side by side | Orb, a serif question, an answer page with numbered footnotes |
| Practice | Rings, stats and chart | Bento of meters and charts | A large serif score with three rings |
| Navigation | Floating pill with labels | Docked bar, rectilinear | Floating bar of icons with a light under the current one; labels announced, not shown |
| Type | Anek Bangla display, Inter text | Inter only, tight tracking, tracked uppercase labels | Tiro Bangla serif display, Inter text |
| Glass | σ 22, soft, rounded 12–32 | σ 16, thin, square-ish 6–18 | σ 28, deep, very round 14–36 |

**Screens** (each concept, both appearances, phone and tablet):

- `screenshots/<concept>/390x844/*-dark.png` and `*-light.png`;
- `screenshots/<concept>/768x1024/` and `1366x1024/`;
- captures from the running simulator build in `screenshots/simulator/`.

## Scores

Each criterion is scored 1–5 (5 is best). Contrast, blur counts and frame timings are measured; the other scores are design judgement, with the reasons given.

| Criterion | Forest | Obsidian | Celestial | Basis |
|---|---|---|---|---|
| Originality | 4 | 3 | 4 | Obsidian's dark-dashboard idiom is familiar from developer and finance tools. Forest's aurora-over-ridges and Celestial's constellation path with serif Bangla are uncommon in education apps |
| Premium feel | 4 | 4 | **5** | Celestial's editorial serif and deep glass feel the most crafted. Forest is rich but friendlier. Obsidian is premium in the "pro tool" sense |
| Mobile usability | **5** | 4 | 3 | Forest has a labelled pill bar, one big primary action and a scannable path. Obsidian is dense, with 11.5 px tracked labels. Celestial's bar shows no labels, and tall serif mastheads push content down |
| Bangla readability | **5** | 4 | 4 | Anek Bangla is drawn for on-screen Bangla, and Forest uses it for headings. Obsidian shows Bangla only through the Noto fallback in secondary text. Tiro Bangla is beautiful at display size but is a serif, so it is kept to headings |
| Accessibility | 4 | **5** | 3 | Obsidian has the widest contrast margins (lowest 5.90 on glass). Forest's tightest is 4.81 (light accent text), which passes but with little room. Celestial passes contrast, but its unlabelled navigation is a real usability cost for new learners even though screen readers get the labels |
| Educational suitability (ages 11–16) | **5** | 3 | 4 | Forest is calm, encouraging and path-oriented. Obsidian reads as analytics, better suited to older students or teachers. Celestial's footnoted teacher answers model citation well; the mood is aspirational but less "let's practise" |
| Animation potential | 4 | 3 | **5** | Aurora ribbons and growth suit Forest. Obsidian's motion should stay crisp and minimal. Celestial's stars, constellation and floating orb invite the most |
| Performance (measured, see below) | 4 | 3 | **5** | Celestial has the fewest glass panels and the lowest raster time. Obsidian has the most panels per screen |
| Maintainability | 4 | **5** | 3 | Obsidian has one family, small radii and rectilinear grids. Celestial relies on a custom constellation painter and serif metrics with bespoke layouts |
| **Total (of 45)** | **39** | 34 | 36 | |

### Measured inputs

Contrast is the lowest ratio for any text colour over its glass. The other columns come from the 390×844 dark phone screens and the iOS-simulator debug builds.

| Measure | Forest | Obsidian | Celestial |
|---|---|---|---|
| Lowest text contrast on glass, dark / light | 5.25 / 4.81 | 7.85 / 5.90 | 6.50 / 5.44 |
| BackdropFilters on screen (home / library / teacher / practice) | 5 / 2 / 5 / 5 | 8 / 4 / 6 / 7 | 4 / 5 / 3 / 4 |
| Mean raster time per frame, iPhone 17 simulator, debug | 4.99 ms | 5.04 ms | 3.70 ms |
| Mean raster time per frame, iPad Pro 11 simulator, debug | 6.21 ms | 5.94 ms | 4.72 ms |

Simulator debug timings are relative indicators only; they are not device performance (see the handoff).

## Recommendation

**Aurora Forest** is the recommended direction for Adhyay's learners.

- It scores best on the criteria that matter most for this product: mobile usability, Bangla readability and suitability for school students.
- Its weakest point, the light-mode accent contrast margin, is a token adjustment rather than a structural one.

If Forest is chosen, two things from the other concepts are worth carrying into UI-02:

- **Celestial's AI Teacher answer page:** a serif question, the answer as a page and numbered footnotes for citations. It presents grounded answers best of the three.
- **Obsidian's mastery-by-topic meters** for the progress view, which are the clearest at-a-glance data display.

If Celestial is chosen, its navigation should show labels (at least for the selected item) before it reaches learners. If Obsidian is chosen, its label size and its blur count per screen should be revisited.

This is a recommendation only. The owner selects the direction.
