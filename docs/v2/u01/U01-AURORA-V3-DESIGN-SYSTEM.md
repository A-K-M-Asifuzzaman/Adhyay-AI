# ADHYAY AI V2 — U-01: Aurora 3.0 Design System & Reference Home Implementation

## 1. Existing UI Audit (Baseline `48325d6`)

Inspected the Flutter application across `lib/app/`, `lib/core/`, `lib/design/aurora/`, `lib/features/`, `lib/shared/`, and `lib/l10n/` (Riverpod 3 + GoRouter 18 + Material 3 + localized `app_en.arb`/`app_bn.arb`), plus existing visual goldens (`home`, `learn`, `reader`, `teacher-answer`, `source-citation`).

### Strengths Retained
- Strong layered architecture (`app -> features -> shared -> core`, `design/aurora` dependency-free, enforced by `test/architecture/layering_test.dart`).
- Strict authorization, offline isolation, privacy cover (`PrivacyCover`), and revision-bound progress filtering on Home and Reader.
- Verified accessibility foundations: 48dp touch targets, `headingScaler` non-linear scaling, `AuroraMotion` reduced-motion policy, and WCAG 2.2 AA contrast tests.
- Solid Bengali localization with localized Bengali numerals (`localDigits`), `TiroBangla` long-form textbook reading typography, and offline-capable demo bundle.

### Visual, Accessibility & Usability Weaknesses Identified
1. **Heavy Frosted Glass & Decorative Backdrop Clutter**: `AuroraBackdrop` painted misty mountain ridges behind `BackdropFilter` glass panels on Home, Learn, Teacher, and Practice, softening figure-ground contrast, creating a muddy green-on-green light mode, and adding unnecessary GPU compositing passes.
2. **Low Visual Hierarchy on Home**:
   - The `Demonstration book` pill floated awkwardly above the hero card, competing with the `Demonstration` badge inside it.
   - Stacked hero pills (`Open chapter` / `Ask the teacher`) pushed primary learning tools below the fold on 393×852 phones.
   - `Explore subjects` rendered a single lonely row (`Your library`), while high-value learning capabilities already implemented in the app (Practice, Photo Question / Snap & Solve, Math Solver, Study Plan, Flashcards, Learning Insights) were buried on secondary tabs or pushed far down the scroll.
3. **Inconsistent Styling Across Screens**: `AdhyayCard`, `AuroraGlassPanel`, and screen-specific containers mixed opaque cards, frosted panels, and legacy borders with no unified semantic color roles for AI-generated content, verified textbook evidence, mastery, mistakes, or interactive simulations.
4. **Mixed-Language Display Typography**: `AnekBangla` + `Inter` had heavier display weight jumps in Bangla; pairing **Inter** (Latin & tabular numerals) with **Hind Siliguri** (Bangla UI & display, SIL OFL 1.1) produces far cleaner vertical rhythm, crisper conjuncts, and harmonious mixed-language legibility.
5. **Static Micro-Interactions**: Aside from `AuroraReveal`, the app lacked spring physics, interactive card feedback, shimmer skeletons, expandable educational blocks, success pulse cues, and consistent haptic patterns.

---

## 2. Aurora 3.0 Design Rationale

Aurora 3.0 synthesizes six reference principles into an original Bangladeshi academic identity:

- **Apple** — Quiet Soft Ivory (`#F6F8F3`) and Midnight Canopy (`#101815`) canvases, disciplined typographic hierarchy, and clean hairline-separated cards.
- **Linear** — 1px structural borders, restrained shadows (zero in lightweight mode), snappy spring micro-interactions, and high-precision density.
- **Brilliant** — Tactile, inviting interactive surfaces, vibrant Emerald (`#10B981`) and Lime (`#BDEB75`) progress accents, and reusable patterns for future Science Labs and Math Playgrounds.
- **Duolingo** — Clear progression rings, honest milestone achievement cards, and subtle celebratory feedback tied strictly to real learner activity.
- **Khanmigo** — Prominent, welcoming AI Teacher spotlight with a distinct Violet (`#8B7CF6`) identity separate from textbook surfaces.
- **NotebookLM** — Dedicated Verified Textbook Evidence semantic tokens (Deep Teal-Forest + Amber quote border) so grounded citations are unmistakable.

---

## 3. Complete Design Token System (`lib/design/aurora/aurora_v3_tokens.dart`)

### Core Brand Palette
| Token | Hex | Role |
|---|---|---|
| `AuroraPalette.deepForest` | `#092E28` | Primary light-mode ink, primary CTA fill, hero surface ground |
| `AuroraPalette.emerald` | `#10B981` | Learning progress fills, progress rings, positive signals |
| `AuroraPalette.emeraldBright` | `#34D399` | Dark-mode primary CTA & active indicators |
| `AuroraPalette.lime` | `#BDEB75` | Hero CTA highlight, mastery accent, peak chart bar |
| `AuroraPalette.softIvory` | `#F6F8F3` | Light-mode editorial canvas |
| `AuroraPalette.midnight` | `#101815` | Dark-mode canvas |
| `AuroraPalette.violet` | `#8B7CF6` | AI-generated content & AI Teacher identity |
| `AuroraPalette.amber` | `#F5BE62` | Warnings, revision cues, citation highlight marks |

### Semantic Educational Color Roles (`AuroraSemanticTone`)
Every semantic role pairs `foreground` (>= 4.5:1 WCAG AA on `surface` and cards), `accent`, `surface`, and `border` in both Light and Dark themes:
- `learningProgress` (Emerald)
- `mastery` (Olive-Lime / Lime)
- `correct` (Green-Emerald)
- `mistake` (Crimson)
- `warning` (Amber)
- `aiContent` (Violet)
- `verifiedEvidence` (Deep Teal-Forest)
- `simulation` (Cerulean — reserved for interactive labs & math playgrounds)

### Typography & Bundled Font Licenses
- **UI & Display**: `Inter` (SIL OFL 1.1, `assets/fonts/Inter-OFL.txt`) with `['HindSiliguri', 'NotoSansBengali']` fallback (`assets/fonts/HindSiliguri-OFL.txt`, weights 400/500/600/700 bundled; registered in `LicenseRegistry`).
- **Textbook Reading**: `TiroBangla` (SIL OFL 1.1) with `['Inter', 'HindSiliguri', 'NotoSansBengali']` fallback at 19px / 1.75 line-height.
- **Numerals**: Tabular figures for Latin metrics; unified `HindSiliguri` rendering when Bengali numerals (`[\u0980-\u09FF]`) appear inside compact gauges.

### Spacing, Radius, Elevation, Iconography & Responsive Scale
- **Spacing (`AuroraSpace`)**: 4px grid (`4, 8, 12, 16, 20, 24, 32, 40`), `section = 28`, `gutter = 20`, `maxContentWidth = 720`, `wideContentWidth = 1080`.
- **Radius (`AuroraRadius`)**: `xs=8, sm=12, md=16, lg=20, xl=24, xxl=28, pill=999`.
- **Elevation (`AuroraElevation`)**: `subtle`, `raised`, `floating` (all collapse to `AuroraElevation.none` in lightweight mode).
- **Iconography (`AuroraIconSize`)**: `xs=16, sm=18, md=22, lg=26, xl=32`.
- **Responsive (`AuroraLayout`)**: `compactPhone (<=379)`, `phone (380-599)`, `tablet (600-959)`, `expanded (>=960)`.

---

## 4. Reusable Component Inventory (`lib/design/aurora/aurora_v3_components.dart`)

1. `AuroraLearningCard` (`hero`, `elevated`, `outlined`, `subtle`, `tinted`) + `AuroraBadge`
2. `AuroraV3ProgressRing`
3. `AuroraMasteryIndicator` (`secure`, `developing`, `needsPractice`, `insufficient`)
4. `AuroraV3SubjectCard`
5. `AuroraChapterCard`
6. `AuroraAiResponseCard`
7. `AuroraSourceCitationCard`
8. `AuroraQuickActionButton`
9. `AuroraAnimatedButton` (`primary`, `secondary`, `tonal`, `heroLime`, `quiet`)
10. `AuroraSegmentedControl<T>`
11. `AuroraV3NavigationBar` & `AuroraV3NavigationRail` (supports 4 or 5 tabs + featured AI Teacher treatment)
12. `showAuroraV3BottomSheet` & `AuroraV3BottomSheet`
13. `showAuroraV3Dialog` & `AuroraV3Dialog`
14. `AuroraV3EmptyState`
15. `AuroraV3ErrorState`
16. `AuroraCardSkeleton` (+ `AuroraShimmerSkeleton`)
17. `AuroraAchievementCard`
18. `AuroraChartContainer`
19. `AuroraLabPatternCard` (reusable pattern for future Science Labs, Mathematical Playgrounds, and Knowledge Graphs) + `AuroraV3SectionHeader`

---

## 5. Motion System (`lib/design/aurora/aurora_v3_motion.dart`)

Built strictly with native Flutter animation primitives (no heavy third-party runtime dependencies; Rive/Lottie evaluated and deferred until bespoke animated science/math illustrations are needed in later phases):
- `AuroraStaggeredEntrance` — staggered fade + settle, zero tap delay.
- `AuroraSpringTransition` — `SpringSimulation` physics (`springSnappy`, `springGentle`, `springCelebration`).
- `AuroraHeroTransition` — rounded-rect shared-element transition.
- `AuroraAnimatedProgress` — smooth scalar arc/bar interpolator.
- `AuroraInteractiveCard` — press-scale, hover hairline, keyboard focus ring, haptics.
- `AuroraHapticButton` — tactile button physics + `AuroraHaptics`.
- `auroraPageRoute` — shared-axis vertical fade transition.
- `AuroraShimmerSkeleton` — calm pulse (zero tickers under reduced motion).
- `AuroraExpandable` — animated educational hint/derivation disclosure (skips `AnimatedSize` when `Duration.zero`).
- `AuroraSuccessPulse` — restrained mastery/quiz milestone pulse.

Every motion primitive checks `auroraMotionActive(context)` (`!disableAnimations && !lightweight && TickerMode.enabled`).

---

## 6. Navigation Evaluation (Section 8)

- **Current Shell (Kept in U-01)**: 4-tab `StatefulShellRoute.indexedStack` (`Home | Learn | AI Teacher | Practice`) with top-right `ProfileButton` (`Routes.profile`) and responsive `NavigationRail` at `>= 600dp`. Home renders with Aurora 3.0 navigation chrome while non-Home tabs stay regression-free.
- **Evaluation of Proposed 5-Tab Navigation (`Home | Learn | AI Teacher | Practice | Profile`)**:
  - **Pros**: Makes `Profile` (language, theme, reduced motion, account) first-class on phones; places `AI Teacher` directly in the visual center slot (index 2 of 5) where `AuroraV3NavigationBar` gives it featured Violet prominence.
  - **Risks / Migration Notes for U-02**: `test/app/shell_test.dart` asserts 4 `NavigationDestination`s and full-screen pushed `ProfileScreen` with a `BackButton`; 5 Bangla labels on 320–360dp phones at 200% text scaling require careful multi-line height calculation (`AppShell.barHeight`). Moving `Profile` into a 5th `StatefulShellBranch` should therefore be executed cleanly during U-02 alongside `ProfileScreen` redesign.

---

## 7. Proposed U-02 Screen Migration Sequence

1. **U-02A — Shell & Navigation Migration**: Promote `AuroraV3NavigationBar` / `AuroraV3NavigationRail` app-wide and evaluate/land the 5-tab (`Home | Learn | AI Teacher | Practice | Profile`) branch migration with updated shell tests.
2. **U-02B — AI Teacher & Source Evidence**: Migrate `TeacherScreen`, `PhotoQuestionScreen`, `MathSolverScreen`, and `SourcePageScreen` to `AuroraAiResponseCard`, `AuroraSourceCitationCard`, and `AuroraExpandable`.
3. **U-02C — Textbook Library & Reader**: Migrate `LearnScreen`, `ChooseBookScreen`, `OfficialBooksScreen`, and `ReaderScreen` chrome using `AuroraV3SubjectCard` and `AuroraChapterCard` while preserving `TiroBangla` reading typography.
4. **U-02D — Practice, Exams, Insights, Study Plan & Flashcards**: Migrate `PracticeScreen`, `AttemptScreen`, `ResultScreen`, `ProgressScreen`, `InsightsScreen`, `PlanScreen`, `CardsScreen`, and `NotesScreen` using `AuroraMasteryIndicator`, `AuroraChartContainer`, `AuroraAchievementCard`, and `AuroraSegmentedControl`.
5. **U-02E — Authentication, Onboarding & Profile**: Migrate `SignInScreen` and `ProfileScreen` and retire legacy `AdhyayPalette` / `AuroraGlassPanel` wrappers once all screens share `AuroraV3Theme`.
