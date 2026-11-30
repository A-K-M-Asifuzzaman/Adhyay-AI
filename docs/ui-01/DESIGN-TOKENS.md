# Aurora design tokens

All visual decisions are data in `AuroraTokens`, a `ThemeExtension` in `apps/mobile/lib/design/aurora/aurora_tokens.dart`. The values for each concept and appearance live in `aurora_concepts.dart`.

```dart
final tokens = auroraTokens(AuroraConcept.forest, Brightness.dark, lightweight: false);
MaterialApp(theme: auroraTheme(tokens));   // Material picks up colours and type
final t = AuroraTokens.of(context);        // components read tokens
```

`auroraTheme` maps the tokens onto a Material 3 `ColorScheme` and `TextTheme`, so stock Material widgets used inside a concept also follow it. `lerp` is implemented for every token, so theme changes animate.

## Token groups

| Group | Tokens | Notes |
|---|---|---|
| Ink | `ink`, `inkMuted`, `inkFaint` | `inkFaint` is decorative or disabled only; it is not a text colour |
| Accent | `accent`, `onAccent`, `accentSoft`, `highlight` | `onAccent` is button text on a solid accent |
| Status | `success`, `warning`, `danger`, `info` | |
| Ground | `canvas`, `backdrop` (5 colours: deep → light → glow) | `backdrop` feeds the painted background |
| Glass | `glassFill`, `glassFillStrong`, `glassSolid`, `rim`, `hairline`, `sheen`, `scrim` | `strong` is for reading text; `solid` for lightweight |
| Blur | `blurSigma`, `blurSaturation`, getter `blurs` | `blurs` is false in lightweight |
| Elevation | `shadow`, `shadowRaised` | Two layers: contact plus ambient; only raised panels use them |
| Shape | `radiusSm`, `radiusMd`, `radiusLg`, `radiusXl` | |
| Spacing | `space[0..9]` = 0, 4, 8, 12, 16, 20, 24, 32, 40, 56 | Shared by all concepts |
| Type | `display`, `headline`, `title`, `body`, `label`, `caption`, `numeric` | Every style has a Bangla-capable fallback chain |
| Icons | `iconSm` 18, `iconMd` 22, `iconLg` 28 | Static |
| Touch | `minTouch` 48 | Static |
| Charts | `chart` (6 colours) | Series order: primary, secondary, … |
| Motion | `motionFast`, `motionBase`, `motionSlow`, `ease`, `easeEmphasized` | See MOTION-SPECIFICATION.md |
| Focus | `focusRing` | 2 px ring on keyboard focus |
| Contrast | `minTextContrast` 4.5 | WCAG 2.2 AA for body text |

## Per-concept values

### A. Aurora Forest

Deep emerald, mint and warm academic gold.

| Token | Dark | Light |
|---|---|---|
| ink / muted | `#EEF6F0` / `#B9D2C4` | `#0D241B` / `#3A584B` |
| accent / onAccent | `#86E3BE` / `#04231A` | `#0E6B4D` / white |
| highlight | `#E9C57E` | `#6B4705` |
| canvas | `#06120E` | `#E7F0EA` |
| glass / strong / solid | `#0C2A21` @ 55 % / `#0A231B` @ 76 % / 95 % | white @ 65 % / 82 % / `#F7FBF8` @ 96 % |
| blur σ / saturation | 22 / 1.55 | 22 / 1.4 |
| radii | 12 / 18 / 26 / 32 | same |
| type | Anek Bangla display (34/600) and headline (24/600); Inter title 17, body 15/1.5, label 13, caption 12.5; numeric 30 tabular | same |
| motion | 160 / 320 / 560 ms; ease `Cubic(0.22, 1, 0.36, 1)` | same |

### B. Obsidian Intelligence

Charcoal and navy, with restrained icy blue and violet.

| Token | Dark | Light |
|---|---|---|
| ink / muted | `#EEF1F8` / `#A9B2C6` | `#0C1019` / `#465066` |
| accent / onAccent | `#93D5FF` / `#041320` | `#2F49C9` / white |
| highlight | `#BBA6FF` | `#5B3FC4` |
| canvas | `#07090E` | `#E9ECF2` |
| glass / strong / solid | `#121622` @ 64 % / `#0F131D` @ 82 % / 96 % | white @ 70 % / 86 % / `#FAFBFD` @ 97 % |
| blur σ / saturation | 16 / 1.25 | 16 / 1.2 |
| radii | 6 / 10 / 14 / 18 | same |
| type | Inter throughout: display 32/700 at −0.9 tracking; headline 21; title 15.5; body 15/1.5; tracked uppercase label 11.5; numeric 30 tabular | same |
| motion | 120 / 220 / 380 ms; ease `Cubic(0.3, 0, 0, 1)` | same |

### C. Celestial Scholar

Midnight blue, soft lavender and warm ivory.

| Token | Dark | Light |
|---|---|---|
| ink / muted | `#F6F1E6` / `#CAC4DC` | `#1B1736` / `#4B4568` |
| accent / onAccent | `#CBBDFF` / `#17113A` | `#5543C0` / white |
| highlight | `#F2D9A6` | `#6C4606` |
| canvas | `#060918` | `#F6F1E7` |
| glass / strong / solid | `#151A40` @ 48 % / `#121638` @ 72 % / 95 % | white @ 62 % / `#FFFDF8` @ 82 % / `#FFFCF6` @ 97 % |
| blur σ / saturation | 28 / 1.5 | 28 / 1.3 |
| radii | 14 / 20 / 28 / 36 | same |
| type | Tiro Bangla serif display (38/400) and headline (26); Inter title 16, body 15.5/1.6, label 13; serif numeric 34 | same |
| motion | 180 / 380 / 680 ms; ease `Cubic(0.16, 1, 0.3, 1)` | same |

## Lightweight appearance

`auroraTokens(..., lightweight: true)` keeps every colour but:

- `blurs` becomes false, so glass uses `glassSolid` with no `BackdropFilter`;
- the backdrop paints a plain gradient instead of procedural artwork;
- motion is off (`auroraReducedMotion` is true), so the orb does not loop and content does not reveal.

## Measured contrast

The test `aurora_components_test.dart` recomputes these minimum ratios. Each is the worst case over the glass and strong-glass fill, composited on each of the four backdrop ground colours and then on the canvas. The highlight "glow" colour, `backdrop[4]`, is excluded because text is not placed over the glow.

| Concept / appearance | ink | muted | accent | highlight | onAccent on accent |
|---|---|---|---|---|---|
| Forest dark | 7.86 | 5.39 | 5.66 | 5.25 | 10.90 |
| Forest light | 12.09 | 5.80 | **4.81** | 6.14 | 6.50 |
| Obsidian dark | 14.77 | 7.85 | 10.50 | 7.96 | 11.80 |
| Obsidian light | 15.79 | 6.70 | 5.97 | 5.90 | 7.20 |
| Celestial dark | 9.88 | 6.59 | 6.50 | 8.08 | 10.41 |
| Celestial light | 13.13 | 6.83 | 5.44 | 6.38 | 7.12 |

In the lightweight appearance every value rises; the lowest is 6.20, Forest light accent. Everything passes AA (4.5). The tightest margin is the Forest light accent used as text (4.81).
