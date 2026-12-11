# Physical benchmark results

## Device preflight

| Check | R3 observation |
| --- | --- |
| `adb devices -l` | No devices at preflight. After the demo launch, only `emulator-5580` appeared. |
| `flutter devices` | Mac at preflight. Follow-up added the Android emulator and iOS simulator. |
| Nothing Phone (3a) Pro | No USB entry, including no unauthorized entry. |
| Device authorization, Android version, available storage, active display rate, thermal state | Unavailable for the physical handset. |
| Profile build, sample count and artifacts | Zero physical runs. No frame, memory, latency, thermal or idle dataset. |

## Baselines for the device run

Compare the exact mobile sources at UI-05 `0cb0cad0cd23d1e01ec0d06446fcf48da0d76bc6` and UI-06-R2 `8e6586191f9b76d96caee0f2eee73bbfafc43c7d`. Keep each historical lock with its source. Use the existing six-question fixture, with profile mode and synthetic learners against isolated local services. Retain framework errors in the run results. [Fixed-order fixture and R2 comparison protocol](../ui-06-r2/CONTROLLED-BENCHMARK-RESULTS.md)

For each source, time at least five equivalent repetitions where practical. Record cold process launch separately from first Practice entry after authentication. Mark warm entry, opening the assessment, Next, answer taps, review, submission, result mount and result scrolling. Keep appearance, text and motion settings fixed and log active refresh at each run. Budget frames using the observed refresh rate and mark any mode switch. Retain UI/raster p50, p95 and p99, frame count, over-budget percentage and consecutive slow-frame runs, process memory and settled idle frames.

Record tap-to-visible response separately from HTTP request timing. Correlate request IDs with server durations for the network-dependent actions and use frame or presentation evidence for rendering. Avoid measuring with recording or verbose widget diagnostics enabled in the timed series. Capture diagnostics for the indexed shell, question mount and confirmation-to-result handoff in separate runs as warranted.

R2's 12.11 ms warm UI p95, 4.33 ms warm raster p95, 22.92 ms cold UI p95, 28.13 ms assessment entry and 30.48 ms submission-to-result UI p95 came from its iPhone debug simulator. Those results are references for where to look. Physical Android profile values remain unknown. [R2 trace analysis](../ui-06-r2/PRACTICE-ROOT-CAUSE-ANALYSIS.md)
