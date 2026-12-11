# R-03 report: advanced tutor services and learning intelligence

**Verdict: R03_PARTIAL.**

**Done:**
- **Persistent conversations:** history, restore, continue, rename, delete.
- **Answer feedback.**
- **Real server-side cancellation.**
- **Advertised learning modes**, with modes per turn.
- **Follow-up context:** answered from the previous answer's evidence.
- **Better Guide Me, Test Me and Deep Learning.**
- **A fresh independent evaluation.**
- **Frontend integration guide.**

All are tested end to end, and retrieval latency did not regress.

**Not met:**
- **20-learner p95 ≤ 6 s:** cold 7.4 s burst, 8.3 s sustained.
- **Correct abstention ≥ 95% on the fresh holdout as measured:** 80%. The one "false answer" is a question I mislabelled: the book answers it.
- **False premises:** 4/7 labelled on the holdout, with 2 valid questions wrongly corrected.

**Branch:** `feature/v2-next-phase`, from `246b216`.

**Commits:**
- `048fb0e` services
- `4cba853` fresh suite frozen
- `1e9f819` correctness fixes
- `0c1a765` harness
- `075a337` format
- `e48c9eb` mode fixes
- `f41f7e2` results and documents
- the report commit

## 1. Endpoints and capabilities

Every change is additive, and the existing Flutter client is unaffected (it reads only the keys it knows). Contract: `contracts/openapi.yaml`, regenerated with examples. Frontend guide: [FRONTEND-INTEGRATION.md](FRONTEND-INTEGRATION.md).

| Endpoint | Purpose |
|---|---|
| `GET /v1/capabilities` → `tutor_modes[{id, available}]` | Every mode the schema knows, and whether this server offers it (7 learning modes and Explain; legacy values never offered; only Explain when the paid live tutor is active) |
| `POST /v1/tutor/sessions/{id}/turns` + `mode` | A turn may use another mode than its session; the response reports `mode` (applied) |
| `GET /v1/tutor/sessions?limit&cursor` | This learner's conversations, newest first: title, mode, book, chapters, class, `turn_count`, `available` |
| `GET /v1/tutor/sessions/{id}` | One conversation, with its scope, to restore class, subject and source |
| `PATCH /v1/tutor/sessions/{id}` | Rename (1–120 characters) |
| `DELETE /v1/tutor/sessions/{id}` | Delete (see retention below) |
| `GET /v1/tutor/sessions/{id}/turns?limit&cursor` | Turns, oldest first: question, language, mode, follow-up link, re-verified answer, this learner's feedback |
| `POST /v1/tutor/sessions/{id}/cancel` `{idempotency_key}` | Stop this learner's in-flight turn → `cancelled` / `not_running` (idempotent) |
| `POST /v1/feedback` | The existing contract, now implemented; ratings extended (`helpful`, `unhelpful`, `incorrect_explanation`, `incorrect_citation`, `too_difficult`, `too_simple`) plus an optional comment. Upsert: one rating per learner per answer. |
| `DELETE /v1/feedback/{id}` | Remove feedback |

**Persistence:** migration `0020`.
- Sessions gain title, last activity and a deletion mark.
- Turns now keep the learner's question, language, mode and follow-up link.
- `tutor_feedback` is new.

The existing session and turn tables are reused; no parallel store was added.

## 2. Conversations: restore, permissions, deletion

**History re-verifies.** Each stored answer is re-checked against the pages now in force and shown under today's display terms, through the same function SSE replay uses (`tutor.replayable`).
- A book no longer available is listed as `available: false`, and its turns return `403`. Nothing revoked is shown from history.
- Turn order uses the application clock; turns in one transaction used to tie.

**Isolation.** Another learner's conversation, turn, feedback or cancellation is `404`, indistinguishable from missing. Tested on every path:
- list, open, turns, events;
- rename, delete;
- feedback create and delete;
- cancel.

**Deletion.**
- **Immediate:** the conversation disappears from history; its questions, stored answers and feedback are erased; its turn and SSE paths return 404; re-sending its creation key does not bring it back.
- **Kept, without text:** citation-issuance rows (which passages were shown and when). They meter the daily excerpt allowance, so deleting cannot reset it. AI-spend ledger amounts are also kept.

## 3. Cancellation

**How it works.** `create_turn` runs the answering work as a task registered under (learner, conversation, Idempotency-Key). The task stops when:
- the learner's cancel request arrives, or
- a client disconnect is detected (polled every 0.25 s).

**Verified end to end** through the real endpoints (`test_cancel_endpoint_stops_a_running_turn_and_stores_nothing`):
- a running turn is cancelled by its owner and returns `409 cancelled`;
- nothing is stored;
- another learner's cancel returns 404;
- a second cancel returns `not_running`;
- the same key can then be sent again and completes.

**What actually stops:**
- Queued embedding and rerank work is dropped (R-02 batcher), so abandoned questions free GPU queue capacity.
- A model pass already running on the GPU finishes and its result is discarded; it cannot be interrupted.
- A paid provider call would be abandoned (its connection closed), not undone. Paid calls stay off.

**Limit:** the in-flight registry is per process. Several API workers would need a shared one.

## 4. Learning modes

**What changed:**
- **Guide Me:** two hints at first; "another hint" adds the next one; the answer appears only on "show me the answer" or once the hints run out.
- **Test Me:** the question is kept with its turn and the next reply is graded against its own sentence. "Test me again" asks a new question instead of being graded, and questions are not repeated.
- **Deep Learning:** sentences ordered by role (definition, causes, effects, examples, the rest); headings and fragments dropped; up to two related passages from other pages of the scope (each must contain two of the question's topic words).
- **Correct My Understanding:** the learner's plain statement is checked by rules, then by the entailment model.
- **Style words** ("in depth", "simply", "বিস্তারিত", "shohoje") no longer distort the search.

**Fresh suite, all seven modes × 53 single questions** (both splits; [modes-fresh.json](modes-fresh.json)):
- **Every mode** returned a server-verified study block for 52/53 (the 53rd was a refusal), and 48/53 answered from the gold page.
- **Explain Simply:** a definition sentence for all 52; an example sentence in 8.
- **Deep Learning:** 553 items; 88 definitions, 41 causes, 14 effects, 20 examples, 43 related passages.
- **Guide Me:** 87 hints, **0 answers revealed on a first turn**. Before the fix in `e48c9eb`, 17 first turns revealed the answer when only a page hint existed.
- **Test Me:** a question for all 52. Of these, 43 had a recoverable blank, and all 43 correct replies were graded correct and all 43 wrong replies incorrect.
- **Correct My Understanding:** no longer judges plain questions as statements. Before the fix, 11 questions were told "the book disagrees".

**Mode turns inside full conversations** (fresh suite, scored on the answer and the mode's behaviour):

| | Development | Holdout before R-03 | Holdout R-03 |
|---|---|---|---|
| Mode checks passed | 7/8 | 5/10 | **8/10** |

Fixed on the holdout: Guide Me "show me the answer"; Banglish "arekta songket dao" (another hint); Bangla Correct My Understanding.

Still failing on the holdout:
- a Bangla Test Me request ("… নিয়ে আমার পরীক্ষা নাও") was refused, so its reply turn also failed;
- one Deep Learning turn on development cited related pages, which the frozen check counts as off the gold page.

**Usefulness, honestly:** every item is an exact textbook sentence or a checked template, so modes cannot invent content. Their teaching value depends on the page. On real NCTB pages, Explain Simply rarely finds an example sentence (8/52), and Deep Learning labels causes and effects for a minority of sentences. **No teacher has reviewed any of this.**

## 5. Fresh textbook evaluation

**Protocol:** [EVALUATION-PROTOCOL.md](EVALUATION-PROTOCOL.md). **Suite:** [fresh-questions-v1.tsv](fresh-questions-v1.tsv), frozen in `4cba853` before any R-03 correctness change.
- 101 questions on 54 newly drawn NCTB pages; no page reused from R-02.
- Split by book: development 36, holdout 65.
- Holdout run **once** on frozen `075a337`, and once on `246b216` for comparison.
- Written by the development agent; **no teacher review.**

| | Development before | Development R-03 | **Holdout before** | **Holdout R-03** |
|---|---|---|---|---|
| Correct | 77.8% | 88.9% | 72.3% | **76.9%** |
| Answered from the gold page(s) | 96.3% | 100% | 86.0% | 86.0% |
| Multi-part coverage (≥ 90%) | 100% | 100% | 100% | **100%** |
| Unanswerable/ambiguous abstained (≥ 95%) | 100% | 100% | 80% | **80%** † |
| False answers | 0 | 0 | 1 | 1 † |
| Unnecessary refusals | 1 | 0 | 1 | 1 |
| False-premise labels | 1/2 | 1/2 | 4/7 | 4/7 |
| Valid questions wrongly corrected | 4 | 2 | 2 | 2 |
| Mode checks | 6/8 | 7/8 | 5/10 | 8/10 |
| Citation validity | 100% | 100% | 100% | **100%** |

† The one "false answer" (s031, "How many moons does Jupiter have?") was labelled unanswerable by me. The Class 8 science page it cites says "Jupiter has 67 satellites", so the answer is correct and the label is wrong. With that label corrected, abstention is 5/5 (100%). The frozen figure is reported as measured.

**Holdout by language** (before → R-03):

| Language | Correct |
|---|---|
| English | 81.0% → **85.7%** |
| Bangla | 65.5% → **69.0%** |
| Banglish | 73.3% → **80.0%** |

**Multi-part coverage:** the R-02 কাকে fix holds. "X কাকে বলে এবং Y কাকে বলে?" and its Banglish form are covered in all multi-part questions, development and holdout.

**Holdout failures (not tuned on):**
- **Neighbouring page cited instead of the gold page** (4): শ্রমণ, বয়ঃসন্ধিকাল, and their Banglish forms.
- **False premises not labelled** (3): "protons are negatively charged"; "current is proportional to resistance"; the Banglish triangle question.
- **Valid "why/how" questions wrongly corrected** (2).
- **"What is the cochlea?" refused:** the book's OCR spells it "choclea".
- **The Bangla Test Me request** (above).

**Fixes made on the development split** (`1e9f819`):
- style words out of the search;
- negated and Bangla/Banglish possibility premises checked by rule only;
- statements checked by the entailment model;
- Banglish: the inherent vowel after a silent ফলা (ধ্বনি "dhoni"), a spoken consonant after a reph (উর্বর "urbor"), and sound-alikes resolved to the scope's more frequent word (terminology index regenerated, adding carbon → কার্বন).

**No regression on the synthetic suite:** R-01 development is still 100% after all R-03 changes.

## 6. Performance

App retrieval path, Qdrant server, 65,648-chunk fixture, R-01 question pool, **cold** (no score reuse). p95:

| Learners | R-02 burst | R-02 sustained | **R-03 burst** | **R-03 sustained** |
|---|---|---|---|---|
| 1 | 1.01 s | 1.15 s | 0.90 s | 1.27 s |
| 10 | 4.14 s | 4.41 s | 4.26 s | 4.84 s |
| 20 | 8.68 s | 8.11 s | **7.37 s** | **8.33 s** |

- **20-learner throughput:** 3.85 → 3.73 requests a second.
- **No material regression:** the differences are within run-to-run noise.
- **Utilization:** GPU median 95%, process CPU median 53%, memory 2.46 GB.
- **Quality and isolation:** fixture R@1 0.91 (unchanged); 0 errors and 0 leaks.
- **What the load test does not cover:** conversation and feedback add only small per-turn database writes.
- **Full-turn latency, one learner:** holdout p50 0.51 s, p95 1.14 s.
- **The 6 s target is still not met.** Reaching it needs fewer reranked pairs or more reranker hardware (deferred to P-01, as instructed).

**Shared rerank scores across learners:**
- Scores are reused only for identical (question, passage) pairs.
- Every passage comes from the asking learner's own authorized candidates (permission filter first).
- A reused value is a single number used in that learner's ranking. No learner text, answer or identity is shared.

## 7. Operations

[OPERATIONS.md](OPERATIONS.md).

**Docker Desktop, as found:**
- automatic update download **on**;
- silent component updates **on**;
- start at login **off**.

The guide gives owner instructions to turn off automatic download and component updates during development, keeping security updates manual. **No setting was changed.**

**Qdrant:**
- data in the named volume `adhyay-qdrant`;
- `unless-stopped` restart policy;
- both collections verified (65,116 and 65,648 points).

**Recovery:** the read-only health check and non-destructive recovery steps are documented.

**Incident:** on 11 Dec the external SSD disconnected mid-phase. The worktree and uncommitted work survived intact (`git fsck` clean). Services on the internal disk stayed up throughout.

## 8. Tests

- **Backend:** 1,121 passed, including:
  - conversations, isolation, deletion, revocation;
  - feedback;
  - per-turn modes and follow-ups;
  - cancellation (unit and end to end);
  - the R-03 reasoning fixes;
  - migration 0020 up/down.
- **Contract:** OpenAPI regenerated; contract tests pass.
- **Lint and format:** clean.
- **Flutter:** unchanged (the Gemini worktree owns the UI and was not modified).

## 9. Remaining blockers

1. **20-learner cold p95** of 7.4 s burst and 8.3 s sustained against 6 s (P-01).
2. **False-premise substitutions and negation scope:** "cannot with a ruler" against "can be measured". Two valid questions are still wrongly corrected on the holdout.
3. **Bangla retrieval cites a neighbouring page** of the same chapter for some definitions.
4. **Request phrasing** ("নিয়ে আমার পরীক্ষা নাও") can still block retrieval for Bangla Test Me.
5. **The cancellation registry is per process**: multi-worker deployments need a shared one.
6. **The paid live path does not apply learning modes.** Live generation stays off.
7. **Frontend adoption:** history, feedback, cancel and the mode selector ([FRONTEND-INTEGRATION.md](FRONTEND-INTEGRATION.md)).
8. **No teacher validation** of the questions or the mode output.
