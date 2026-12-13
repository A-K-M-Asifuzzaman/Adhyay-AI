# Android release rehearsal, 14 December 2026

The presentation candidate is the arm64 release-mode **TEST** APK built from `66adf53`. It uses the Android debug certificate. Size 25,456,797 bytes. SHA-256 below.

    bd70d528cba88a6efb0b9b3d3ff023f56b0ae67abd89bce0533824ccf685a901

The archived file and installed base APK matched. The local APK verification script checked the academic package, signature and network policy. No app changes since this build. The previous record in [D-03](../d03/D03-PERFORMANCE.md) describes a shorter run.

## What ran

The existing API 36 arm64 AVD ran as an isolated, read-only instance. The session used USB-style adb reverse for the local API (8303) and Auth Emulator (9099), the prepared demo database and the existing Qdrant corpus. All results are local. The presenter has the raw captures and recording privately. Keep learner logs and textbook imagery out of Git.

| Check | Observed result |
|---|---|
| Install, launch, sign-up and setup | Installed and launched, created an emulator learner and finished Class 7 English setup. Home still prompts book selection until a book is chosen. |
| Official catalogue | Science added in 46.9 s including automation polling. Library request returned 200. Select the NCTB edition and Science. |
| Reader | Opened Chapter Fourteen, printed page 167, and its original PDF. The first render outlasted a 28 s driver wait. Preload the PDF separately from adding the book. |
| AI Teacher | All eight mode controls visible after scrolling. Asked “What is global warming?” from the reader. The server accepted the turn in 9.20 s, replayed events and the app labelled the answer as textbook wording. |
| Citation | The first source opened printed page 171, displayed the exact-match banner, rendered its PDF and returned to the answer. The two printed pages mapped to PDF indices 171 and 175 respectively, counted from zero. The local comparison used the hash-checked original and visible image regions. Check the citation each time rather than assuming a page. |
| Guide me and History | “Why is the earth getting warmer?” gave a withheld answer and hint. Reveal made a further successful turn. Started a new conversation, found the previous question in History and reopened it. |
| Practice | The NCTB chapter showed the no-questions state. The database held six self-authored questions for the demonstration book only. Switched to Class 6 English, Water changes. Reviewed two answers and four blanks, confirmed submission and saw 1 correct, 1 incorrect and 4 unanswered. The explanation opened demonstration page D-7, PDF page 1, with a matching quote. |
| Progress and restart | Chapter Fourteen appeared under Continue reading. One submitted attempt showed 1 of 6 correct. Both were still visible after force-stop and relaunch without another sign-in. Bangla Home and the return to English were exercised. |
| Sign-out and isolation | Sign-out returned to authentication. A new learner saw first-run Home, no conversations, no progress and no NCTB edition in the Class 7 English chooser. |
| Offline recovery (extra check) | **Not confirmed.** With the API tunnel removed, the official catalogue still showed its loading indicator when the check looked for the retry prompt, so the check failed. The screen has an error state with Try again, and the debug journey covers that state. After reconnecting, the catalogue loaded. The stage journey does not disconnect. |

## Interpretation

This was a supervised run in stages with real UI actions, screenshots, server status checks and targeted retries. The inherited driver alone did not pass unattended. Its fixed scroll limits, exact English selectors, timeout and assumption about a single edition label needed adjustment. The device log contained UI Automator dump exceptions during competing inspections. All fatal stacks examined resolved to that tool. No application crash or RenderFlex overflow was observed. Release logs cannot prove layout correctness, so also inspect the screenshots.

A class chosen only in the chooser can still leave the official catalogue asking for a class. **Finish guided study setup first.** Returning to Learn can restore the reader. Go Back once and scroll to the top for Change class or subject. Allow time for the chapter list and use the warmed reader on stage.

## Boundaries

Use the [runbook](../d01/DEMO-RUNBOOK.md) and [Android instructions](../d02/ANDROID-SETUP.md). Physical phone testing and team signing are outstanding. This run exercised Explain and Guide me in depth. It does not certify every mode or every book. The 20-learner retrieval p95 of 8.85 s misses the 6 s goal. CI and canonical goldens remain pending. NCTB practice stays disabled pending documented permission. AppLink provider acceptance is still blocked.
