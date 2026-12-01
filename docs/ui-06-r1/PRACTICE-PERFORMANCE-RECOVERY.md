# Practice timing and rebuild scope

## Protocol

The comparison uses exact UI-05 `0cb0cad0cd23d1e01ec0d06446fcf48da0d76bc6`, exact UI-06 `c7b4caa9e3fd4557da1331ad84795a5c58304d54` and the final R1 code. The two baseline app trees come from Git archives. They receive the same test harness as R1 for the measured part of the journey. The iPhone 17 simulator runs iOS 26.5, Flutter 3.44.6 and Dart 3.12.2 in debug. The Flutter display reports 60 Hz, or 16.67 ms per frame. Every comparison uses the same Class 6 English demo edition, Forest dark appearance, normal motion, fresh synthetic learner, fixture server, route order and cold app launch. Both baseline failures remain visible and are reported alongside the collected stage data.

The Practice window is branch selection, start, two choices, Next, review, edit and review again. The same VM streams are enabled only for that stage to retain the actual slow frames. Action markers name the preceding operation without asserting that it caused every subsequent frame. `FrameTiming` reports per-stage nearest-rank p50, p95 and p99, UI/raster budget overruns, frame count and subsequent process RSS. Trace spans are diagnostic and can overlap. In this ListView, for example, Flutter can build children within layout. Summing named build and layout spans would double-count that work. R1's extra OS lifecycle and isolation checks follow the timed PDF and Practice windows.

The earlier UI-06 single pair measured Practice UI p95 of 11.80 ms on UI-05 and 20.18 ms on an intermediate UI-06 tree. This reported signal motivated the new controlled series. The earlier pair used different capture instrumentation and is listed as historical evidence.

## What the trace and source show

Full attempt entry is the recurring expensive operation in the initial traces. The longest initial R1 trace frame after Start practice was 44.98 ms, containing a 33.27 ms build span and a 39.88 ms layout span, with a 1.69 ms paint span. The comparable longest initial UI-05 trace frame was 25.11 ms, with 17.31 ms build, 21.02 ms layout and 1.29 ms paint. Nesting accounts for the apparent overlap. Question navigation and review also require genuine layout, but the hottest frames were observed around opening the freshly fetched assessment. The available evidence does not isolate an animation, chart, native GPU cost or particular Flutter layout class as the cause of the historical 71% delta.

The Practice attempt route has two independent authority reads, for the open attempt and the assessment. Previously each result could rebuild the entire page shell. R1 keeps the app bar, backdrop and scroll controller on the stable route and moves those subscriptions into the content area's consumer. The authorized question still depends on the same matched fresh attempt and the fresh assessment, so a pending refresh immediately replaces content with its loading state. The regression holds the real GET through the normal API adapter, checks the same shell identity after it completes, then withdraws the assessment and checks that the question disappears while the shell remains. No attempt authorization, result navigation, answer state, motion policy or confirmation behavior is bypassed.

[Practice route](../../apps/mobile/lib/features/practice/presentation/attempt_screen.dart) · [Regression case](../../apps/mobile/test/features/aurora_arena_test.dart)

## Measured repetitions

Every cell with two timing values is UI p95 / raster p95 in milliseconds. The idle column is frames observed during a two-second settled sample. Raw evidence provides p50, p95, p99, RSS, frame counts, budget exceedances and Practice spans by marker.

| iPhone simulator run | Dashboard to Learn | Reader open and scroll | Tutor submit and stream | Practice | Original PDF and zoom | Idle |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| UI-05 #1 | 27.14 / 5.16 | 4.89 / 1.35 | 30.30 / 6.93 | 11.50 / 4.37 | 18.17 / 1.55 | 0 |
| UI-05 #2 | 17.71 / 4.32 | 4.44 / 1.67 | 37.29 / 8.34 | 11.12 / 4.14 | 18.26 / 1.19 | 0 |
| UI-06 #1 | 36.96 / 4.22 | 5.05 / 1.53 | 44.85 / 7.37 | 13.01 / 4.13 | 25.82 / 1.53 | 0 |
| UI-06 #2 | 40.41 / 3.56 | 3.46 / 1.15 | 37.86 / 10.07 | 25.31 / 4.62 | 21.19 / 1.24 | 0 |
| R1 lock change only | 26.39 / 3.58 | 6.32 / 1.97 | 30.31 / 7.26 | 13.04 / 5.08 | 24.31 / 1.59 | 0 |
| R1 final #1 | 27.70 / 3.35 | 3.92 / 2.00 | 50.69 / 7.39 | 21.28 / 4.59 | 26.69 / 1.64 | 0 |
| R1 final #2 | 22.36 / 4.49 | 7.20 / 1.96 | 31.26 / 6.03 | 17.83 / 4.63 | 20.57 / 1.29 | 0 |

Practice timing recovery remains open. The mean of the two stage p95s was 11.31 ms for UI-05, 19.16 ms for UI-06 and 19.56 ms for final R1. This is an average of run-level p95s, so it cannot be read as a pooled percentile. R1 recorded 5 of 57 and 4 of 62 frames with a UI or raster phase over budget. UI-05 recorded 2 of 61 and 2 of 63. Exact UI-06 varied from 2 of 62 to 6 of 60. The historical 71% signal is directionally consistent with the worse UI-06 repetition, but it is not a repeatable fixed effect.

UI-06 #2's largest trace frame followed the first choice marker and lasted 74.48 ms, with 47.60 ms in a build span and 49.35 ms in a layout span. The two final R1 runs' highest trace frames followed Start practice and lasted 30.65 and 52.09 ms. Edit and review each reached about 21 ms or more on at least one final run. The smaller route rebuild scope is verified, while the stage p95 and repeat data show that mount, edit and review still need frame-level profiling. The timeline does not support assigning the entire regression to one animation or one widget. Background host work, debug instrumentation and the small sample also limit attribution.

The PDF viewer's transform and tile code is the UI-06 implementation. The final runs passed native zoom, pan gesture dispatch and Reader return, plus deterministic translation, stable base-image and withdrawal tests. The PDF stage's mean run-level UI p95 was 23.51 ms on exact UI-06 and 23.63 ms on final R1, with 2 over-budget frames in each of those four runs. This preserves the current exact-UI-06 result within the observed spread. The older 16.30 ms measurement did not reproduce. The stage includes native document opening, so the table alone cannot estimate zoom-only cost. Sampled final iOS RSS ranges were 351–485 MiB and 539–667 MiB. No long-run leak conclusion follows.

The iPhone ran at 60 Hz in debug. Final Android runs used actual Android runtime, but their timing conditions differ and remain separate in the evidence. No authorized physical device was available for profile mode.

[UI-05 #1](evidence/ui05-1.json) · [UI-05 #2](evidence/ui05-2.json) · [UI-06 #1](evidence/ui06-1.json) · [UI-06 #2](evidence/ui06-2.json) · [R1 lock only](evidence/r1-1.json) · [R1 final #1](evidence/r1-2.json) · [R1 final #2](evidence/r1-3.json)
