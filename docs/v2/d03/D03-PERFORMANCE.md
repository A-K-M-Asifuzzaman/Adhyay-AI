# D-03 performance, reliability and rehearsal (14 Dec 2026)

**Every number here is a local measurement. None is CI.**

- **Hardware:** Apple M3 Pro (11 cores), 18 GB RAM, macOS 27.2, on battery-and-mains conditions as found.
- **Models:** Qwen3-Embedding-0.6B, BGE reranker v2-m3 and mDeBERTa NLI, local. Qdrant 1.20.0 runs in Docker.
- **The machine also ran:** the protected original services (:8000, :8301, :9099), an editor and a browser.
- **Methods:**
  - per-stage timings: the real app in-process with timers wrapped around its pipeline methods, with no code changes;
  - end-to-end timings: from the API's request log;
  - load: `scripts/eval/n01_corpus_eval.py`, exactly as in R-03.

## 1. Where an AI Teacher turn spends its time

| Phase | Quiet Mac | Emulator running the app |
|---|---|---|
| API start until `/ready` (models loaded and warmed first) | 21.9 s | 18–57 s |
| First turn after `/ready` | 2.4 s (rerank 1.2, embedding plus Qdrant 0.6) | 1.4–2.9 s in later runs; 6.6 s once |
| Later turns | 0.2–2.0 s (entailment about 1.0 s when a premise is checked) | 0.2–2.2 s |
| Session creation; SSE replay of the verified answer | 0.24 s; 0.02–0.4 s | same |

**Findings:**
- **Models:** the local models (rerank, then embedding, then entailment) dominate a turn. Database, session and authentication costs are small.
- **No time to first token:** answers are verified before they are sent, so the stream replays a finished answer.
- **Model loading:** models load once per process at startup, never per request. The startup warm-up already covers them.
- **Warm-up experiment:** a warm-up with realistic, content-free input was tried and measured in an A/B against the original. It gave no gain (first turn 1.4–1.7 s old against 1.9–2.0 s new), so it was **not kept**.

**Where 16–17 s answers came from.** They appeared only when the Mac was busy with Gradle builds, test runs, several model-holding API processes and the emulator at once. During the D-03 rehearsals, 18 turn requests were logged:
- the first turn of each run took 5.4–14.1 s;
- later turns took 0.04–3.2 s, with single outliers of 5.8 s and 9.1 s;
- **none exceeded 15 s.**

So the main risk is contention on the presentation Mac, not a slow code path. The fix is operational: one API process, a quiet machine and a warm-up question (DEMO-RUNBOOK.md).

## 2. Timeouts (reliability, not speed)

| | Before | After (`07a7db0`, `5c99fe7`) |
|---|---|---|
| Server per-turn budget | fixed 15 s | `ADHYAY_TUTOR_TURN_TIMEOUT_SECONDS`, default 15, bounded 5–45 s; the demo uses **30 s** |
| App wait for the turn request | 15 s (the same as the server, so they raced) | `ADHYAY_TURN_TIMEOUT_SECONDS`, default 25, clamped 10–60 s; the demo APK uses **40 s**. Other requests keep 15 s |

**Why 30 s:** turns reached 14.1 s in rehearsal and 16–17 s on a busy Mac. That is bounded, double the old budget, and still ends a stuck turn with a retryable 504.

**Scope of the budget:** it covers the turn's work, not admission queueing (up to 6 s) or post-processing. The app's wait is therefore longer than both: 25 s against the default 15 s, 40 s against the demo's 30 s. If the app still gives up first, a retry with the same turn key replays the stored answer or asks again, so nothing is duplicated or lost (traced by the independent review).

**Tests:**
- the setting's default and bounds;
- a slow retrieval turn ends in a retryable 504 with nothing stored;
- the app's turn request carries the longer wait, and other requests do not.

**Behaviour that was not changed and is still covered by existing tests:**
- **Stop:** cancels the server turn (`POST …/cancel`). The live Stop test passed in D-01.
- **Retry:** reuses the turn's Idempotency-Key, so nothing is duplicated.
- **Assessments:** submissions replay or refuse a different second one (D-02, 23/23).
- **Server unavailable:** shows "Try again" (on-device journey step 10).

**Limit:** a timeout cancels the waiting request. A model call already running in a worker thread finishes its current batch before the thread is released.

## 3. 20-learner load (R-03 method: R-01 pool, cold, no score reuse, sustained)

| Learners | R-03 p95 | **D-03 p50** | **D-03 p95** | **D-03 p99** | Throughput | Errors | Timeouts |
|---|---|---|---|---|---|---|---|
| 1 | 1.27 s | 0.50 s | **1.15 s** | 1.15 s | 1.69 req/s | 0 | 0 |
| 10 | 4.84 s | 2.58 s | **5.17 s** | 7.17 s | 3.06 req/s | 0 | 0 |
| 20 | 8.33 s | 4.74 s | **8.85 s** | 10.09 s | 3.56 req/s | 0 | 0 |

- **Successes:** 310 requests, 100% success, 0 scope leaks, isolation checks correct. Peak RSS of the test process was 2.2 GB.
- **Conditions:**
  - memory pressure was high during the first part of the run, at 17 of 18 GB used, until two idle API processes were stopped;
  - CPU was sampled every 10 s (`load-sampler.log`, in the evidence folder).
- **Target:** **the 6 s target at 20 learners is still not met.** Nothing in D-03 targeted throughput. The difference from R-03 is within run-to-run noise. Closing the gap needs fewer reranked pairs or more reranker hardware.

## 4. Rehearsal

| Run | Result |
|---|---|
| Android API 36 emulator, the NCTB journey test (debug build of the `ed95a40` code) | **Pass**, 37 screenshots. Steps: sign in, guided setup, NCTB catalogue, add (download 13 s, SHA-256 match), reader and PDF page, AI Teacher with a verified citation, Guide me, History, Bangla, practice (no NCTB questions, so the demonstration book), results with evidence, progress, a second learner's isolation |
| iOS 26.5 simulator, the same test | **Pass**, 37 screenshots |
| The exact release APK on the emulator, driven by adb | Launch 4 s; sign-up through the Auth Emulator, then Home (6 s); the catalogue API; guided setup; the NCTB catalogue (2 s); real NCTB download, SHA-256 match and library add (36 s, confirmed in the database); the AI Teacher with all 8 server modes. **An AI answer, citation, practice and progress were not completed in the release build** because the adb-driven send tap did not register. The same flows pass in the debug build on the same device |
| The final release APK (`66adf53`, SHA-256 `bd70d528…a901`, 40 s turn wait) on the emulator | Install; launch in 4 s; sign-up to Home in 5 s; guided setup; NCTB catalogue in 2 s; download, SHA-256 match and library add in 36 s; **a grounded AI Teacher answer**. The answer's event stream was fetched and the answer was labelled "The textbook's own words"; server turns took 5.4 s in Front matter (an honest "not in this chapter") and 1.3 s in Chapter Fourteen. Opening a citation, practice and progress were not driven in the release build |
| Nothing Phone (3a) Pro | Not connected. Only static compatibility was checked (arm64, minSdk 24 ≤ Android 15) |

**Fixed during the rehearsal:** an NCTB chapter without questions showed "Couldn't load" with a Try again that could never succeed. It is now a calm empty state (`d1d58a0`).
