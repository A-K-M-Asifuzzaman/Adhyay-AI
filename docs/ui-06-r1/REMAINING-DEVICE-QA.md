# Remaining device QA

## Physical hardware

The host device inventory showed the Mac and iOS simulators, with no connected Android device or authorized physical iPhone. The controlled iPhone 17 data is Flutter debug simulator evidence. No physical profile-mode results were recorded.

Next physical run should use the same signed-in fixture and capture refresh rate, UI and raster distribution, outliers, over-budget counts and memory for Dashboard, Catalogue, Reader scroll, native PDF, Tutor, Practice and results. The 16.67 ms comparison budget applies to the 60 Hz simulator. Repeat on the available device at its reported refresh rate.

## Accessibility and device behavior

Widget suites cover Bangla and English, 200% text, labeled semantics, focus and target sizing, reduced motion, lightweight mode, and the app privacy cover. Existing keyboard tests exercise option selection with focus and Space. iOS VoiceOver requires a separate supported environment. Apple lists a physical device for the installed simulator generation. Spoken labels, gesture dismissal with assistive technologies, and external keyboard traversal on physical hardware remain pending. [Apple accessibility testing](https://developer.apple.com/documentation/accessibility/performing-accessibility-testing-for-your-app)

The native verification record distinguishes mobile OS lifecycle and keyboard evidence from widget semantics, and lists the explicitly tested simulator and emulator paths. A physical app-switcher snapshot check, low-memory restart and longer image/PDF memory soak remain pending.

The Android audit AVD had TalkBack installed. A bundled-demo smoke run enabled the native service and confirmed touch exploration. The captured focus highlight moved from the Home heading to the Library heading after navigation. The first attempt was blocked by the Accessibility Suite notification prompt. The audit-only retry suppressed the optional prompt, then restored the emulator settings. The emulator ran without audio, so spoken wording and order remain unverified. [Home focus](evidence/android/talkback-home.png) · [Library focus](evidence/android/talkback-library.png) · [Android service evidence](evidence/android-talkback-service.log)
