# Controlled benchmark results

## Protocol

Use the same integration harness across archived source trees. The current production lock retains Riverpod 3.5.0. Only the explicitly described historical combinations use the historical lock. The iPhone 17 simulator and existing configuration are reused in sequence. The benchmark uses Flutter debug, fixed English Forest dark mode and the same self-authored Class 6 English edition, with loopback Firebase Auth and FastAPI and a disposable socket-only PostgreSQL database. Each configuration creates a fresh synthetic learner and explicitly selects the same catalogue. The measured lightweight ablation applies the saved appearance setting after catalogue selection and waits for it to settle before the first navigation window.

The benchmark enters Practice first from Home, records that first attempt as cold warm-up, then measures five rounds. Cold means the first tab and attempt visit after sign-in and catalogue selection. Each successive round starts from Home with the Practice route previously mounted and opens a fresh server-created attempt with the same questions and answers. A round includes Practice tab navigation, Start, first choice, Next, second choice, review, return to question one, and review again. Within that round the harness also measures each action separately. It keeps the confirmation dialog, submission until the result screen mounts, and the result panel in separate windows. It does not remove frames from the parent navigation window. Fresh attempts avoid reusing submission state. History can grow between rounds and grows in the same order for each configuration.

Sampling uses display-reported refresh and frame vsync timestamps. A frame is over budget when either UI build or raster duration exceeds the frame budget. Report p50, p95 and p99 with nearest-rank percentiles. Report both the median of individual run p95 values and pooled frame statistics. The settled idle sample lasts two seconds. Process RSS is sampled at stage end and covers the whole process. Warm RSS in a short run cannot demonstrate an absence of growth on long-lived sessions.

The optional diagnostic run enables Flutter's user-widget build and render-layout spans only for a named window. It uses the same interaction path, but instrumentation overhead means it can establish where time was spent and should be kept separate from the untraced performance comparison. Host workload and debug runtime overhead are additional sources of variability. The four live checks use a separate fixture database, and no app performance comparison uses data mutated by those checks.

[Benchmark source](../../apps/mobile/integration_test/aurora_motion_journey_test.dart) · [Flutter widget build tracing](https://api.flutter.dev/flutter/widgets/debugProfileBuildsEnabledUserWidgets.html) · [Flutter frame metrics](https://api.flutter.dev/flutter/dart-ui/FrameTiming-class.html)

## Comparison sources

| Configuration | Flutter source | Experiment |
| --- | --- | --- |
| UI-05 original | `0cb0cad0cd23d1e01ec0d06446fcf48da0d76bc6` | Historical Flutter and core Riverpod lock entries at 3.4.3. |
| UI-05 corrected lock | Same UI-05 source | Replace only the two resolved Riverpod 3.4.3 versions and checksums with 3.5.0 from R1. |
| UI-06 original | `c7b4caa9e3fd4557da1331ad84795a5c58304d54` | Original dependency lock and motion policy. |
| R1 normal | `4f5785e35640c45c8f7e9d022a0c26d819021851` | Original appearance and motion for the accepted R1 build. |
| R1 without Practice reveals | Same R1 source | Remove only the two Practice intro reveal wrappers in the disposable copy. |
| R1 lightweight | Same R1 source | Same source and lock. Set the previously supported lightweight preference before Practice navigation. |
| R1 narrower subscriptions | Same R1 source | Watch the question index, review and submission flags at the parent, then watch answer count and the current selection in their own subtrees. |
| R1 stable responsive layout | Same R1 source | Keep the responsive LayoutBuilder outside the attempt state consumer. The existing direct question/review switch and geometry are preserved. |
| R1 widget trace | Same R1 source | Profile user-widget builds and render layouts only in the fifth navigation window. |

All comparisons use the same R1 backend implementation for requests, permissions and grading. Question/review navigation already uses a direct branch switch in R1. The stable layout ablation tests one simplification around that composition while preserving the same content and route lifetimes.

The original harness from `59fce5b` and `2c9d392` matched the actions on the same question bank. Native captures revealed that the backend shuffled the prompts each time. The fixed-order series uses `6925331` and the local fixture below. Every configuration loads the same six ordered question IDs, and the harness verifies the first two exact prompts on each round before selecting answer positions one and two, respectively. The ordinary native journey still uses the unmodified application backend and random sampler.

For reproduction, migrate and seed the socket-only `adhyay_ui06r2_matched` database with `alembic upgrade head` and `python -m services.api.seed_demo`. Start the fixture with `PYTHONPATH=.` and the same `development`, Firebase emulator, `demo` tutor and retrieval, and `hash` embedding configuration. Run the integration test in debug with `ADHYAY_DATA_SOURCE=api`, `ADHYAY_API_BASE_URL=http://127.0.0.1:8019`, `ADHYAY_AUTH_EMULATOR=127.0.0.1:9099`, `ADHYAY_EDITION_ID=demo-original-2026` and `ADHYAY_UI06_PRACTICE_BENCH=true` as Dart defines on an isolated device. Set `ADHYAY_UI06_BENCH_LIGHTWEIGHT=true` for that comparison. To collect a diagnostic trace set `ADHYAY_UI06_TRACE=true`, `ADHYAY_UI06_PROFILE_WIDGETS=true` and `ADHYAY_UI06_TRACE_STAGE=round-5/practice` or `round-5/submit` for the intended window.

[Fixed-order loopback service](fixtures/fixed_practice_api.py) · [Canonical prompt assertions](../../apps/mobile/integration_test/aurora_motion_journey_test.dart) · [Disposable ablation patches](evidence/ablation-patches)

## Fixed-order measured runs

The warm p95 columns list the five measured repetitions in order, in milliseconds. The CSV also contains individual frame counts, budget overruns, p50, p99 and RSS. The historical runs collected five repetitions but kept their catalogue framework error and exited 1. Diagnostic rows ran the VM trace on the named fifth-round action and are excluded from the untraced comparison.

| Configuration | Warm UI p95 in order | Warm raster p95 in order | Median UI/raster | Cold UI/raster p95 (over/total) | Exit |
| --- | --- | --- | --- | --- | --- |
| [UI-05 original](evidence/matched-ui05-original.json.gz) | 14.18, 13.45, 12.84, 12.19, 11.93 | 3.97, 4.25, 4.26, 4.06, 4.38 | 12.84/4.25 | 18.53/4.04 (5/61) | 1 |
| [UI-05 corrected lock](evidence/matched-ui05-corrected.json.gz) | 15.72, 15.03, 13.47, 12.03, 11.31 | 3.79, 4.74, 4.52, 4.31, 3.88 | 13.47/4.31 | 27.80/4.73 (3/56) | 0 |
| [UI-06 original](evidence/matched-ui06-original.json.gz) | 16.89, 15.55, 13.94, 13.37, 12.96 | 4.22, 4.55, 4.50, 4.32, 3.97 | 13.94/4.32 | 18.53/4.34 (4/61) | 1 |
| [R1 normal](evidence/matched-r1-normal.json.gz) | 16.46, 10.61, 8.29, 9.74, 9.68 | 4.29, 4.36, 3.45, 3.87, 3.99 | 9.74/3.99 | 21.55/4.22 (4/61) | 0 |
| [R1 without Practice reveal](evidence/matched-r1-no-practice-reveal.json.gz) | 15.33, 14.19, 14.18, 11.10, 11.75 | 3.77, 4.33, 4.31, 4.62, 4.24 | 14.18/4.31 | 21.75/4.14 (4/60) | 0 |
| [R1 lightweight](evidence/matched-r1-lightweight.json.gz) | 17.53, 15.78, 13.12, 12.32, 11.18 | 1.65, 1.79, 1.42, 1.64, 1.47 | 13.12/1.64 | 31.34/1.86 (4/58) | 0 |
| [R1 narrower subscriptions](evidence/matched-r1-narrow-state.json.gz) | 14.83, 14.38, 13.21, 10.39, 12.44 | 3.87, 4.01, 4.40, 4.19, 4.24 | 13.21/4.19 | 15.84/4.24 (3/60) | 0 |
| [R1 stable responsive layout](evidence/matched-r1-layout-boundary.json.gz) | 14.75, 14.13, 14.23, 12.10, 12.32 | 4.19, 4.23, 4.25, 3.90, 3.87 | 14.13/4.19 | 27.53/4.62 (5/58) | 0 |
| [R2 final](evidence/matched-r2-final.json.gz) | 17.83, 12.11, 14.17, 11.78, 11.41 | 4.33, 4.00, 4.83, 5.12, 4.25 | 12.11/4.33 | 22.92/4.66 (5/56) | 0 |
| [R2 navigation trace](evidence/matched-r2-widget-trace.json.gz) | 15.93, 14.08, 11.81, 11.85, 12.36 | 3.84, 4.01, 4.46, 4.43, 4.77 | 12.36/4.43 | 20.92/4.31 (5/60) | 0 |
| [R2 submit trace](evidence/matched-r2-submit-trace.json.gz) | 14.65, 12.73, 12.82, 13.27, 13.37 | 3.57, 3.94, 4.06, 4.11, 4.20 | 13.27/4.06 | 13.47/4.45 (3/60) | 0 |

## Fixed-order pooled warm navigation

The UI and raster columns show pooled p50/p95/p99 in milliseconds. Each over-budget count marks a frame with either thread over 16.67 ms. Run-to-run UI spread is the maximum individual p95 minus its minimum. RSS reports the minimum and maximum observed at the end of a warm Practice round. It includes all process memory. Idle is the measured two-second settled sample after the journey.

| Configuration | UI p50/p95/p99 | Raster p50/p95/p99 | Over budget | UI p95 spread | RSS MiB | Idle |
| --- | --- | --- | --- | --- | --- | --- |
| UI-05 original | 1.31/13.90/19.34 | 2.96/4.31/6.01 | 8/307 (2.6%) | 2.25 | 597–648 | 0 |
| UI-05 corrected lock | 1.43/14.27/21.39 | 2.99/4.31/5.32 | 8/305 (2.6%) | 4.41 | 565–588 | 0 |
| UI-06 original | 1.38/14.55/19.34 | 2.92/4.42/5.57 | 9/304 (3.0%) | 3.93 | 610–663 | 0 |
| R1 normal | 1.00/12.66/20.82 | 2.69/4.23/5.28 | 8/308 (2.6%) | 8.18 | 587–641 | 0 |
| R1 without Practice reveal | 1.27/13.78/22.25 | 2.99/4.34/5.91 | 6/304 (2.0%) | 4.23 | 580–641 | 0 |
| R1 lightweight | 1.77/14.47/19.15 | 0.87/1.65/1.86 | 9/303 (3.0%) | 6.35 | 466–482 | 0 |
| R1 narrower subscriptions | 1.11/13.21/20.86 | 2.75/4.25/5.36 | 6/307 (2.0%) | 4.44 | 607–626 | 0 |
| R1 stable responsive layout | 1.26/14.13/20.99 | 3.01/4.20/5.93 | 8/309 (2.6%) | 2.66 | 625–638 | 0 |
| R2 final | 1.08/12.11/24.57 | 2.96/4.27/6.43 | 6/288 (2.1%) | 6.42 | 570–620 | 0 |
| R2 navigation trace | 1.13/13.57/20.70 | 2.91/4.39/6.01 | 8/308 (2.6%) | 4.12 | 502–534 | 0 |
| R2 submit trace | 1.24/13.37/20.89 | 2.93/4.06/6.37 | 6/305 (2.0%) | 1.92 | 572–591 | 0 |

## Fixed-order action windows

These cells contain the pooled warm UI/raster p95 in milliseconds followed by over-budget and total frames. Confirmation, submit and result each have their own window and are outside the Practice navigation window. The entered question, its controls and the review/edit steps are all included in the parent navigation window.

| Window | UI-05 original | UI-06 original | R1 normal | R2 final |
| --- | --- | --- | --- | --- |
| Open Practice tab | 10.44/3.91 (0/74) | 13.87/4.68 (1/72) | 7.84/4.40 (0/74) | 8.96/4.33 (0/72) |
| Start and load question one | 22.00/6.31 (7/31) | 22.24/6.23 (7/32) | 27.54/5.78 (6/34) | 28.13/6.48 (5/32) |
| Answer one | 9.09/3.88 (0/27) | 10.77/2.70 (0/25) | 9.31/3.42 (0/25) | 8.40/3.74 (0/25) |
| Next question | 8.53/4.26 (0/75) | 8.05/4.32 (0/75) | 7.73/3.97 (0/75) | 7.47/4.33 (0/73) |
| Answer two | 13.26/4.22 (0/25) | 13.31/4.29 (0/25) | 9.28/3.45 (1/25) | 13.98/3.73 (0/23) |
| Review | 12.32/4.38 (0/25) | 15.55/3.85 (0/25) | 10.14/3.24 (0/25) | 14.26/3.48 (0/22) |
| Return to question one | 15.13/4.31 (1/25) | 15.90/3.87 (1/25) | 13.95/3.34 (1/25) | 17.83/4.44 (1/19) |
| Review again | 10.58/3.69 (0/25) | 12.99/3.31 (0/25) | 11.71/3.37 (0/25) | 10.87/3.27 (0/22) |
| Open confirmation | 13.78/4.36 (0/75) | 11.76/4.47 (0/75) | 10.75/4.82 (0/75) | 10.03/4.44 (0/74) |
| Submit to result route mount | 31.32/4.33 (7/12) | 35.94/4.72 (7/14) | 30.04/4.41 (8/11) | 30.48/4.42 (7/14) |
| Result grade and settle | 42.57/6.01 (3/21) | 39.02/6.13 (2/21) | 31.63/5.43 (2/20) | 37.91/7.65 (3/18) |

The fixed-order API logged 66 successful assessment creations. That accounts for one cold and five warm attempts in each of eleven configurations, including both traced runs. The two historical catalogue assertions are preserved in the result metadata. The [per-run CSV](evidence/practice-runs.csv) and each compressed frame file above carry the complete per-configuration results, including cold action windows and the action windows for every ablation.

## Exploratory shuffled-question runs

These trials are retained to show how the investigation developed and what was rejected. The timing varied with question order as well as simulator noise. Use the fixed-order series for cross-configuration judgments.

The warm p95 columns list the five measured repetitions in order, in milliseconds. The CSV also contains individual frame counts, budget overruns, p50, p99 and RSS. The historical runs collected five repetitions but kept their catalogue framework error and exited 1. The original lightweight attempt is retained in the execution notes below.

| Configuration | Warm UI p95 in order | Warm raster p95 in order | Median UI/raster | Cold UI/raster p95 (over/total) | Exit |
| --- | --- | --- | --- | --- | --- |
| [UI-05 original](evidence/ui05-original-repeat.json.gz) | 16.99, 13.81, 12.89, 11.73, 12.18 | 3.77, 3.93, 4.06, 4.03, 4.73 | 12.89/4.03 | 20.94/4.08 (4/61) | 1 |
| [UI-05 corrected lock](evidence/ui05-corrected.json.gz) | 14.83, 14.16, 10.12, 11.20, 10.46 | 4.62, 4.32, 4.01, 4.81, 4.63 | 11.20/4.62 | 24.95/5.12 (6/57) | 0 |
| [UI-06 original](evidence/ui06-original-repeat.json.gz) | 14.84, 13.36, 13.93, 12.90, 11.40 | 3.91, 4.00, 3.73, 4.23, 3.85 | 13.36/3.91 | 18.23/4.28 (4/61) | 1 |
| [R1 normal](evidence/r1-normal-repeat.json.gz) | 14.58, 13.02, 11.79, 11.89, 9.89 | 4.40, 4.38, 3.92, 4.38, 4.36 | 11.89/4.38 | 17.97/4.87 (5/61) | 0 |
| [R1 normal confirmation](evidence/r1-normal-confirm.json.gz) | 15.37, 14.18, 11.06, 10.60, 12.39 | 4.37, 3.93, 4.49, 4.75, 4.78 | 12.39/4.49 | 18.29/4.21 (4/61) | 0 |
| [R1 no Practice reveal](evidence/r1-no-practice-reveal.json.gz) | 14.02, 11.50, 10.89, 10.36, 13.05 | 4.18, 4.30, 4.42, 3.17, 4.72 | 11.50/4.30 | 14.23/4.41 (3/61) | 0 |
| [R1 no Practice reveal confirmation](evidence/r1-no-practice-reveal-repeat.json.gz) | 17.25, 14.48, 12.64, 12.67, 10.33 | 4.36, 5.01, 4.05, 4.21, 4.03 | 12.67/4.21 | 21.63/4.61 (4/58) | 0 |
| [R1 lightweight](evidence/r1-lightweight-measured.json.gz) | 17.51, 14.95, 12.88, 13.56, 13.27 | 1.56, 1.76, 1.82, 1.77, 1.64 | 13.56/1.76 | 15.98/1.27 (3/61) | 0 |
| [R1 narrower subscriptions](evidence/r1-narrow-state.json.gz) | 14.84, 13.78, 14.51, 12.45, 11.99 | 3.75, 4.02, 4.54, 4.49, 4.69 | 13.78/4.49 | 16.40/4.03 (3/61) | 0 |
| [R1 stable responsive layout](evidence/r1-layout-boundary.json.gz) | 16.29, 14.16, 11.94, 11.41, 10.97 | 4.70, 4.51, 3.81, 4.43, 4.13 | 11.94/4.43 | 28.19/4.73 (4/58) | 0 |
| [R1 widget trace](evidence/r1-widget-trace.json.gz) | 14.53, 11.44, 13.27, 11.04, 10.32 | 4.05, 4.09, 4.44, 4.06, 4.03 | 11.44/4.06 | 22.72/4.17 (4/60) | 0 |
| [R2 final](evidence/r2-final.json.gz) | 16.41, 15.15, 13.82, 12.39, 10.77 | 4.11, 4.08, 4.14, 3.86, 4.08 | 13.82/4.08 | 13.47/3.89 (3/61) | 0 |
| [R2 submit trace](evidence/r2-submit-trace.json.gz) | 16.56, 12.48, 13.95, 11.64, 9.83 | 4.08, 4.11, 3.96, 3.97, 3.82 | 12.48/3.97 | 28.54/4.81 (4/56) | 0 |

## Exploratory pooled warm navigation

The UI and raster columns show pooled p50/p95/p99 in milliseconds. Each over-budget count marks a frame with either thread over 16.67 ms. Run-to-run UI spread is the maximum individual p95 minus its minimum. RSS reports the minimum and maximum observed at the end of a warm Practice round. It includes all process memory. Idle is the measured two-second settled sample after the journey.

| Configuration | UI p50/p95/p99 | Raster p50/p95/p99 | Over budget | UI p95 spread | RSS MiB | Idle |
| --- | --- | --- | --- | --- | --- | --- |
| UI-05 original | 1.35/14.54/21.45 | 2.83/4.09/5.53 | 10/309 (3.2%) | 5.26 | 619–630 | 0 |
| UI-05 corrected lock | 1.48/13.09/20.96 | 2.87/4.45/5.77 | 7/301 (2.3%) | 4.71 | 567–601 | 0 |
| UI-06 original | 1.00/13.71/21.72 | 2.92/4.00/5.42 | 9/308 (2.9%) | 3.44 | 633–648 | 0 |
| R1 normal | 1.19/12.48/20.06 | 2.97/4.38/5.70 | 5/308 (1.6%) | 4.69 | 633–637 | 0 |
| R1 normal confirmation | 1.25/13.30/21.33 | 2.94/4.54/5.50 | 7/307 (2.3%) | 4.77 | 600–620 | 0 |
| R1 no Practice reveal | 1.09/12.30/17.26 | 2.75/4.37/5.17 | 4/304 (1.3%) | 3.65 | 491–617 | 0 |
| R1 no Practice reveal confirmation | 1.20/13.13/20.25 | 3.01/4.32/6.09 | 7/286 (2.4%) | 6.92 | 560–620 | 0 |
| R1 lightweight | 2.07/14.49/26.29 | 0.83/1.76/1.96 | 11/302 (3.6%) | 4.64 | 653–671 | 0 |
| R1 narrower subscriptions | 1.20/13.78/18.56 | 2.74/4.49/5.16 | 8/307 (2.6%) | 2.85 | 632–635 | 0 |
| R1 stable responsive layout | 1.20/12.94/20.79 | 2.91/4.35/6.31 | 6/298 (2.0%) | 5.33 | 584–606 | 0 |
| R1 widget trace | 1.11/12.12/19.02 | 2.73/4.10/5.13 | 6/307 (2.0%) | 4.21 | 572–626 | 0 |
| R2 final | 1.20/13.89/20.70 | 3.01/4.11/6.16 | 7/308 (2.3%) | 5.65 | 605–614 | 0 |
| R2 submit trace | 1.28/13.34/20.41 | 3.00/3.97/6.42 | 6/300 (2.0%) | 6.73 | 610–636 | 0 |

## Exploratory action windows

These cells contain the pooled warm UI/raster p95 in milliseconds followed by over-budget and total frames. Confirmation, submit and result each have their own window and are outside the Practice navigation window. The entered question, its controls and the review/edit steps are all included in the parent navigation window.

| Window | UI-05 original | UI-06 original | R1 normal | R2 final |
| --- | --- | --- | --- | --- |
| Open Practice tab | 10.57/4.43 (1/74) | 12.10/4.23 (0/74) | 11.01/4.36 (0/74) | 11.85/4.08 (1/73) |
| Start and load question one | 22.88/5.95 (7/35) | 23.58/5.77 (8/32) | 22.44/6.00 (5/34) | 26.96/6.48 (6/35) |
| Answer one | 8.37/3.11 (0/25) | 9.19/3.54 (0/27) | 10.28/2.94 (0/25) | 9.69/3.17 (0/25) |
| Next question | 8.30/4.09 (0/75) | 8.69/3.93 (0/75) | 9.12/4.35 (0/75) | 9.13/4.14 (0/75) |
| Answer two | 12.07/3.35 (0/25) | 13.37/3.79 (0/25) | 11.89/3.80 (0/25) | 13.89/3.57 (0/25) |
| Review | 15.43/3.62 (0/25) | 14.25/3.83 (0/25) | 13.02/4.49 (0/25) | 13.82/3.84 (0/25) |
| Return to question one | 18.56/3.33 (2/25) | 16.28/3.36 (1/25) | 13.92/3.39 (0/25) | 15.15/3.41 (0/25) |
| Review again | 11.00/3.20 (0/25) | 11.21/3.28 (0/25) | 11.58/3.74 (0/25) | 13.20/4.08 (0/25) |
| Open confirmation | 11.34/4.83 (0/75) | 11.79/4.48 (0/75) | 10.36/4.55 (0/75) | 10.50/4.46 (0/75) |
| Submit to result route mount | 44.07/5.29 (9/14) | 30.41/4.61 (8/14) | 37.45/4.41 (9/15) | 45.85/5.90 (10/13) |
| Result grade and settle | 36.13/7.67 (1/19) | 39.05/9.92 (2/16) | 41.04/6.44 (1/18) | 5.70/7.93 (0/16) |

The [per-run CSV](evidence/practice-runs.csv) and each compressed frame file above carry the complete per-configuration results, including cold action windows and the action windows for every ablation.

## Execution notes

- Early R1 and UI-05 runs reached all five rounds, but queued debug output ended before the measured frames were written. The corrected logger emits the captured frame rows synchronously after the timed journey. The first UI-06 archive build during that change omitted an import and recorded zero rounds. The repeat used the corrected harness.
- Both exact historical builds still recorded the catalogue framework assertion and exited 1. The five warm Practice rounds completed and their independent frame evidence is included with that caveat. UI-05 with the 3.5.0 lock completed without the assertion.
- Two lightweight launches stopped at the sign-up checkpoint before reaching Practice. They provided no Practice sample. The final lightweight ablation keeps sign-up and catalogue selection identical to the other runs, then sets the existing preference and settles the UI before timing starts. That run exited 0. The startup checkpoint failures remain open separately from the Practice measurement.
- The host fixture API was reconnected after the session resumed using the same disposable database, seed and Firebase emulator. All retained timed samples had live local fixture services throughout their journeys.
- The R2 submit diagnostic scoped widget tracing to `round-5/submit`. Its aggregate is shown for transparency and excluded from the untraced comparison.

[Original R1 output metadata](evidence/r1-normal.json.gz) · [Original UI-05 output metadata](evidence/ui05-original.json.gz) · [First UI-06 build metadata](evidence/ui06-original.json.gz) · [First lightweight attempt](evidence/r1-lightweight.json.gz) · [Second lightweight launch failure](evidence/early-lightweight-cold-auth.log)
