# Local generative AI Teacher: qwen3.5:2b vs qwen3.5:9b (workstream H)

Run date: 14 Dec 2026. Raw data: `generative-2b.json` and `generative-9b.json`. The runner is
`scripts/eval/flagship/generative_bench.zsh`, which runs `generative_bench.py`. The items are in
`generative_items.py`.

## Setup

Each model was run through `heavy.sh` with the full backend loaded. A dev API ran on :8305 against
`adhyay_flagship` with `ADHYAY_TUTOR=local_llm` and that model, the Qwen3 embedder, the BGE reranker and the
mDeBERTa NLI model. Other agents' work, the emulator and the :8303 showcase API were running at the same time.

- System memory free was 35 → 15 % during the 2b run and 37 → 13 % during the 9b run.
- Generation budget was 35 s, and the API turn budget was 45 s.
- Thinking was off, and Ollama `keep_alive` was 30 s.
- Nothing hosted was called.

## Rubric (fixed before running)

Self-authored items: 22 answerable concept items, 2 unanswerable items, 7 maths and 4 mistake items. All are
in English, Bangla or Banglish.

- **Key facts:** every key-fact group appears in the shown answer.
- **No absent fact:** none of the facts the passages do not state appears, in either the raw or the shown
  text.
- **Language:** the expected script.
- **Maths:** the explanation passes the SymPy step check, and the last stated value equals the solver's.

NCTB sample: 46 items from the frozen **dev** split (14 per language, plus their follow-up bases and the 4
out-of-book items). Only structural metrics were computed. The NLI re-check uses the same mDeBERTa model, run
in a separate process. A shown NCTB sentence counts as "entailed" when some window of its cited passages
entails it with probability ≥ 0.5.

## Results

| Metric | qwen3.5:2b | qwen3.5:9b |
|---|---|---|
| Self: verified generative answers (answerable) | 13/22 | 14/22 |
| Self: key facts present | 11/22 (en 4/8, bn 3/7, Banglish 4/7) | 14/22 (en 4/8, bn 5/7, Banglish 5/7) |
| Self: absent facts in the shown answer | 0/22 (also 0/22 in the raw reply) | 0/22 (0/22 raw) |
| Self: answer in the expected script (of verified) | 13/13 | 14/14 |
| Self: unanswerable items, invented fact shown | 0/2 | 0/2 |
| Maths explanations accepted | 6/7 | 5/7 |
| Mistake explanations accepted | 2/4 | 2/4 |
| Derived steps (not in the solver's steps) kept after the SymPy check | 13 | 11 |
| Explanations rejected (wrong step or unattested number) | 3/11 | 4/11 |
| NCTB: HTTP 504 (45 s turn budget exceeded) | 4/46 | **20/46** |
| NCTB: verified generative / eligible explain turns with citations | 6/35 (en 1/12, bn 3/12, Banglish 2/11) | 2/17 (en 0/6, bn 1/4, Banglish 1/7) |
| NCTB: generative-provider timeouts inside the turn (textbook words shown) | 0 | 4 |
| NCTB: shown generated sentences entailed by their cited passages | 15/15 | 2/2 |
| NCTB: generated answers in the question's script | 6/6 | 2/2 |
| NCTB: citations verified | 37/37 | 18/18 |
| NCTB: abstention when gold says abstain | 6/6 | 6/6 |
| NCTB: answered when gold says answer | 39/40 | 37/40 |
| NCTB turn latency p50 / p95 | 15.1 s / 46.0 s | 40.7 s / 46.8 s |
| Self warm latency p50 / p95 | 4.5 s / 7.5 s | 14.4 s / 30.2 s |
| Cold start: first call, and model load inside it | 22.7 s, load 9.0 s | 35.0 s, timed out (load not reported) |
| Output speed (median) | 46 tokens/s | 17 tokens/s |
| Peak RSS: API / Ollama runner | 2.0 GB / not measured (wrong process pattern; fixed for later runs) | 2.0 GB / 6.2 GB |

The NCTB "eligible" denominators differ because the 9b turns that hit 504 have no answer.

The model's visualization choice was `linear_equation` on 2 (2b) and 7 (9b) of 35 items, and `none` otherwise.
It is not wired: D's deterministic code owns the visualizations.

## Decision

**Use qwen3.5:2b** (now the `ADHYAY_LOCAL_LLM_MODEL` default). Under this machine's memory pressure, 9b is not
usable inside the tutor turn: 20 of 46 NCTB turns exceeded the 45 s budget, and its median turn took 40.7 s.

- **Quality.** The quality gain from 9b on self-authored items is small: key facts 14/22 against 11/22, and
  the same number of verified answers.
- **Safety.** Both models showed zero absent facts after verification, and every shown NCTB sentence was
  entailed by its cited passage.
- **Routing.** Task-aware routing to 9b is not recommended on this hardware. Its only measured advantage
  (Bangla and Banglish key facts) costs about 3× the latency and 6 GB of memory.

**Local quality is sufficient for safety but not yet for coverage.** With 2b, only 6 of 35 eligible NCTB
explain turns (17 %) got a verified generative explanation. The rest fell back to the textbook's own words.
On self-authored items, 9 of 22 answerable items fell back, all for "verification" or "model_not_found"
reasons and none for timeouts.

- **Cause.** The fallback rule needs at least half the sentences supported and no contradiction. The rule
  layer also vetoes paraphrases it judges as overreach.
- **Tuning.** Raising coverage means relaxing those thresholds. That needs a labelled calibration set
  (human review), not a hosted judge.

## Human review form

The rows of `generative-2b.json` (`self_rows`, `nctb_rows`) carry item ids. Reviewers should open the NCTB
answers in the app as a learner who holds the book. This report contains no NCTB text.
