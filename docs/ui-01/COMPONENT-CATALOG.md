# Aurora component catalogue

All components live in `apps/mobile/lib/design/aurora/` and are exported from `aurora.dart`. Each reads `AuroraTokens.of(context)`, so one implementation serves all three concepts. Where a concept changes shape (for example Obsidian's square buttons or Celestial's label-less bar), the component branches on `t.concept`.

The live gallery is the "Kit" tab of the showcase:

```sh
flutter run -t lib/showcase/main.dart
```

Its renders are in `screenshots/<concept>/390x844/gallery-*.png`.

## Shared behaviour

`AuroraPressable` is the one interaction primitive behind every tappable component. It provides:

- **Semantics:** a button with an enabled flag, a selected flag (where relevant) and one label.
- **Keyboard:** focusable; Enter and Space activate it through `ActivateIntent`; a disabled control leaves the focus order.
- **Focus:** a 2 px `focusRing` border, shown only for keyboard focus.
- **Press:** scales to 0.97 over `motionFast` (not under reduced motion) and gives a selection haptic.
- **Hover:** a pointer cursor and a hover state for tablets with trackpads.
- **Disabled:** 45 % opacity and no response.

## Catalogue

**Legend:** ✓ implemented and tested · ○ implemented, not separately tested · — not applicable.

### Surfaces and controls

| Component | Purpose and key parameters | Semantics | Keyboard and focus | Loading | Disabled | Error |
|---|---|---|---|---|---|---|
| `AuroraGlassPanel` | Frosted surface. `strong` (reading text), `raised` (casts a shadow), `tint`, `radius`, `padding` | Transparent: its content speaks | — | — | — | — |
| `AuroraGlassButton` | Main action. `kind`: primary, glass or quiet; `icon`; `loading`; `expand` | ✓ button + label; "…, in progress" while loading | ✓ Enter/Space, ring | ✓ spinner (static under reduced motion) and ignores presses | ✓ | — (the screen shows `AuroraErrorState`) |
| `AuroraIconButton` | Icon action. `tooltip` is required and is the accessible name; `selected`; `badge` | ✓ | ✓ | — | ✓ | — |
| `AuroraSearchField` | Glass text field with a clear button. `hint`, `onChanged`, `enabled` | Text field (Material) with hint as label | Native text focus | — | ✓ | — |
| `AuroraNavigationBar` | Phone navigation. Forest: floating pill with labels. Obsidian: docked bar. Celestial: floating, icons with a light under the current one | ✓ each item is a button with a label and a selected flag; Celestial labels are announced though not shown | ✓ | — | — | — |
| `AuroraNavigationRail` | Tablet navigation. `leading` (the orb), `extended` (labels beside icons at ≥ 1200 px) | ✓ | ✓ | — | — | — |
| `AuroraSectionHeader` | Eyebrow, title and an optional action link | ✓ header | Action is focusable | — | — | — |
| `AuroraModalSheet` and `showAuroraModalSheet` | Glass sheet over a scrim, with a drag handle and the concept's motion | ✓ scoped route with a named title | ○ Built on `showModalBottomSheet`: focus stays inside the sheet, and the scrim and Esc close it (Material's route behaviour, not separately tested) | — | — | — |

### Data and content

| Component | Purpose and key parameters | Semantics | Keyboard and focus | Loading | Disabled | Error |
|---|---|---|---|---|---|---|
| `AuroraProgressRing` | Ring with a gradient tip. `value`, `label`, `size`, `stroke`, `center`, `color` | ✓ label and value "NN%" | — | — | — | — |
| `AuroraStatCard` | KPI. `value`, `caption`, `icon`, `delta`, `trend` (sparkline) | ✓ one combined sentence | — | — | — | — |
| `AuroraChartCard` | Bars or line. `title`, `summary`, `values`, `labels`, `highlightLast` | ✓ title plus a summary in words, which is what a screen reader hears | — | — | — | — |
| `AuroraSubjectCard` | Subject with icon, Bangla subtitle and progress. Stacks under large text | ✓ | ✓ when `onTap` | — | ○ (no `onTap`: not a button) | — |
| `AuroraBookCard` | Generated cover (no images), progress and badge. Optional `heroTag` | ✓ | ✓ | — | ○ | — |
| `AuroraAssistantOrb` | The AI Teacher's presence. `state`: idle (breathes) or thinking (orbiting light); `onPressed` | ✓ image, or a button when tappable, named "Ask the AI Teacher" | ✓ when tappable | ✓ the thinking state | — | — |

### States

| Component | Purpose and key parameters | Semantics | Keyboard and focus | Loading | Disabled | Error |
|---|---|---|---|---|---|---|
| `AuroraEmptyState` | Nothing to show yet, with an optional action | ✓ | Action focusable | — | — | — |
| `AuroraLoadingState` | Work in progress, with `label` | ✓ live region | — | ✓ | — | — |
| `AuroraErrorState` | Failure with `onRetry` | ✓ live region; retry is a named button ("Try again") | ✓ | — | — | ✓ |
| `AuroraPermissionState` | A permission is needed (camera, notifications), with an action | ✓ | ✓ | — | — | — |

### Support

| Component | Purpose |
|---|---|
| `AuroraBackdrop` | The painted background of each concept: Forest ridges and aurora ribbons; Obsidian perspective grid and planes; Celestial stars and a horizon. It sits inside a `RepaintBoundary` and is static. Lightweight paints a plain gradient |
| `AuroraReveal` | Staggered entrance (see the motion spec) |
| `AuroraTextScaler` | Non-linear text scaling for headings |
| `auroraReducedMotion(context)` | True under platform reduced motion or the lightweight appearance |
| `auroraLargeText(context)` | True from about 130 % text; layouts stack instead of squeezing |

## Tests

These are in `apps/mobile/test/design/aurora_components_test.dart` (25 tests):

- contrast for every concept, appearance and lightweight combination;
- button semantics and Enter activation, disabled and loading states, and 48-point targets;
- navigation semantics and selection;
- ring and chart semantics;
- the error-state live region and retry;
- reduced motion: no animation or loop, and instant navigation selection;
- the lightweight appearance has no `BackdropFilter`;
- adaptive navigation by width;
- every showcase screen at 200 % text on 360 px, with no overflow and real fonts;
- the fixture notice on every screen;
- Bangla glyph coverage in every style;
- `AuroraTextScaler` maths;
- the OFL licences;
- production never imports the showcase or the concepts.

The 72 screenshots in `test/design/aurora_screenshots_test.dart` double as golden tests (tag `golden`, rendered on macOS like the existing goldens).

## Known gaps for UI-02

- **Maths wraps mid-expression.** The maths sample line wraps inside an expression on narrow phones (visible in the gallery). Expressions need non-breaking spaces or a dedicated maths text component.
- **Reduce Transparency is not wired up.** Lightweight is a manual toggle in the showcase; it should follow the platform's Reduce Transparency setting and a learner preference.
- **Thin per-component error states.** Error is a screen-level state (`AuroraErrorState`). Field-level validation styling for `AuroraSearchField` and future form fields is not designed yet.
- **Production adoption** of these components is UI-02 scope and has not started.
