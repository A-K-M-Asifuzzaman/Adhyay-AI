# Matched performance baseline

The comparison uses exact UI-05 commit `0cb0cad0cd23d1e01ec0d06446fcf48da0d76bc6` exported to a temporary directory. Only the [runtime measurement harness](../../apps/mobile/integration_test/aurora_motion_journey_test.dart) is copied into the baseline. Both iOS builds use the same disposable iPhone 17 simulator, iOS 26.5, English, Forest dark appearance initially, native screen capture, Flutter's debug runtime and the same demo-edition fixture. The app reports 60 Hz, giving 16.67 ms per UI phase or raster phase. Toolchain builds, host load, keyboard input and VM collection can perturb timings. One matched run per revision provides diagnostics and cannot establish production latency.

The journeys use a new synthetic learner per run, local Firebase Auth, loopback FastAPI, socket-only PostgreSQL and self-authored English Class 6 material. The base and subject reset the audit simulator's own keychain between builds. Tutor responses and practice grading use the in-repo demo fixtures. No paid provider or production service participates.

The harness emits per-stage frame count, nearest-rank p50/p95/p99, any frame whose UI or raster phase exceeds the refresh budget, and process RSS after the stage. A frame can exceed the total presentation budget without either individually measured stage exceeding it. A small frame sample can turn p95 or p99 into a single slow frame. RSS includes engine, allocations, cache and native code, and a stage sample cannot establish leak behavior. Settled idle is a two-second sample at the end of the journey.

The VM timeline reports engine and framework events separate from `FrameTiming`. Clipped VM-buffer history and overlapping trace spans make the two sources unsuitable for combining into a single frame total. The retained evidence omits toolchain paths, environment, user fields and process arguments.

Earlier UI-02 to UI-05 debug reports published unrelated p95 values of 4.73 ms (dashboard), 34.94 ms (reader), 37.67 ms (AI Teacher) and 35.33 ms (practice). They are historical context. The same stage and method must be used for each difference in the UI-06 table.

The matched base reached every functional checkpoint, including observed partial answer emission, exact excerpt rendering, server-graded results and native PDF zoom. It emitted all frame samples, then exited 1 because the harness retained a Riverpod overlay-build assertion. Earlier baseline and subject attempts also exposed this assertion near route or appearance changes. The frame data is preserved with the audit status beside it.

The paired subject capture includes the offline race fix, centralized motion policy and PDF zoom optimization. It was recorded before the final initially-static reveal adjustment that preserved the existing golden pixels and before the account-route snapshot hardening. It also exited 1 with the overlay-build assertion. Keep these paired results separate from later exact-tree runtime verification.
