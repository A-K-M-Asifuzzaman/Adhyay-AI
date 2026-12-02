# Practice root cause analysis

## Where the time goes

The initial R1 diagnostic sampled five warm repetitions with the default shuffled order on the 60 Hz iPhone 17 debug simulator. The navigation window contained 307 frames. Six exceeded 16.67 ms, all during assessment entry. The slowest instrumented frame in the fifth entry took 20.924 ms. It contained 16.827 ms of layout, a 9.503 ms build span, 8.255 ms in Scaffold, and 5.492 ms in StatefulNavigationShell. The IndexedStack span was 5.402 ms. These spans nest and cannot be added. The result is local to this capture and consistent with the hot entry frames seen in R1.

In the fifth round, entering review took 14.244 ms in its hottest frame, with 9.229 ms in the render LayoutBuilder and 6.494 ms in the review widget build. Returning to question one took 11.682 ms, with 8.561 ms in the LayoutBuilder and 7.139 ms in the question widget build. Selecting the second answer took 10.349 ms, including 7.475 ms in the LayoutBuilder and 6.858 ms in the question build. The answer selection left the question index and width unchanged.

R1's attempt content watches its entire attempt state ahead of the responsive LayoutBuilder. Changing an answer reconstructs the builder and its question chrome. The question and review branch switch also rebuilds this layout even when the viewport width and text scale are stable. This work occurs inside R1's already stable Practice page. Separate subscriptions to the fresh assessment and attempt are important authorization boundaries. Those subscriptions must still remove questions on refresh or withdrawal.

Assessment entry still needs to mount the newly authorized question, clear the loading state and update the indexed route and its render layout. The traces locate the work in that path. They cannot assign an exclusive cost to Riverpod, to the indexed stack, or to a particular layout span. The older 71% signal compared a few first-attempt debug observations in a broader journey that had already visited the Practice tab. The warm repeated benchmark serves a different purpose and cannot measure an improvement against that headline number.

[Attempt view](../../apps/mobile/lib/features/practice/presentation/attempt_screen.dart) · [R1 diagnostic timeline](evidence/r1-widget-trace-timeline.json.gz) · [R1 diagnostic frames](evidence/r1-widget-trace.json.gz) · [Earlier stage timings](../ui-06-r1/PRACTICE-PERFORMANCE-RECOVERY.md)

The fixed-order R2 trace reproduced the same path. The slowest fifth-round entry frame took 22.785 ms. Root layout took 17.901 ms, with Scaffold and the indexed navigator visible inside the rebuild. The IndexedStack span was 6.003 ms. In a later 12.843 ms entry frame, the attempt LayoutBuilder and newly authorized question appeared at 9.047 and 7.703 ms, respectively. Review and edit also rebuilt that layout, with 11.133 ms in review's render LayoutBuilder and 8.148 ms in the question build after edit. This places the recurring entry cost in both router-shell work and incoming question layout.

[Fixed-order navigation timeline](evidence/matched-r2-widget-trace-timeline.json.gz) · [Fixed-order navigation timings](evidence/matched-r2-widget-trace.json.gz)

## Submission and result mount

An exploratory submission diagnostic enabled widget and layout tracing during the fifth submission. The 24.479 ms frame still built the review and its pending button. It contained 13.864 ms of build and a nested 9.430 ms old-generation collection. The 20.346 ms frame included both the confirmation dialog and the newly mounted ResultScreen. In the 28.601 ms frame the ResultScreen, its score summary and a deeper responsive wrap were present. It spent 21.696 ms in root layout, with an 11.378 ms Wrap build inside it. The known overlap between build and layout prevents adding these spans.

Those frames locate work in the review-to-result handoff, with garbage collection visible in one debug frame. They do not measure server round-trip latency or establish which span dominates hardware profile builds. The test stops the submission window when the result route first becomes observable. A result layout can begin inside that window. The separate settle window starts after that observation, which explains why its timing sometimes changes between repetitions.

The iOS recording shows the confirmation briefly fading over an already graded result. During the overlap the retreating dialog says that assessment details are unavailable, even though the submit succeeded. The clip is a visual observation, and the trace independently saw an AlertDialog and ResultScreen present in the same frame. The wording and transition are useful follow-up checks when profiling the handoff. Any adjustment must preserve disabled confirmation after a real withdrawal.

The fixed-order submission trace confirmed the overlap. Its 19.954 ms frame contained both AlertDialog and ResultScreen builds at 1.773 and 3.699 ms, and 13.240 ms of root layout. The preceding 14.757 ms frame recorded 5.587 ms building the pending review. The trace confirms work on both sides of the route change. It does not give the dialog's exclusive cost.

[Fixed-order submission timeline](evidence/matched-r2-submit-trace-timeline.json.gz) · [Fixed-order submission timings](evidence/matched-r2-submit-trace.json.gz) · [Exploratory submission timeline](evidence/r2-submit-trace-timeline.json.gz) · [iOS recording](evidence/emulators/practice-ios.mp4) · [Result view](../../apps/mobile/lib/features/practice/presentation/result_screen.dart)

## Other investigated paths

| Path | Finding |
| --- | --- |
| Shared motion and navigation | Theme and TickerMode influence UI-06's motion policy. The trace contains no appearance or motion preference change during the warm rounds. The R1 Practice intro reveal occurs at first mount. The matched motion and lightweight ablations measure its possible contribution. |
| Question transition and off-screen content | A direct question/review branch switch renders a single question on the phone path. There is no AnimatedSwitcher or retained previous question. Wide layouts intentionally show a parallel review. Review eagerly builds the small fixture's rows in a Column. Scaling to much longer review lists would require separate evidence. |
| Layout and text | State-driven attempt layout and shell layout appear in the traces. The shell's navigation label sizing uses TextPainter, but its separate cost was not measured. The slow trace frames do not establish an intrinsic layout or text shaping defect. |
| Paint and layers | The backdrop is static and behind a RepaintBoundary. The traced mount cost clusters in build and layout. There is no evidence singling out a BackdropFilter or GPU work as the navigation regression. |
| Semantics | Selection and branch changes legitimately update accessibility semantics. Layout spans do not measure the independent cost of spoken screen reader output. The current report leaves physical TalkBack and VoiceOver pending. |
| Authorization | Fresh attempt and assessment reads precede content display. R1's shell-mount regression passed unchanged. Security controls were active in every ablation. |
| Instrumentation | Phase markers are matched. The diagnostic adds user-widget and layout tracing inside the final navigation window. That run is evidence of work performed and is excluded from the untraced timing comparison. |

[Shell and indexed navigator](../../apps/mobile/lib/app/shell.dart) · [Motion policy](../../apps/mobile/lib/design/aurora/aurora_motion.dart) · [Measured experiments](CONTROLLED-BENCHMARK-RESULTS.md)

## Production decision

In the fixed-order benchmark, the two corrected Riverpod lock entries removed the reproduced catalogue error in UI-05 while its warm UI p95 median varied from 12.839 to 13.467 ms. The lock correction is needed for correctness. It did not demonstrate a speedup.

Removing the two intro reveals varied from 14.23 to 21.63 ms on the exploratory cold window. The controlled run measured 21.755 ms versus 21.554 ms on normal R1 and had a higher warm median. A production motion change needs a repeatable end-to-end gain.

In the matched lightweight run, median warm raster p95 fell from 3.991 to 1.635 ms. UI p95 increased to 13.123 ms, and six of nine over-budget frames still landed in assessment entry. The appearance choice remains useful for reducing raster work. It does not resolve the CPU-side mount work in the sampled path.

The narrower state subscriptions lowered first-answer UI p95 from 9.31 to 6.85 ms in the matched run. The full navigation median rose from 9.740 to 13.212 ms. Entry still crossed budget at 22.05 ms. A local selection gain is insufficient to justify the larger change to the attempt's state subscriptions.

Keeping the responsive LayoutBuilder outside the attempt watch raised the warm navigation median to 14.126 ms and still produced eight over-budget frames. That variant preserved the direct question switch and responsive geometry. The measured performance does not justify applying it.

The production path still contains an avoidable breadth of question widget rebuilds. The tested reductions provide no basis for changing it in this gate. The next diagnostic should concentrate on freshly mounted attempts and the result route under profile-mode timing. Both need the existing fresh-permission gate and immediate content removal on withdrawal.

[Disposable patch set](evidence/ablation-patches)
