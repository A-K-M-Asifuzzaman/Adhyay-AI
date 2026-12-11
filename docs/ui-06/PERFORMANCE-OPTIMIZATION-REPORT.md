# Performance optimization report

## Confirmed costs and changes

- **PDF zoom repaint scope.** The old transform listener called the viewer's page-wide `setState` on every zoom tick. The transform now drives `InteractiveViewer` directly. Its control strip listens separately, the base PDF image stays mounted, and the tile path requests one settled detail tile. The controlled regression verifies base-image widget identity and tile request count over five ticks. PDF requests still use the production renderer and invalidation path.
- **Reveal and ambient work.** Home formerly repeated the Atlas waypoint three times. One pass now settles. The decorative masthead and Practice reveals use stable child subtrees. During development, switching from a wrapper to its bare child at completion remounted the Home orb and restarted its ticker. The deterministic Home settlement check caught that regression. The final implementation retains wrapper and child identity throughout.
- **Tutor partials.** Existing production code already selects the speaking stage separately from partial text state, and the partial renderer watches its own state. UI-06 leaves the event loop and fragment timing intact. The benchmark samples that path, but a prepared answer with a small number of updates cannot justify coalescing tokens or extrapolating to long answers.
- **Practice.** The chart remains static. The score transition begins only from a confirmed server answer, with an immediate count alongside it. Accumulated score data, route guards and authorization checks are unchanged. Assessment submission and analytics timings remain a product review item.

## Targets and interpretation

| Matched iOS stage | Frames before → after | UI p95 ms before → after | Raster p95 ms before → after | Over budget before → after |
| --- | ---: | ---: | ---: | ---: |
| Launch and auth | 2303 → 2303 | 3.18 → 3.32 | 5.48 → 5.50 | 9 → 10 |
| Dashboard to Learn | 13 → 12 | 30.21 → 35.00 | 4.16 → 4.03 | 1 → 1 |
| Catalogue | 41 → 41 | 22.92 → 20.82 | 6.09 → 5.25 | 5 → 5 |
| Primary navigation | 148 → 151 | 3.66 → 4.71 | 5.40 → 5.87 | 3 → 4 |
| Reader open and scroll | 63 → 63 | 5.63 → 4.11 | 1.71 → 1.65 | 2 → 2 |
| Chapter and paper | 62 → 62 | 27.52 → 23.34 | 1.71 → 1.58 | 6 → 5 |
| Teacher submit and stream | 25 → 21 | 37.09 → 29.60 | 16.96 → 5.67 | 9 → 7 |
| Teacher evidence | 34 → 32 | 17.68 → 17.01 | 6.56 → 6.94 | 2 → 2 |
| Practice navigation | 61 → 59 | 11.80 → 20.18 | 3.65 → 4.64 | 3 → 6 |
| Submit, result and analytics | 34 → 38 | 34.58 → 31.54 | 5.98 → 7.23 | 7 → 8 |
| Appearance | 74 → 72 | 54.50 → 61.61 | 4.59 → 7.18 | 8 → 7 |
| Original PDF and zoom | 24 → 24 | 18.41 → 16.30 | 1.18 → 1.05 | 2 → 1 |

The largest observed improvement relevant to a verified rewrite is PDF zoom. The same rebuild test fails on the exact UI-05 source because the base image widget is reconstructed during a tick. The matched native PDF stage retains 25 layout spans on each side, with layout p95 10.29 → 7.20 ms, build-span p95 5.36 → 3.68 ms and paint-span p95 0.97 → 0.90 ms. These are named trace spans with nested build spans present, so they must not be added together. The trace buffer retained the final two complete markers and cannot attribute all earlier costs. The recorded engine events include compositor and platform submission work. They do not isolate a native PDF renderer or image decode duration.

Practice navigation, dashboard-to-Learn and appearance were slower on UI p95. The dashboard sample has one frame over budget on each side and is too small to settle the no-regression target. Practice navigation more than doubles the over-budget count, and the measurement does not isolate the cause. Chapter/paper, tutor and submission still miss the UI p95 target. The learner fixture emitted a single nonempty partial update in each iPhone run. Tutor timing therefore does not establish production-stream improvement. Settled idle reported zero frames for two seconds on both builds. Post-stage RSS ranged from 419–614 MiB before and 452–562 MiB after. The highest reading is lower in this sample, but PDF-stage RSS is higher and there was no long-run soak.

Raw summaries include p50 and p99. The VM trace subset and all per-stage observations are in [before](performance/before-frame-timing.json), [after](performance/after-frame-timing.json), [before trace](performance/before-timeline.json.gz) and [after trace](performance/after-timeline.json.gz).

At 60 Hz, both UI and raster p95 should fit 16.67 ms where feasible. Higher-frequency physical devices have a smaller budget. Stage results and trace interpretation follow the [baseline method](PERFORMANCE-BASELINE.md). Native simulator timings are debug diagnostics. Repeated runs in profile mode, on-device traces, and long memory/scrolling runs are needed before evaluating production performance.

No independent profile isolates the cost of one blur from other layers. The lightweight implementation already favors opaque surfaces. Keep normal backdrop filters within their existing design boundaries until a scoped experiment justifies another change. Native PDFKit/Android PDF decode and memory also need separate profiling. The test establishes a smaller update scope; it does not measure native PDF decoding.
