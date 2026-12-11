# Phase UI-01 handoff: Adhyay Aurora design system

**Status:** three visual concepts and one design system are ready for the owner to choose a direction. UI-02 (applying the chosen direction to production screens) has not started and waits for that choice.

| | |
|---|---|
| Branch | `feature/ui-01-adhyay-aurora-design-system` |
| Base | `1f13365` (end of D-R2.3), private repository |
| Pushed / merged / deployed | No / No / No |

## What was delivered

| Item | Location |
|---|---|
| Design tokens (`ThemeExtension`), three concepts × dark/light × lightweight | `apps/mobile/lib/design/aurora/aurora_tokens.dart`, `aurora_concepts.dart` |
| Painted backdrops | `apps/mobile/lib/design/aurora/aurora_backdrop.dart` |
| Components (glass, buttons, navigation, data, content, states, motion helpers) | `apps/mobile/lib/design/aurora/` (barrel: `aurora.dart`) |
| Developer-only showcase, a separate entry point | `apps/mobile/lib/showcase/` |
| Tests | `apps/mobile/test/design/aurora_components_test.dart` (25), `aurora_screenshots_test.dart` (72 goldens) |
| Screenshots | `docs/ui-01/screenshots/` (see below) |
| Research, tokens, catalogue, motion, comparison | `docs/ui-01/*.md` |

### Running the showcase

From `apps/mobile`:

```sh
flutter run -t lib/showcase/main.dart                              # interactive: concept, appearance and lightweight in the top-right menu
flutter run -t lib/showcase/main.dart --dart-define=AURORA_TOUR=true      # cycles every concept, appearance and screen every 4 s
flutter run -t lib/showcase/main.dart --dart-define=AURORA_TOUR=true --dart-define=AURORA_LIGHTWEIGHT=true
```

The production entry point (`lib/main.dart`) is unchanged and never imports the showcase or the design system. A test enforces this.

## Screenshots

**Flutter renders** (lossless PNG, also the golden files): `docs/ui-01/screenshots/<concept>/<size>/<screen>-<appearance>.png`. These are 72 images:

| Size | Screens | Appearances |
|---|---|---|
| 390×844 (reference phone) | home, library, teacher, practice, gallery | dark and light |
| 360×640 | home, teacher | dark; plus `home-dark-text200` at 200 % text |
| 430×932 | home, practice | dark |
| 768×1024 (tablet) | home, library | dark and light |
| 1366×1024 (large landscape tablet) | home, library | dark and light |
| 390×844 | `home-dark-lightweight`, the lightweight appearance | dark |

**Running build on iOS simulators** (JPEG, reduced size), from the showcase tour in a debug build captured with `simctl`:

| Simulator | Contents |
|---|---|
| `simulator/iphone-17-402x874/<concept>/` | All 5 screens × dark and light, 30 images |
| `simulator/ipad-pro-11-834x1210/<concept>/` | Home, library and teacher × dark and light, 18 images |

No Android emulator image is configured on this machine, so there are no Android captures. The Android build itself succeeds (below).

## Verification

| Check | Result |
|---|---|
| `flutter analyze` | No issues |
| `dart format --set-exit-if-changed lib test integration_test` | Clean |
| `flutter test`, full suite | **566 passed, 4 skipped.** This includes 428 non-golden tests, among them every existing security, rights, privacy and exposure suite unchanged, plus 138 goldens (72 new) |
| Backend `pytest` | **615 passed** |
| `ruff check`, `ruff format --check`, `uv lock --check` | Clean |
| `flutter build apk --debug` (production) | Built |
| `flutter build apk --debug -t lib/showcase/main.dart` | Built |
| `flutter build ios --simulator --debug` (production) | Built |
| Showcase on the iPhone 17 and iPad Pro 11 simulators (iOS 26.5) | Ran, captured, no exceptions in the logs |
| Production files changed since `1f13365` | None (only `lib/design/`, `lib/showcase/`, `test/design/` and `docs/ui-01/`) |

Toolchain: Flutter 3.44.6 stable.

The integration tests under `integration_test/` need a device run. They were not re-run because no production code changed.

## Performance observations

**What was measured.** The showcase logs Flutter's `FrameTiming` averages per 120 frames during the tour (`AURORA_FRAMES …`). These are **debug builds on iOS simulators**, which render on the Mac's GPU. Profile and release modes are unavailable on the simulator. The numbers are useful for comparing the concepts with each other and with lightweight mode. They are **not** device performance, and no claim is made about any physical phone.

| Simulator | Concept | Mean build | Mean raster | Median raster | Worst 120-frame window |
|---|---|---|---|---|---|
| iPhone 17 | Forest | 1.16 ms | 4.99 ms | 4.85 ms | 6.72 ms |
| iPhone 17 | Obsidian | 1.02 ms | 5.04 ms | 5.01 ms | 5.87 ms |
| iPhone 17 | Celestial | 0.99 ms | 3.70 ms | 3.48 ms | 5.07 ms |
| iPad Pro 11 | Forest | 0.89 ms | 6.21 ms | 4.84 ms | 11.29 ms |
| iPad Pro 11 | Obsidian | 0.77 ms | 5.94 ms | 5.05 ms | 9.98 ms |
| iPad Pro 11 | Celestial | 0.68 ms | 4.72 ms | 3.53 ms | 9.90 ms |

**Lightweight vs standard** (iPhone 17): lightweight raster was 1.65–2.69 ms per frame against 3.5–5 ms standard. More importantly, a settled lightweight screen produces **no frames at all**, because nothing loops. Only screen changes produced frames: 3 timing windows over a two-minute tour, against 43 in standard. The higher build time in those lightweight windows (about 6 ms) is the screen-change rebuild itself, not steady state.

**BackdropFilters on screen** (390×844, dark):

| Screen | Forest | Obsidian | Celestial |
|---|---|---|---|
| Home | 5 | 8 | 4 |
| Library | 2 | 4 | 5 |
| Teacher | 5 | 6 | 3 |
| Practice | 5 | 7 | 4 |

**Findings:**

1. **The orb is the main standing cost.** Standard mode keeps rendering frames only because the orb's 3.6 s loop runs. Each of those frames re-composites every blurred panel. Stopping the loop after a few cycles, off screen and in the background (proposed in the motion spec) would make settled screens nearly free.
2. **Blur count drives raster time.** Celestial has the fewest panels and the lowest raster despite the largest σ (28). Obsidian has the most panels. Keep to about 5 blurred panels per phone screen. Use `strong` or solid glass for long lists rather than many small blurred tiles.
3. **Backdrops are static and isolated.** Each is painted once inside a `RepaintBoundary`, and the orb has its own boundary.
4. **The worst windows are on the gallery and on wide screens** (iPad, where more and larger panels are visible). They stay under a 16.7 ms frame in this setup but need checking on a real mid-range Android device before UI-02 ships glass to production.
5. **Lightweight should be a real setting** in UI-02: the learner's choice, the platform's Reduce Transparency, and possibly a default on low-RAM Android devices.

## Accessibility findings

- **Contrast:** every text colour passes WCAG AA (4.5:1) over its real composited glass in every concept, appearance and lightweight combination. The tightest is Forest light accent text at 4.81. The full table is in DESIGN-TOKENS.md.
  - *Caveat:* text is not checked against the backdrop "glow" colour, because layouts don't place text there. UI-02 screens must keep that rule.
- **Semantics:** every control has one accessible name, a role, and enabled or selected state. Charts and stat cards speak a sentence. Loading and error states are live regions. Icon buttons require a tooltip.
- **Keyboard:** every control is focusable with a visible 2 px ring; Enter and Space activate; disabled controls leave the focus order.
- **Targets:** at least 48 × 48 everywhere (tested).
- **Large text:** every screen of every concept renders at 200 % on 360 px without overflow (tested with real fonts).
  - Layouts stack under large text.
  - Headings scale non-linearly so long words are not broken.
  - Navigation labels clamp at 130 %.
- **Reduced motion:** nothing moves or loops, and this is tested. A gap was found and fixed during this phase: navigation selection used to animate under reduced motion.
- **Status bar:** it was dark-on-dark over dark appearances in the running build. Found from the simulator captures and fixed.
- **Open items:**
  - **Celestial navigation:** labels are not shown (they are announced).
  - **Maths wrapping:** maths lines wrap mid-expression on narrow phones.
  - **Reduce Transparency:** not yet wired to lightweight.
  - **Not yet tested with assistive tech:** VoiceOver and TalkBack have not been used on devices.

## Trade-offs

- **Glass vs cost.** Real backdrop blur gives the premium depth the brief asks for, at a GPU cost that grows with panel count. Lightweight keeps the look's colours and structure without blur.
- **One component set vs three identities.** Concepts differ through tokens, painted backdrops, layouts and a few `t.concept` branches (button and navigation shape). This keeps maintenance to one component library. The cost is that very different concepts would need more branches.
- **Bundled fonts:** about four OFL font files ship with the app. This guarantees Bangla conjunct shaping and identical rendering across devices, at a cost in app size.
- **Screenshots double as goldens.** They are real renders that guard against regressions, but they are macOS-rendered, so CI on Linux skips them (as with the existing goldens).

## Limitations

- **Reference site:** the Sorvo demo could not be rendered (no working browser in this environment). Only its stylesheet was studied. See DESIGN-RESEARCH.md.
- **Platform guidelines:** Apple HIG and Material guidance were applied from prior knowledge, not fetched this phase.
- **No physical-device measurements.** Simulator debug timings are indicative only.
- **No Android captures:** no emulator image is configured.
- **All showcase data is design fixture data.** It is self-authored and labelled on every screen. No textbook content was used.

## Commits on this branch

| Commit | Message |
|---|---|
| `0561b67` | feat(design): Adhyay Aurora tokens, three concepts and glass components |
| `53b57b9` | feat(design): developer-only showcase of the three Aurora concepts |
| `9d52b4b` | test(design): contrast, semantics, focus, motion and large-text checks for Aurora |
| `e0556ce` | docs(ui-01): rendered screenshots of the three concepts |
| `a0fe42d` | feat(design): lightweight tour and capture markers in the showcase |
| `45ff9e6` | docs(ui-01): captures from the running showcase on iOS simulators |
| `02a9572` | fix(design): navigation changes selection without animating under reduced motion |
| `9bf6c14` | fix(design): status bar follows the showcase appearance |

The commit that adds this document follows them.

## Next step

1. **Choose a direction.** The owner chooses A, B or C, or a blend. The recommendation and its reasons are in CONCEPT-COMPARISON.md.
2. **Then UI-02** applies the chosen tokens and components to production screens, behind the existing security behaviour. That includes:
   - wiring lightweight to Reduce Transparency;
   - the orb loop limit;
   - maths text;
   - device testing on a mid-range Android phone and with VoiceOver and TalkBack.
