# Multi-user performance report (F-02)

**What was measured.** `scripts/eval/f02_load.py` runs N authenticated learners at once against one FastAPI process. Requests go over an in-process HTTP transport. The process uses a real local PostgreSQL pool, the real retrieval stack and real rights checks.

Each learner:
- reads the shared catalogue;
- writes their own progress event;
- asks one tutor question and reads its verified stream;
- checks their own progress.

A second learner then tries to read that stream, which must be denied. A separate test fires 20 simultaneous paid-ledger reservations without any provider call.

**What was not measured.**
- Live provider latency: the answer provider is a mocked tutor (55 ms) in every run, so **these are not live-provider concurrency results**.
- Real Firebase tokens, network delay, TLS, multiple processes, sustained load and phones.

| Run | Retrieval | Scope of the question |
|---|---|---|
| A (Codex's method, reproduced) | Hash embedder (model-free) | One page |
| B | Real Qwen3-Embedding + bge-reranker-v2-m3 (Apple GPU) | One page (1 passage scored) |
| C | Same as B | Whole chapter (6 passages reranked): the realistic worst case |

Raw results: `runs/load-hash.json`, `runs/load-models.json`, `runs/load-models-chapter.json`, plus Codex's `runs/codex-load-final.json`. After the per-learner admission change, run A was repeated with the same outcome: 0 errors, full isolation, ledger 2/18 (`runs/load-hash-fair.json`).

## Results

| Run | Learners | Turn p50 | Turn p95 | Turn p99 | Queue wait p95 | Retrieval p95 | Turns/s | Unexpected statuses | CPU (% of one core) | Peak RSS | DB connections in use (peak) |
|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|
| A | 1 | 81 ms | 81 ms | 81 ms | 0 ms | — | 5.1 | 0 | 50% | 170 MB | 1 |
| A | 5 | 136 ms | 195 ms | 195 ms | 122 ms | — | 19.1 | 0 | 54% | 171 MB | 4 |
| A | 10 | 191 ms | 325 ms | 325 ms | 254 ms | — | 22.2 | 0 | 60% | 172 MB | 10 |
| A | 20 | 354 ms | 642 ms | 655 ms | 574 ms | — | 21.2 | 0 | 66% | 174 MB | 15 |
| B | 1 | 688 ms | 688 ms | 688 ms | 0 ms | 615 ms | 1.3 | 0 | 82% | 2.1 GB | 1 |
| B | 5 | 405 ms | 615 ms | 615 ms | 401 ms | 236 ms | 7.3 | 0 | 99% | 2.1 GB | 5 |
| B | 10 | 844 ms | 1,404 ms | 1,404 ms | 1,176 ms | 273 ms | 6.6 | 0 | 108% | 2.1 GB | 10 |
| B | 20 | 1,191 ms | 2,189 ms | 2,288 ms | 1,958 ms | 181 ms | 8.1 | 0 | 115% | 2.1 GB | 15 |
| C | 1 | 3,296 ms* | 3,296 ms* | 3,296 ms* | 0 ms | 3,218 ms* | 0.3 | 0 | 127% | 2.3 GB | 1 |
| C | 5 | 736 ms | 1,066 ms | 1,066 ms | 732 ms | 413 ms | 4.4 | 0 | 79% | 2.3 GB | 5 |
| C | 10 | 982 ms | 1,828 ms | 1,828 ms | 1,482 ms | 409 ms | 5.1 | 0 | 84% | 2.3 GB | 10 |
| C | 20 | 2,014 ms | 3,575 ms | 3,736 ms | 3,217 ms | 330 ms | 5.1 | 0 | 91% | 2.3 GB | 15 |

\* The first chapter question per book revision also indexes that chapter (one time; persisted across restarts with `ADHYAY_QDRANT_PATH`).

**Correctness at every level:**
- each learner saw only their own progress;
- every answer cited exactly the expected page;
- every cross-account stream read was denied (N−1 for N > 1);
- no 429 or 503 status occurred.

**Ledger:** 20 simultaneous reservations against a ceiling of 2 gave **2 accepted and 18 refused**, with no provider call.

The error rate was 0% in every run. Throughput with real models is bounded by the serialized local models at about 5–8 turns/s per process. That is ample for 10–20 learners, who ask questions minutes apart rather than all in the same second.

## Admission design for 20 active learners

| Control | Value |
|---|---|
| Admission order | Authentication first, then FIFO admission (asyncio's semaphore queue) |
| Global bound | 2 active tutor turns and 18 queued, per process |
| Wait limit | 6 s, then `429` "try again shortly" |
| Per learner | **At most one turn in flight per learner (new)**. A second simultaneous question returns `429` "Your previous question is still being answered", so one account cannot crowd out a class |
| Database | Queued turns hold no database connection. Peak was 15 connections at 20 learners |
| Existing limits | The per-learner rate limit and owner-scoped idempotency are unchanged |

**The AI concurrency limit stays at 2.** Retrieval models are serialized behind one lock per model, so more active slots would not add throughput. The paid ledger's two concurrent reservations remain the live-provider limit. Nothing measured justifies raising it. At 20 simultaneous chapter questions, p99 (3.7 s) stays below the 6 s admission bound.

## When to scale

The design scales without a rewrite:
- run more API workers or hosts behind a shared Qdrant service (the same versioned collection);
- keep PostgreSQL as the authority for ownership, rights, progress and the ledger;
- bound model concurrency per host.

Do this when one process can no longer keep the 20-learner p99 under the wait limit, or when live providers are activated. Measure first: sustained mixed load, real Firebase, network latency, phones, and the approved live provider.
