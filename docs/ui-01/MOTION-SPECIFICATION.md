# Aurora motion specification

Motion in Adhyay explains change: where something came from, what is happening and what finished. It never decorates reading. Every motion has a reduced-motion form, and nothing loops except the AI Teacher's orb, which stops under reduced motion.

## Tokens

| Concept | fast | base | slow | `ease` | `easeEmphasized` | Character |
|---|---|---|---|---|---|---|
| Aurora Forest | 160 ms | 320 ms | 560 ms | `Cubic(0.22, 1, 0.36, 1)` | `Cubic(0.2, 0, 0, 1)` | Calm, a long gentle settle |
| Obsidian Intelligence | 120 ms | 220 ms | 380 ms | `Cubic(0.3, 0, 0, 1)` | `Cubic(0.05, 0.7, 0.1, 1)` | Crisp, decisive, short |
| Celestial Scholar | 180 ms | 380 ms | 680 ms | `Cubic(0.16, 1, 0.3, 1)` | `Cubic(0.33, 0, 0, 1)` | Slow, floating |

The durations have three uses:

- **fast:** feedback on touch, such as press scale and opacity;
- **base:** a state change inside a component, such as navigation selection;
- **slow:** a surface entering, such as a sheet, ring sweep or reveal.

## Implemented motions

| Motion | Where | Specification | Reduced motion |
|---|---|---|---|
| Press | `AuroraPressable` | Scale 1 → 0.97, `motionFast`, `ease`; selection haptic | No scale (the haptic stays) |
| Disabled fade | `AuroraPressable` | Opacity → 0.45, `motionFast` | Instant |
| Navigation selection | Bar and rail items | Background pill (Forest) or position dot (Celestial) eases over `motionBase` | Instant; tested |
| Entrance reveal | `AuroraReveal(index)` | Fade 0 → 1 and rise 14 px → 0 over `motionBase`, starting `index × 45 ms` later (capped at 360 ms), so a screen assembles top to bottom; plays once | Content appears at once |
| Progress sweep | `AuroraProgressRing` | Arc grows 0 → value over `motionSlow`, `ease` | Drawn at its value |
| Sheet | `showAuroraModalSheet` | Slides up over `motionSlow`, `ease`; scrim fades | Appears at once |
| Theme change | `AuroraTokens.lerp` | Colours, type and shadows interpolate (Material's theme animation) | Unaffected; colour only, no movement |
| Orb, idle | `AuroraAssistantOrb` | 3.6 s loop: a soft "breathing" glow (sine), slow rotation of the inner light | Stopped at mid-phase |
| Orb, thinking | `AuroraAssistantOrb(state: thinking)` | An arc of light orbits twice per loop | Static ring; the state is still announced |
| Button loading | `AuroraGlassButton(loading: true)` | Indeterminate spinner | A still arc at 70 %; the label reads "…, in progress" |

**What counts as reduced motion:** `auroraReducedMotion(context)` is true when the platform asks (iOS Reduce Motion or Android "Remove animations", both surfaced as `MediaQuery.disableAnimations`) or when the lightweight appearance is on. The goldens and the 200 % text renders use it, so every screenshot shows the settled layout.

**How it is tested:**

- "reduced motion: nothing animates or loops" pumps the orb, a reveal and a ring and asserts there are no running animations.
- "reduced motion: navigation changes selection at once" covers the bar and rail in every concept. It fails if the fix is reverted.
- "full motion: the orb breathes and content reveals" asserts the opposite.
- The lightweight test asserts there is no `BackdropFilter` and no loop.

## Proposed for UI-02 (not implemented)

These follow the same tokens and must ship with their reduced-motion forms:

- **Book open:** a `Hero` from the book cover (`AuroraBookCard.heroTag` exists) into the reader over `motionSlow` with `easeEmphasized`. Under reduced motion, a 150 ms cross-fade.
- **Screen changes:** a shared-axis fade-through for tabs (`motionBase`) and a short slide for drill-in. Under reduced motion, cross-fade only.
- **Answer streaming:** text appears as it arrives with no typewriter effect. Citation markers fade in once their claim is verified.
- **Practice feedback:** correct means a single `success` pulse on the option (`motionFast`); incorrect means no shake, just colour and an explanation. A shake is never used because it reads as punishment and is a vestibular trigger.
- **Orb loop limit:** stop the idle loop after a few cycles, or when the orb is off screen or the app is in the background, to save battery and raster work (see the handoff's performance notes).

## Rules

1. One motion at a time per region; no parallax under text.
2. Never animate text size or letter-spacing while it is being read.
3. Under 100 ms there is no visible motion, only state change. Above `motionSlow` it is for ambient elements only (the orb).
4. Loops need a stop: off screen, in the background or under reduced motion.
5. Haptics accompany only deliberate actions (press, selection), never ambient motion.
