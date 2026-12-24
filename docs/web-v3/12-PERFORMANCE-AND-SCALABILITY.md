# 12 Performance and scalability

## Baseline

What is known about the current system, with its source.

| Measure | Value | Conditions | Source |
|---|---|---|---|
| Non-AI API requests, p50 | 8 ms (1 learner) to 32 ms (20 learners) | One process, in-process transport, local PostgreSQL, model-free | [M] [evidence](evidence/W00-BASELINE.md) |
| Tutor turn with a 55 ms mocked tutor, p95 | 82 ms (1) / 195 ms (5) / 350 ms (10) / 634 ms (20) | Same; turn time dominated by the admission queue (2 active turns) | [M] |
| Queue wait p95 at 20 learners | 570 ms | Same | [M] |
| Retrieval with real embedding and reranker, p95 | 744 ms | Single queries, holdout2, Apple GPU | [R] [comparison](../v2/f02/EMBEDDING-MODEL-COMPARISON.md) |
| Retrieval under load, p95 | 181–273 ms (page scope), 330–413 ms (chapter scope) | 5 to 20 learners, real models, mocked tutor | [R] [F-02 load](../v2/f02/MULTI-USER-PERFORMANCE-REPORT.md) |
| Peak memory of one API process with local models | 2.1–2.3 GB | Same | [R] |
| Full answer with local generation, p50 / p95 | 5.4 s / 12.8 s held-out; 4.2 s / 10.7 s unseen | `qwen3.5:2b`, 45 s turn limit, presentation machine under memory pressure | [R] [final eval](../v2/flagship/FINAL-EVAL.md) |
| Official-book answers on the phone | 20 to 38 s per question | Android phone over USB to the laptop server | [R] [acceptance](../v2/flagship/ANDROID-ACCEPTANCE.md) |
| Sustained 20-learner load (R-03 method), p95 per request | 1.15 s with 1 learner, 5.17 s with 10, 8.85 s with 20; 0 errors | Cold, no score reuse, real models, memory pressure at 17 of 18 GB during part of the run; missed its 6 s goal | [R] [D-03 performance](../v2/d03/D03-PERFORMANCE.md) |
| Maths solve on the phone | 0.04 s | Typed linear equation | [R] |
| Time to first visible tutor text | Equal to full answer time | The stream replays a finished answer | [M] (code inspection) |
| Web frontend | None exists | | |

Not measured: live generation under concurrency, the system on server hardware, any browser metric.

## Budgets

Separate budgets for each kind of wait. All are server-side p95 at the pilot capacity target unless stated, on the production hardware chosen in W10. Every value is a **target [T]**; the gap column says how far the baseline is.

| Budget | Target [T] | Baseline | Gap and how it closes |
|---|---|---|---|
| Synchronous application actions (catalogue, reader page, progress, notes, practice submit) | p95 ≤ 250 ms server; ≤ 1 s to usable UI on the reference phone | 32 ms p50 at 20 learners, model-free [M] | Likely met; confirm with a mixed-workload load test in W10 |
| Practice grading on submit | p95 ≤ 300 ms | Included above | Confirm in W06 |
| Retrieval (scope resolution, lexical, dense, rerank, gate) | p95 ≤ 800 ms | 744 ms single, 413 ms under load (chapter) [R]; 8.85 s per request at 20 learners in the sustained D-03 run [R] | The sustained figure must come down: inference service with batching, adequate memory, index tuning (W09) |
| Time to first tutor event | p95 ≤ 300 ms, including while the turn waits in the queue | Equals full answer time | The 202 comes before the queue: [ADR 0012](../adr/0012-progressive-verified-tutor-streaming.md) (W04) |
| Revocation check with Firebase, per request | p95 ≤ 50 ms added | Not measured; every recorded run used the emulator or a fake | [ADR 0011](../adr/0011-browser-authentication.md) decision 8 (W02). Included in the budgets above |
| Time to first verified sentence | p95 ≤ 5 s | Not measurable today | Streaming generation plus sentence verification; generator choice (RAG-11) |
| Full verified answer | p95 ≤ 15 s; hard limit 45 s | 12.8 s held-out, 20–38 s official books [R] | Generator and hardware (RAG-11, W09); measured on official-book items specifically |
| Maths solve | p95 ≤ 1 s | 0.04 s [R] | Met for typed problems |
| Image question to confirmed transcription | p95 ≤ 8 s | Not measured | W05 |
| Model service availability | 99.5 % monthly for the pilot | None | W10 monitoring |

Client-side timeouts follow the budgets: 10 s for synchronous calls (then a retry option), stream idle timeout 20 s (the server sends something at least every 10 s; the Flutter app gives up after 15 s), total turn display limit 50 s.

## Capacity targets

The planning model uses Little's law: concurrent AI turns ≈ question arrival rate × time per turn.

| Scenario | Active learners | Arrival assumption [A] | Turn time | Concurrent AI turns |
|---|---|---|---|---|
| Pilot, normal evening use | 50 | 1 question per learner per 3 min | 10 s | ≈ 3 |
| Pilot, classroom burst | 40 in one class | All ask within 60 s | 10 s | ≈ 7 at peak |
| First release | 500 | 1 per 3 min | 10 s | ≈ 28 |

The current admission control allows 2 active turns per process and queues the rest for at most 6 s before answering 429. A classroom burst would therefore produce 429s on today's single-process, local-model set-up. Closing this needs: more generation throughput (batched or parallel inference on suitable hardware, or an approved hosted generator), more API workers once models move to the inference service ([ADR 0017](../adr/0017-model-provider-independence.md)), and a burst test as an acceptance gate.

| Capacity target [T] | Pilot | First release |
|---|---|---|
| Concurrently active learners with no errors other than polite 429s under burst | 50 (bursts of 40 in one class) | 500 |
| Sustained AI turns per second meeting the answer budget | 0.7 | 3 |
| 429 rate in a classroom burst test | ≤ 2 % of turns, each retried successfully within 30 s | ≤ 1 % |
| API error rate (5xx) | ≤ 0.1 % | ≤ 0.1 % |

## Frontend budgets

Reference device: a mid-range Android phone with 3 to 4 GB of memory, Chrome, on a throttled 4G profile (Lighthouse mobile defaults). Measured in CI with Lighthouse and in the field with privacy-preserving first-party Web Vitals reporting (opt-in for students, see [11](11-SECURITY-PRIVACY-THREAT-MODEL.md#data-minimisation)).

| Metric | Target [T] |
|---|---|
| Largest Contentful Paint, p75 | ≤ 2.5 s public pages; ≤ 3.0 s app dashboard |
| Interaction to Next Paint, p75 | ≤ 200 ms |
| Cumulative Layout Shift, p75 | ≤ 0.1 |
| Total Blocking Time, lab | ≤ 200 ms public pages; ≤ 300 ms app shell |
| JavaScript, Brotli, first load | ≤ 150 KB public pages; ≤ 200 KB app shell; reader and pdf.js loaded on demand. Framework code alone is 120 KB [M] |
| Fonts, first load | ≤ 150 KB per language |
| Memory in the reader | No crash on the reference device with a 300-page book; pages outside the viewport released |
| Offline shell | App shell opens with no network after first visit |

[ADR 0009](../adr/0009-web-frontend-nextjs.md#performance-budgets) sets out how each is measured and which misses trigger the fallback to Vite.

## Browser support

| Browser | Support |
|---|---|
| Chrome and Edge (desktop and Android), last two major versions | Full |
| Samsung Internet, last two major versions | Full |
| Safari on iOS and iPadOS, last two major versions | Full |
| Safari on macOS, last two major versions | Full |
| Firefox, last two major versions | Full |
| Older browsers | Public pages readable; the app shows a supported-browser message |
| Android Go and devices under 2 GB of memory | Best effort; the text reader view must work |

The exact version list is fixed in W01 from current usage data for Bangladesh, and checked by Playwright projects and a manual device pass each phase.

## Scalability path

1. One API process with in-process models (today).
2. Inference service separated; 2 to 4 API workers on one host (W09 to W10).
3. Generation on dedicated hardware or an approved hosted provider; inference service with batching (W09).
4. A second application host behind the proxy; PostgreSQL managed with a read replica if read load requires it (after measurement).
5. Qdrant on its own host when the corpus or query rate requires it.

Each step happens only when a load test shows the previous one missing its budget.

## Performance experiments

| ID | Question | Method | Phase |
|---|---|---|---|
| PERF-01 | Time to first token and tokens per second for each candidate generator on candidate hardware | Fixed prompts from the frozen set, warm and cold | W04, W09 |
| PERF-02 | Does the classroom burst target hold? | Load harness extended with real generation and a burst profile of 40 learners in 60 s | W09, W10 |
| PERF-03 | Retrieval p95 on the full corpus under load | F-02 harness against the full index on production-like hardware | W09 |
| PERF-04 | Web Vitals on the reference device | Lighthouse CI and a physical device pass | W01 onward |
| PERF-05 | Memory of the reader with large scanned books | Device test with the largest supported book | W03 |
