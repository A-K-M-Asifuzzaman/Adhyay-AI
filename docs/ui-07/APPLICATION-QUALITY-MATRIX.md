# Application quality matrix

## Responsive and accessibility coverage

The exact requested logical sizes of 360 × 640, 390 × 844, 430 × 932, 768 × 1024 and 1366 × 1024 each passed with English and Bangla at 200% text. These widget journeys visit Home, Library, structured and PDF-only Reader, a populated Teacher answer and its source. Existing 320 dp, landscape phone and wide-tablet tests also pass. Selected golden cases extend coverage to authentication, photo entry, class selection, practice questions and results, profile and progress. The native runs below cover phone-width interaction.

| Concern | Evidence |
| --- | --- |
| Typography and Bangla shaping | The production widgets, fonts and localized controls rendered in the bilingual matrix. Long Bangla titles reflow at 320 dp. Existing math fixtures check question and evidence layouts with equations. |
| Touch, keyboard and focus | Semantics actions drive the Reader-to-source journey. Target assertions cover labeled 48 dp controls. Practice keyboard focus and Space selection pass independently of mobile input. |
| Contrast and appearance | Aurora token contrast and design component checks passed. Light, dark and lightweight appearance remain distinct settings. The design tests verify reduced motion, settled motion and the correct loading affordance. |
| Error, empty and offline states | Startup pending, slow, recovery and retry cases pass. Native journeys and widget regressions cover access refusal, catalogue and citation failure, offline identity and inventory, and withdrawn pages. |
| Native accessibility limits | Prior TalkBack focus movement is retained. Physical spoken TalkBack, iOS VoiceOver and external keyboard traversal remain open checks. |

[Viewport matrix](../../apps/mobile/test/features/journey_accessibility_test.dart) · [Startup cases](../../apps/mobile/test/app/startup_test.dart) · [Aurora contrast and focus](../../apps/mobile/test/design/aurora_components_test.dart) · [Prior native focus proof](../ui-06-r1/REMAINING-DEVICE-QA.md)

## Production surfaces

| Surface | Observation and evidence |
| --- | --- |
| Authentication | Local-emulator notice, English form and the Bangla wordmark use the same Aurora hierarchy as other entry views. The startup screen now distinguishes pending initialization from a failure. [Sign-in](evidence/screens/ios-sign-in.png) |
| Home dashboard | Continue reading and AI Teacher are visually distinct actions. The bottom tabs identify the selected route. [Home](evidence/screens/ios-dashboard.png) · [Lightweight Home](evidence/screens/ios-lightweight-dashboard.png) |
| Library and book overview | Book, edition, class and reading actions are grouped in the overview. The demo badge and provenance note remain visible. [Library and book](evidence/screens/ios-library.png) |
| Class, medium and subject | Selected chips visibly differ from the remaining choices. The chosen scope refreshes the subject list. [Class selection](evidence/screens/ios-class-selection.png) · [Book selection](evidence/screens/ios-book-selection.png) |
| Reader, contents and original PDF | Editorial serif reading uses the same action hierarchy as the rest of the app. Contents and native PDF controls keep labels and close affordances. Very long book titles elide in the narrow Reader toolbar. Full book information remains in the overview and attribution. [Reader](evidence/screens/ios-reader.png) · [Contents](evidence/screens/ios-chapter-sheet.png) · [150% PDF](evidence/screens/ios-pdf-zoom.png) |
| AI Teacher and numbered evidence | The interface differentiates the question, answer and exact source evidence. Numbered cards and page anchors remain legible after opening an excerpt. [Teacher](evidence/screens/ios-teacher.png) · [Answer](evidence/screens/ios-teacher-answer.png) · [Numbered sources](evidence/screens/ios-teacher-evidence.png) · [Exact source](evidence/screens/ios-source-page.png) |
| Photo Question | The private-device explanation, camera action, gallery action and empty history stay distinct. Camera permissions have separate automated coverage. [Photo Question](evidence/screens/ios-photo.png) |
| Practice, assessment and results | Choices and result correctness have text as well as color. The successful result no longer blends with the outgoing confirmation. [Practice](evidence/screens/ios-practice.png) · [Assessment](evidence/screens/ios-practice-choice.png) · [Review](evidence/screens/ios-practice-review.png) · [Result](evidence/screens/ios-practice-result.png) |
| Academic Intelligence | Recorded progress and practice evidence are labeled without equating them with mastery. [Progress](evidence/screens/ios-progress.png) |
| Profile and Settings | Appearance, motion, language and service status remain independently discoverable. The captured settings crops exclude the synthetic account header. [Settings](evidence/screens/ios-profile.png) · [Light](evidence/screens/ios-light.png) |
| Offline | After stopping the separate QA API, the app reopened in a fresh process, read the downloaded text and rendered its original page. [Offline Reader](evidence/screens/ios-offline-b2-12-offline-reader.png) · [Android offline PDF](evidence/screens/android-offline-b2-13-offline-pdf.png) |

The system clock and status icons appear too dark in some iOS dark Teacher captures. This is a platform chrome follow-up, separate from Aurora token contrast. Check the active system-overlay behavior on a supported device during independent QA.
