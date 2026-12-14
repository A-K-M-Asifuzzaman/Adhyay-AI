# Workstream D: animated, interactive visualizations

Branch `flagship/d-visual`. Contract §4.3 payloads, validated on both sides.

## Status

- Mobile: `apps/mobile/lib/features/visual/`
  - `visual_models.dart`: pure Dart. `Visualization.parse(payload)` (strict validation, sealed
    model per type), the maths/physics (`Rational` exact steps, `niceTicks`, `formatNumber`).
  - `visual_painters.dart`: one `CustomPainter` per type; colours from `AuroraV3Theme`
    (light and dark).
  - `visualization_view.dart`: `VisualizationView(payload:)`. Play/pause, step back/forward,
    replay; sliders/steppers within validated bounds; `Semantics` label with the current state
    (localized, Bangla digits via `localDigits`); reduced motion (`auroraReducedMotion`) shows the
    finished state and steps without animation; invalid payload shows `alt_text` or nothing.
- Backend: `services/api/visualization.py`: `validate`, `for_math`, `for_concept`.
- l10n: one contiguous `visual*` block at the end of `app_en.arb` / `app_bn.arb`.

## Bounds (identical in Dart and Python)

Contract bounds, plus these where the contract says only "bounded" or leaves a value open:
coordinate_graph |m|, |c| ≤ 1000; motion |u| ≤ 1000, |a| ≤ 100; wave 0 < amplitude ≤ 100,
0 < frequency ≤ 1000, 0 < wavelength ≤ 1000; number_line marks and interval inside [min, max],
interval lo < hi; alt_text a string of at most 500 characters. Unknown top-level or param keys
are rejected. Integral floats (3.0) count as integers.

## Decisions

- `for_math` re-parses the problem text with `math_solver.parse` (read-only use) and reads only
  `solution.kind`; it never trusts the answer string. Linear equations are scaled to whole
  coefficients (same solution). Only the variable `x` is visualised.
- `for_concept` is a priority-ordered keyword map (wave > Pythagoras > straight-line graph >
  motion > fraction > number line). Short Bangla words that occur inside other words (হর, লব)
  are deliberately not keywords.
- Wave sliders range from ¼× to 4× the payload value (capped at the bound); the x window and
  the y scale stay fixed so changes are visible. Time runs four periods of the starting
  frequency, so a higher frequency moves faster.

## How to resume / integrate

- Tests: `flutter test test/features/visual_models_test.dart test/features/visualization_view_test.dart`
  (via heavy.sh); `python -m pytest services/api/tests/test_visualization.py -q`.
- Integration needs a coordinator decision: `test/architecture/layering_test.dart` forbids
  `features/tutor` importing `features/visual`. Either move `features/visual` to
  `shared/visual` at merge, or allow `features/visual` as a shared feature in that test.
- B attaches `visualization.for_math(...)` / `for_concept(...)` output (already validated) to the
  final answer; A renders `VisualizationView(payload: answer['visualization'])`.

## ShikkhaAI classification (read-only reference)

| File | Class | Reason |
|---|---|---|
| frontend/components/chat/FunctionPlot.tsx | ADAPT_TO_ADHYAY | Sampling with finiteness checks and padded ranges reused as ideas; its free-form expression compiler is not ported because payloads carry typed params only, never expressions. |
| frontend/components/chat/Mermaid.tsx | DO_NOT_USE | Web-only library rendering model-written diagram code; Adhyay never renders payload code. |
| frontend/components/chat/Markdown.tsx | REFERENCE_ONLY | react-markdown/KaTeX web stack; Adhyay shows verified math steps as text (`AuroraMathText`). |
| frontend/lib/viz.ts | ADAPT_TO_ADHYAY | `niceTicks` ported to Dart (owner's own code, no third-party source). Palette/money formatters not used. |
| frontend/components/charts/* | ADHYAY_ALREADY_BETTER | Analytics dashboards (heatmap, reliability, histograms); Aurora has `AuroraChartContainer` and none of these are learner visualizations. |

No third-party code was copied; nothing new was added to pubspec or pyproject.
