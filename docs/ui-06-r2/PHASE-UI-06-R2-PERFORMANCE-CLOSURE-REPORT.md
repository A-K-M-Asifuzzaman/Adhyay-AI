# Phase UI-06-R2 performance closure

**PHASE_UI_06_R2_CHANGES_REQUIRED**

Median warm Practice navigation met the 16.67 ms UI and raster targets on the iPhone 17 debug simulator. Cold navigation, assessment entry and submission still exceeded the UI budget. The app code is identical to R1, and the tested ablations did not demonstrate a repeatable recovery.

## Verified repository and scope

The private Adhyay AI repository was reviewed in the publish checkout on `feature/ui-06-r2-performance-closure`. Its clean parent was `feature/ui-06-r1-runtime-stability` at `4f5785e35640c45c8f7e9d022a0c26d819021851`. UI-05 `0cb0cad0cd23d1e01ec0d06446fcf48da0d76bc6`, UI-06 `c7b4caa9e3fd4557da1331ad84795a5c58304d54`, and security baseline `1f13365` are ancestors. Old versions ran in temporary Git archive copies. The repository's only registered worktree was the publish checkout. The production Flutter and core Riverpod packages remain locked to 3.5.0. The historical Riverpod failure still has a negative control.

The authenticated fixture used self-authored content, temporary Unix-socket PostgreSQL databases, local Firebase Auth and local FastAPI with demo tutor and retrieval providers. The accepted benchmark fixes the six-question order and verifies the first two prompts on every round. Earlier shuffled-question data remains exploratory evidence. Paid API spend was $0. No textbook sources, permissions, embeddings, production database or deployment were involved.

## Performance decision

| Target | Final evidence |
| --- | --- |
| Warm Practice within 16.67 ms | Median per-round UI p95 12.107 ms and raster p95 4.330 ms. One warm navigation round reached 17.830 ms UI p95. |
| Recovery toward UI-05 | R2's warm UI median was 5.7% faster than exact UI-05 (12.839 ms). Pooled UI p95 was 12.9% faster (12.107 versus 13.904 ms). R1's identical app code had a 9.740 ms warm median, so the R1 and R2 difference measures run variability. |
| Over-budget frames | Six of 288 warm navigation frames (2.1%), versus eight of 307 (2.6%) on exact UI-05. Five final overruns were during assessment entry and one during review-to-question edit. |
| Cold Practice and action windows | Cold navigation UI p95 was 22.918 ms. The final warm entry window was 28.129 ms UI p95 with five of 32 frames over budget. Submit to result mount measured 30.477 ms with seven of 14 over. Result grade and settling measured 37.908 ms with three of 18 over. |
| Immediate question navigation and idle | Warm Next was 7.47 ms UI p95 and had zero over-budget frames. The two-second settled sample drew zero frames. |
| Memory | Warm Practice RSS varied between 570 and 620 MiB and finished below its first sample. A longer profile-mode memory run remains open. |

The instrumentation shows assessment entry laying out a newly authorized question inside the indexed shell. Selection can rebuild unchanged question chrome and the attempt layout. None of the tested changes produced a repeatable overall improvement, so the production code keeps R1's presentation, motion and authorization. The final cold UI p95 was 23.7% higher than exact UI-05 at 18.534 ms and above matched R1 at 21.554 ms. The earlier 71% figure was not reproduced as a stable matched effect.

## Runtime and authorization

Both authenticated debug device journeys completed, including native PDF open, zoom, pan and return, OS background/resume, and second-learner isolation. The full Flutter and backend suites, both debug builds, and all four local live checks passed. The historical offline and catalogue regressions failed on their original implementations and passed on the current application.

The production app and backend are unchanged from the R1 base. Independent security approval remains pending. No authorized physical handset was available for profile mode or spoken screen reader verification.

## Repository preservation and cost

The original local branch references match the preflight snapshot. Native debug runs used audit-only device instances. The audit APIs, Firebase emulator and PostgreSQL instance were stopped after verification. All repository changes were committed locally on the requested branch. There were zero pushes, merges, deployments, paid API calls or Meshy credits used.

## Next milestone

On an authorized Android handset, repeat the same cold and warm Practice sequence in profile mode at the actual display refresh rate. Keep the per-action budgets visible and collect separate traces around assessment entry and the transition from confirmation to the graded result. If those paths still exceed budget, use the largest measured UI span to select one narrow ablation. Complete spoken TalkBack during the same device session.

## Evidence

- [Practice root cause, code paths and traces](PRACTICE-ROOT-CAUSE-ANALYSIS.md)
- [Controlled benchmark protocol, individual runs and pooled statistics](CONTROLLED-BENCHMARK-RESULTS.md)
- [Device inventory and profile-mode verification gap](PHYSICAL-DEVICE-PROFILING.md)
- [Runtime, accessibility, PDF and security regression evidence](REGRESSION-VERIFICATION.md)
