# UI-02 visual QA

The reference was the inspected UI-01 Forest phone and tablet renders. The Sorvo page was not accessible to the web rendering tool. No third-party source or assets were copied.

## Evidence

- [Original 390 × 844 dark dashboard](screenshots/baseline/home-d83ed8d-390-dark.png): checked-in production golden from `d83ed8d`, preserved before rebaselining. This is historical widget evidence, not a newly booted build of the base.
- [Widget matrix](screenshots/widget/): current `AdhyayApp` screens, bundled fonts and self-authored demo. Includes 390 × 844 dark/light/lightweight, 430 × 932 Bangla, 360 × 640 at 200%, 768 × 1024 portrait, 1366 × 1024 landscape, empty history, offline copy, denied permission and a selected Learn destination. Offline/denied use synthetic provider state; repository behavior is tested separately.
- Native simulator evidence: [iPhone dark](screenshots/simulator/iphone17-dark.png), [iPhone light](screenshots/simulator/iphone17-light.png), [iPad portrait](screenshots/simulator/ipad-pro11-dark.png), [Android dark](screenshots/simulator/android-dark-or-system.png) and [motion recording](motion/ios-navigation.mp4).

## Review observations

The first render put a long masthead and disclosure in front of the reading action. The revised version uses a shorter bilingual masthead and a brief provenance notice. The Teacher action moves directly below the reading card, before the map. Tablets use their spare width for the authorized map and overview. The alternate opaque surfaces preserve separation in light and lightweight appearances.

The 200% Bangla render wraps navigation labels without eliding them. The narrow viewport still needs scrolling to reach the entire reading action. The existing small-screen tests check full body scaling and reachability; no body-text cap was added. Display-heading scaling remains as in the baseline. The mixed-script reader and original PDF remain in their existing layouts and use opaque surfaces.

Goldens were compared before any existing reference was replaced. The original Home and representative before/after reader and Forest gallery PNGs were visually inspected. The reviewed changes are theme, navigation, layout or the inherited Forest accent/math work. This is not a device-level contrast certification. The WCAG-oriented suite composes token foregrounds over representative Forest glass fills and backdrop colours; rendered screens were also visually inspected. Device-specific VoiceOver, TalkBack and physical low-vision testing remain pending.
