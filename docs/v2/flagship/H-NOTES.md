# Workstream H (local generative AI Teacher): notes

Branch `flagship/h-generative`, worktree `Adhyay-AI-fl-h-generative`. It merges the integration branch at
`bf9dae0` (B, D, E, F, A). Contract: `flagship-coord/CONTRACT.md`.

## Status

- `services/api/generative_teacher.py` holds:
  - `OllamaClient`: loopback only, so a non-local URL is refused; no tools, thinking off, capped output,
    keep-alive `30s`, and a JSON-schema reply.
  - `LocalClaimVerifier`: mDeBERTa NLI over passage windows, cached by claim digest.
  - `LocalTeacher` (`teach`, `generate`, `explain_math`, `excerpts`).
  - The maths checks (`equations`, `step_holds`, `math_problem`) and the replay check (`verify_generated`).
- **Setting.** `ADHYAY_TUTOR=local_llm` (default `demo`, unchanged), with `ADHYAY_LOCAL_LLM_MODEL`, `_URL`,
  `_TIMEOUT_SECONDS` (default 20, which must leave 3 s of the turn budget), `_KEEP_ALIVE` and `_MAX_TOKENS`.
  It needs multilingual retrieval and the NLI snapshot. In `app.configure_ai`, the provider is `LocalTeacher`
  and the claim verifier is its NLI checker. The showcase configuration is untouched.
- **Concept path (Explain mode only).** Generation flows through these steps:
  1. **Rights.** Every passage's revision must pass `may_retrieve` again inside the provider. Without a
     learner copy or a grant, nothing reaches the model.
  2. **Generation.** The model writes at most 6 sentences, each citing passage numbers.
  3. **Sentence checks.** Each sentence goes through `claim_check.assess` and then the NLI judgment, via the
     existing hybrid `semantic_verifier.decide`. Rules veto number, negation and overreach errors, and NLI
     decides paraphrases. Unsupported sentences, sentences in the wrong script and sentences with invalid
     cites are dropped.
  4. **Fallback.** The textbook's own words are shown when no sentence survives, when any sentence is
     contradicted, when fewer than half survive, on a timeout, when the model is unavailable, or when the
     reply is malformed.
  5. **Re-verification.** `verify_answer` then re-checks the result with the same judgments.

  The learning modes keep exact excerpts (`LocalTeacher.excerpts`).
- **Maths.** B's router answers maths through `math_solver`. `tutor.explained` then asks the model to explain
  the solver's `math` work, and also the learner's mistake when the question says "I got x = 5".
  - Derived steps are not checked against the textbook. Each written equation must be an identity, or have
    only the solver's solutions (SymPy). Other numbers must come from the solver's work. The last value given
    to each unknown must be the solver's.
  - A failing explanation is left out, and the steps are shown alone.
- **Payload.** The `answer_kind` values are `generative_verified`, `extractive`, `deterministic_math` and
  `unsupported`. The answer also carries `explanation` (maths), `suggested_questions` (only those that fit the
  cited passages) and `Usage.provider = "local"`. All of these are re-checked on replay
  (`reference.verify_extras` calls `verify_generated`). The OpenAPI snapshot is regenerated.
- No answer cache: not needed yet.
- The model's visualization choice is measured in the bench but not wired. D's deterministic `for_concept`
  and `for_math` own the parameters.

## Tests

`services/api/tests/test_generative_teacher.py` uses a fake model and a fake NLI. It covers:

- dropping unsupported sentences, and a replay through `verify_answer`;
- the mostly-unsupported and contradiction fallbacks;
- the rule veto on numbers;
- bad cites and malformed replies;
- the model down and the time budget;
- language;
- rights, where nothing is sent without a learner copy;
- prompt injection inside a passage;
- maths: a wrong result rejected, a new number rejected, a derived step kept, the mistake case;
- the client (loopback only, think false, no tools, length cut);
- the verifier cache;
- tutor `answer_turn` wiring for the concept, mode and maths paths, plus the replay of a forged explanation;
- a stray not-found flag.

## ShikkhaAI classification

| File | Class | Reason |
|---|---|---|
| backend/app/services/llm.py | REFERENCE_ONLY | Hosted OpenAI client with retries and cost modes. Here the provider is local and loopback only. The single-client seam idea is kept. |
| backend/app/rag/agents/prompts.py | ADAPT_TO_ADHYAY | The grounding, honesty, language-matching and passages-are-data rules were adapted into `SYSTEM`. The free-form mermaid/plot visuals (unverified rendering) and the page-citation text were dropped. |
| backend/app/rag/agents/tutor.py | ADHYAY_ALREADY_BETTER | It shows LLM text unverified and treats retrieval confidence as correctness. Here every sentence is checked. |
| backend/app/rag/agents/orchestrator.py | ADHYAY_ALREADY_BETTER | It applies page offsets, sends maths to the LLM, and its cache key omits book and revision. Its "never cache a refusal" rule is noted for a later cache. |
| backend/app/rag/agents/math_agent.py | DO_NOT_USE | The LLM solves the maths with no symbolic verification. |

## Resume

- Tests: `ADHYAY_TEST_DATABASE_URL=postgresql+psycopg:///adhyay_flh_test python -m pytest services/api/tests/test_generative_teacher.py`.
  This is a private empty DB.
- Bench: `flagship-coord/heavy.sh 7000 ./scripts/eval/flagship/generative_bench.zsh qwen3.5:2b qwen3.5:9b`.
  It runs a dev API on :8305 against `adhyay_flagship`, because B uses :8304. Results go to
  `docs/v2/flagship/eval/generative-*.json` and `GENERATIVE-BENCH.md`.

## Results (14 Dec, `docs/v2/flagship/eval/GENERATIVE-BENCH.md`)

The default model is `qwen3.5:2b`. Under the current memory pressure, 9b exceeded the 45 s turn budget on 20/46 NCTB
dev turns.

- **Safety (2b).** No absent facts were shown (0/22). All 15/15 shown NCTB sentences were NLI-entailed. All 37/37
  citations verified. Abstention was correct on 6/6.
- **Coverage is the open problem.** 6/35 eligible NCTB explain turns got a verified generative answer, and the
  rest fell back to extractive. Relaxing the fallback thresholds needs a human-labelled calibration set.

## Open problems

- `adhyay_flagship` lacks migration 0022, so `/ready` reports pending. The bench waits for `database: ok`.
- The 2b Ollama runner RSS was not captured: the sampler looked for the wrong process name, now fixed. For
  reference, the 9b runner peaked at 6.2 GB.
- Mistake explanation triggers in the tutor only when B's maths router accepts the question text.
