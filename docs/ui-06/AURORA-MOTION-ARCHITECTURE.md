# Aurora motion architecture

Phase UI-06 extends the existing Aurora theme and Flutter routing stack. The implementation lives in [aurora_motion.dart](../../apps/mobile/lib/design/aurora/aurora_motion.dart). It uses Flutter animation controllers, Material controls and existing render objects. There are no new packages, graphics runtimes or platform APIs.

| Role | Forest timing | Typical use |
| --- | ---: | --- |
| Feedback and short navigation | 160 ms | Press feedback, active destination and sheet exit |
| Spatial continuity | 220 ms, ease-out cubic | Button-driven PDF zoom anchored to the visible page |
| Standard sheet | 250 ms | Reading appearance |
| Content arrival and progress | 320 ms | Short reveals and confirmed assessment score |
| Extended | 560 ms | Design-system modal used by the preview gallery |
| Appearance change | 200 ms | Material app theme interpolation |
| Decorative reinforcement | 1.8 s or 3.6 s, one cycle on Home | Atlas waypoint or assistant presence |

Other theme variants use their own existing fast, base and slow tokens for the applicable roles. Reveals stagger by 45 ms up to 360 ms, and use the theme ease curve. The PDF uses a bounded matrix tween. Springs would overshoot reading position and are unnecessary here.

## Precedence

1. Account, edition or permission invalidation removes protected UI through the existing authorization listeners and state. Protected route entries and exits use immediate pages. The authorization checks have their original freshness and deadline.
2. Inactive and hidden lifecycle states cover the entire navigator. The opaque panel exposes only the app name. The navigator stays mounted offstage, with focus, pointer input and semantics excluded. The cover supplies a reduced-motion flag without muting provider subscriptions.
3. A system reduced-motion request, the in-app setting, or lightweight appearance supplies immediate durations for Aurora motion. iOS Reduce Transparency and high contrast also select the existing lightweight treatment where detected. Loading text remains visible with a static visual indicator and a single accessible status.
4. Existing route and indexed-branch ticker visibility stops optional work in obscured screens. A hidden or interrupted reveal settles immediately and keeps its child mounted. Resuming does not restart the reveal. The Home orb and waypoint settle after finite playback.

Keep new controllers owned by their nearest visual widget, with explicit disposal. The production assistant landing uses a short reveal around a static orb. Its sending UI describes the actual request and retains Stop. Use motion for position or confirmed state, and render equivalent labels and results without motion.

The standard Material rail currently retains its SDK indicator transition policy. Native hardware haptics, system gesture transitions, and platform accessibility services require device QA.
