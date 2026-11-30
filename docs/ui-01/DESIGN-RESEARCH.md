# UI-01 design research

This document records what was studied before the three Aurora concepts were drawn, what could not be studied, and which principles carry into the design system.

## 1. The reference site (Sorvo demo)

**Source:** https://demo.codeandchill.store/sorvo/

**What was possible.** The page could not be rendered as a live site in this environment:

- the web-fetch tool returns no rendered page;
- the Playwright browser has no Chrome installed;
- headless Firefox was refused by the macOS sandbox (`sandbox_extension_issue_file_to_process … Operation not permitted`, then `RenderCompositorSWGL failed mapping default framebuffer`).

Instead, its public stylesheet was downloaded with curl and read as text, which reveals the design decisions without showing the composition.

**Limitation, stated plainly.** No screenshot of the reference was seen. Any judgement about its layout, imagery or motion as experienced is therefore out of scope here. The findings below come from its CSS only.

**What the stylesheet shows** (design decisions, not code to reuse):

| Area | Observation |
|---|---|
| Glass | 26 px backdrop blur with `saturate(170%)`; fill is white at 0.46–0.72 alpha, driven by a "frost" variable |
| Edges | Separate rim (bright, `#ffffffd9`) and low rim (dark hairline) tokens |
| Surface | A 140° sheen gradient fading to transparent by 42 % |
| Shadows | Two layers: a 1 px contact shadow and a very wide, low, negatively spread ambient shadow |
| Radii | 10 / 14 / 22 / 28 |
| Easing | `cubic-bezier(.22, 1, .36, 1)`, a fast-out, long-settle curve |
| Layout | 256 px sidebar collapsing to an 84 px rail; breakpoints at 760, 999, 1279 and 1440 px; 1480 px max width; 18 px gap |
| Type | One geometric sans (Urbanist) at small UI sizes (12–17 px), 34 px display |
| Colour | Warm neutral canvas with one orange accent, and separate text-safe accent shades (`--accent-text`) for contrast |
| Fallbacks | A solid-glass value for browsers without `backdrop-filter`, and a `prefers-reduced-motion` rule |
| Motion | A "breathe" keyframe (opacity 0.1–0.45 over 2.2 s) on a status ring |

**What Aurora takes as principle, not as code:**

1. Glass is a stack of layers: blur plus saturation, fill, rim and sheen. Each layer is a separate token, so a concept can tune them independently.
2. Every glass surface has a solid fallback with the same contrast (Aurora's *lightweight* appearance).
3. Accent colours need text-safe variants. Aurora checks every text colour over its real composited glass instead of trusting the base hue.
4. One easing family per concept, with a fast-out curve as the default. Forest uses the same curve family; the others differ deliberately.
5. Navigation adapts: a bottom bar on phones, a rail on tablets, an extended rail on wide landscape.

**Not copied:**

- No CSS, markup, assets, fonts (Urbanist is not used), colours (no orange accent) or layouts were reproduced.
- All Aurora values were chosen for Adhyay. Where a number coincides (the 0.22/1/0.36/1 curve is a widely used "easeOutQuint"-like curve), it is a common industry value, not a proprietary one.

## 2. Platform guidance

Apple's Human Interface Guidelines and Material 3 were **not fetched during this phase**. The points below come from prior knowledge of those guidelines and are labelled as such. They should be re-checked against the current published text before UI-02.

- **Hit targets:** at least 44 pt (Apple) or 48 dp (Material). Aurora uses 48 everywhere (`AuroraTokens.minTouch`).
- **Materials (translucency)** should keep text legible: use thicker materials behind reading text, and provide a solid alternative when *Reduce Transparency* is on. Aurora's `strong` glass and lightweight appearance cover this. Wiring lightweight to the platform's Reduce Transparency setting is a UI-02 task.
- **Reduce Motion:** replace movement with fades or with nothing, and stop looping animation. This is implemented via `MediaQuery.disableAnimations`.
- **Dynamic Type and large text** to about 200 %: layouts should reflow, not truncate. This is implemented with stacking under large text and non-linear heading scaling.
- **Status bar contrast** follows the content beneath it. A defect here was found and fixed during this phase.

## 3. Learners and content

- **Learners:** Bangladeshi school students (classes 6–10) reading in Bangla and English, mostly on mid-range Android phones. The 360×640 baseline and the lightweight appearance exist for them.
- **Bangla is first-class.** Every concept is checked for:
  - conjuncts (ক্ষ ঙ্গ ন্ত্র স্ত্র জ্ঞ হ্ম ক্ত্র ষ্ণ);
  - Bengali numerals (০–৯);
  - mixed Bangla/Latin lines;
  - mathematics with Bengali digits.

  Latin kickers may be letter-spaced; Bangla text never is, because tracking breaks conjunct shaping.
- **Fonts** (all bundled, all SIL Open Font License 1.1, licences shipped in `apps/mobile/assets/fonts/`):

  | Font | Role |
  |---|---|
  | Inter | Latin UI |
  | Noto Sans Bengali | Bangla UI, and the fallback for every style |
  | Anek Bangla | Forest display |
  | Tiro Bangla | Celestial serif display |

  A test asserts the licence files exist and name the OFL.
- **Content:** All showcase data is self-authored design fixture data, labelled "Design preview data — not learner data" on every screen. No textbook content was accessed, processed or reproduced.

## 4. Constraints that shaped the system

- Flutter's `BackdropFilter` is the most expensive thing on screen. Blur count per screen is measured (see the handoff), and a lightweight appearance removes it entirely.
- Production routes and security behaviour stay untouched. The design system lives in `lib/design/aurora/` and the showcase in `lib/showcase/`. A test asserts production code imports neither.
