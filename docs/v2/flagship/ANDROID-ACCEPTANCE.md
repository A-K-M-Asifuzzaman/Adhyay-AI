# Android acceptance, 15 December 2026

APK `adhyay-flagship-arm64-release-TESTSIGNED-d8aa410.apk`, SHA-256 `c49b7ce3a2463383e948e8db981cbce4dcc1ee198c0e7b96f9c3a7e0a518625b` (matches the installed `base.apk`). Android debug signature, test build. Source: app `d8aa410`, backend `f9ecc5e` and `762571b`. Emulator-5582, API port 8311, teacher `qwen3.5:2b-q8_0` on port 11435. No source changes were made during acceptance.

| Check | Result |
|---|---|
| Choose class, version and book (Class 7, Class 9 English version, Class 6 demo) | Pass. Adding an official book downloads it from nctb.gov.bd and can take minutes |
| Generated explanation, English, demonstration book | Pass, 17 s, labelled and cited |
| Generated explanation, English, official book | Not obtained on device: the answer was the labelled textbook extract (38 s) |
| Generated explanation, Bangla | Pass at API level only (not typed on device) |
| Citation opens the cited page | Pass (Class 9 Mathematics, page 2) |
| Contextual follow-up "Explain it more simply" | Pass, keeps context; fell back to the labelled textbook text |
| Extractive fallback labelled | Pass |
| Typed maths solve with interactive visualisation | Pass (2x+3=11, balance animation, step controls) |
| Page 19 Q1(a), Class 9 English Mathematics, chapter 1 | Page resolved; problem not read automatically; typed-and-confirmed input solved. The typed expression was a test value, not the book's |
| Demonstration practice, server grading, feedback | Pass (2 of 6) |
| My learning updated | Pass |
| Tutor history | Pass |
| Offline reading after "Download for offline reading" and app restart | Pass. A book that was not downloaded does not open offline |
| Reconnect | Pass |

## Latency

Server turns took 8 to 42 s through the API. The model used 5 to 11 s of that; retrieval (4 to 23 s) and verification (4 to 14 s) run on the CPU while the Mac is swapping heavily. Stopping idle build daemons brought Bangla turns from 20 to 42 s down to 9 to 12 s in one run. A restart before the showcase is advised. The server turn limit is 45 s (the maximum); a slower turn returns a timeout.

## Limitations

- Automatic reading of difficult scanned maths expressions is not reliable.
- "Give me an example of it" after a definition is declined; "Explain it more simply" works.
- The tutor mode stays on the last mode chosen.
- A page question needs the chapter (or the page) in scope; in "Front matter" it asks which page.
- The practice screen of the demonstration book also shows "Generate practice", which was not tested; use "Start practice".
