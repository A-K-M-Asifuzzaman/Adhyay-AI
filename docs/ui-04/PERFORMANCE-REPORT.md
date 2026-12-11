# Reader investigation and Tutor performance

All numbers below are debug iPhone 17 / iOS 26.5 simulator measurements. The 16.67 ms reference is one frame at 60 Hz. Neither Xcode debug testing nor recording is a controlled physical-device benchmark.

| Journey | Frames | Flutter UI mean / p95, ms | Raster mean / p95, ms | Frames over 16.67 ms in either phase | Settled idle, 2 s |
| --- | ---: | ---: | ---: | ---: | ---: |
| UI-03 prior report | 176 | 5.64 / 34.94 | 1.45 / 3.73 | 16 | 0 |
| Existing UI-03 re-run before Teacher changes | 180 | 3.91 / 20.54 | 1.14 / 2.60 | 11 | 0 |
| UI-03 with labeled VM timeline | 178 | 5.05 / 28.23 | 1.44 / 3.64 | 13 | 0 |
| UI-04 with simulator capture | 87 | 10.51 / 48.01 | 3.89 / 8.00 | 15 | 0 |
| UI-04 final code, without recording | 87 | 10.09 / 37.67 | 4.82 / 8.83 | 11 | 0 |

The previously reported spike reproduced as a class of over-budget UI frames, with variable percentiles. The labeled run collected 23,565 timeline events. The slowest engine UI spans included these measured frames.

| Engine frame and action | UI span, ms | Longest build span, ms | Longest layout span, ms | Longest paint span, ms |
| --- | ---: | ---: | ---: | ---: |
| 467, open chapter | 59.62 | 40.49 | 46.39 | 3.03 |
| 399, Learn entry | 53.90 | 14.06 | 37.19 | 5.11 |
| 469, open chapter | 52.46 | 9.87 | 43.84 | 2.83 |
| 477, table of contents | 48.05 | 19.97 | 18.84 | 2.59 |
| 543, reading appearance | 47.41 | 33.56 | 5.63 | 4.84 |
| 1069, original page | 32.34 | 18.70 | 26.15 | 1.28 |
| 1105, PDF zoom | 31.74 | 16.67 | 8.66 | 2.22 |

Build can occur during layout, so the nested spans are not additive. The longest sampled rasterizer draw was 6.91 ms. The trace included image cache entries and texture uploads, but did not isolate PDFKit decode from platform channel processing. A generic platform submission interval alone does not identify a platform-view bottleneck. The immediate attribution is UI build and layout on several interactions. Exact expensive widgets, native PDF costs and release overhead remain unisolated. No reader production work was necessary for this phase. Carry separate physical profile-mode reader and PDF traces into UI-07.

In the Teacher, the outer screen selects the turn stage and attempt. Only the unchecked draft widget subscribes to text deltas; the composer observes draft readiness and the scroll position is not driven on each token. The app renders one turn, and evidence rendering begins with the complete answer. A very long claim still incurs text layout on the UI thread. The existing photo preview decodes at a bounded width, and saved photo thumbnails have their own smaller budget. There is no new live backdrop blur behind answers. The background is isolated and static, and the orb settles. The captured idle window produced no frames. The UI-04 run still exceeded the target during interactions. Streaming with a high event rate and physical-device memory have not been characterized.

The labeled reader run can be reproduced with `flutter test --no-pub -d <audit-simulator> --dart-define=ADHYAY_READER_TRACE=true integration_test/aurora_ui03_test.dart`. Save the emitted timeline from the disposable app sandbox before the runner exits if comparing individual frames.
