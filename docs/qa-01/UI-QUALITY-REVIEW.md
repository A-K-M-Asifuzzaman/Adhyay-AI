# QA-01 UI quality review

**Scope.** Audit only, no redesign.

**Evidence inspected:**
- **Captures:** the 33 actual production-route captures in `docs/ui-07/evidence/screens/` (iPhone 17 simulator, iOS 26.5; Android 16 emulator), viewed directly as images.
- **The running instructor demo:** read-only screenshots, current state at audit time.
- **Audit widget harnesses** for the status bar and the keyboard (`adversarial/`).
- **Automated coverage claims,** checked against the test inventory.

**Not inspected:**
- the UI-02 to UI-06 motion recordings (not reviewed frame by frame);
- spoken TalkBack/VoiceOver (needs a device);
- an external keyboard on hardware.

## Route-by-route

| Route | Capture(s) | Observations | Status |
|---|---|---|---|
| Sign in | `ios-sign-in` | Clear hierarchy, Bangla wordmark, a prominent emulator-only warning ("throwaway test accounts"), visible password toggle, distinct primary and secondary actions | Good |
| Dashboard | `ios-dashboard`, `ios-lightweight-dashboard`, `android-lightweight-dashboard` | "Self-authored demonstration book, not an NCTB textbook" banner and a Demonstration pill on the continue card. Continue and Ask are distinct. Lightweight mode is legibly solid. The labelled bottom bar marks the selected route. | Good |
| Class and subject | `ios-class-selection`, the live demo | Selected chips show a check as well as colour. The empty result ("No subjects are available for this class and medium in this edition") is honest and specific. | Good |
| Library and book overview | `ios-library` | Demonstration pill, edition and class, provenance note, Open chapter, offline section | Good |
| Reader and contents | `ios-reader`, `ios-chapter-sheet`, `ios-offline-b2-12-offline-reader` | Serif reading text, "Original page D-7" link, Ask and Next actions, sepia appearance offline. **The toolbar title truncates to "DEMONSTR…"** at phone width (known; full title in the overview). | Acceptable (truncation is a minor clarity cost) |
| Native PDF | `ios-pdf-zoom`, `android-offline-b2-13-offline-pdf` | 150 % zoom with zoom controls, Fit page and the Demonstration pill; offline PDF opens | Good |
| AI Teacher | `ios-teacher`, `ios-teacher-answer`, `ios-teacher-evidence`, `android-teacher-keyboard` | "Prepared demonstration answer, not generated live" label; numbered claims [1] [2]; "Exact excerpts only; no generative reasoning". **Status-bar icons are dark on dark after text input** (QA01-L08). The Learning-context card repeats long demo titles in a third of the viewport (content verbosity, not layout). | **Defect: QA01-L08** |
| Evidence and source page | `ios-teacher-evidence`, `ios-source-page` | "Quote matches the page text" with the explicit caveat "This checks the wording, not whether the answer is right". Highlighted cited passage; evidence ID; rendered original page. | Good (honest framing) |
| Photo Question | `ios-photo` | States plainly: "Adhyay can't read photos yet… Nothing is uploaded or sent to the AI Teacher." This matches the code (local-only; no vision capability). | Good, and truthful |
| Practice | `ios-practice`, `ios-practice-choice`, `ios-practice-review` | Banner: "Questions written for this app's demonstration book, not NCTB questions. Your answers are checked on the server." Progress bar and question count; radio selection uses an indicator as well as colour. | Good |
| Results | `ios-practice-result`, `ios-result-footer`, `android-practice-result` | "1 of 6 correct — Checked on the server. This is practice, not an exam grade." Per-question correct and incorrect markers with icon and text, your answer versus the correct answer, and an explanation. The UI-07 overlay fix shows no confirmation dialog over the result. | Good |
| Academic Intelligence | `ios-progress` | "Based only on the reading and practice recorded in this app. It isn't a measure of mastery." Counts only, with "Evidence from a single submitted attempt". This matches the server's counts-only contract; nothing is inferred. | Good |
| Profile and settings | `ios-profile`, `ios-light`, `android-profile` | Appearance (System/Light/Dark), Lightweight, Reduce motion, Language (Device/English/বাংলা), service status, licences. The capture crops exclude the account header. | Good |

## Cross-cutting

| Concern | Finding |
|---|---|
| **Honesty of data** | No fabricated streaks, mastery or NCTB claims anywhere in the captures. Every demonstration surface is labelled. |
| **Contrast** | App content passes; the token tests verify every concept, appearance and lightweight combination, and the Forest palette contrast tests pass. **Exception: system status bar on the Teacher (QA01-L08).** |
| **Touch targets** | Controls in the captures look ≥ 48 dp; the automated `androidTapTargetGuideline`/`labeledTapTargetGuideline` checks pass. |
| **Bangla** | The wordmark, `বাংলা` segment and Bangla titles render with correct conjuncts. The 200 % text matrix (five sizes × English and Bangla) passes in widget tests. No Bangla-locale device capture was in the evidence set. |
| **Light, dark and lightweight** | All three are present and visually distinct. Lightweight replaces glass with solid surfaces. |
| **Reduced motion** | Covered by tests (`journey_accessibility_test`, `aurora_motion_policy_test`); not visually verifiable from stills |
| **Startup retry** | Widget-tested with a fake initializer; real-plugin retry is unverified (H1) |
| **Keyboard** | `android-teacher-keyboard` shows no question field above the keyboard. A corrected audit harness shows the field stays above a 300 dp keyboard, so this is probably capture timing (H4). |
| **Tablet and landscape** | Widget matrices at 768×1024 and 1366×1024 pass. No tablet native capture was in the UI-07 set; UI-01 to UI-06 provide golden renders. |

## Summary

The production UI is coherent, honest about what is demonstration content, and accessible at the widget-test level. One confirmed visual defect: **QA01-L08** (status bar). Three minor clarity items, which are preferences rather than findings:
- the reader toolbar title truncation;
- the verbose Learning-context card;
- "Topic evidence" reading as an empty heading above "Worth revising" on the progress screen.

The demo titles' "DEMONSTRATION CONTENT -" prefixes come from the seed data and are intentional labelling.
