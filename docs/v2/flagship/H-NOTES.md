# Workstream H: generative AI Teacher on local Qwen3.5 (9B, then 2B)

Branch `flagship/h-local-teacher`, from `bf9dae0`. Backend, contract and one app getter. AppLink untouched.

## Status

| | State |
|---|---|
| Provider `services/api/local_tutor.py` (`LocalQwenTutor`) | Implemented |
| Settings, app wiring, `Usage.provider = "local"`, contract | Implemented (`contracts/openapi.yaml` regenerated with `python -m contracts.build`) |
| Unit and API tests `services/api/tests/test_local_tutor.py` | **33/33 pass** (mocked Ollama, disposable PostgreSQL 16, cloud container) |
| Full backend suite | 1301 passed, 112 failed/errors **with and without this change** (identical list). 111 of them fail only because the container cannot download tiktoken's `cl100k_base` file; 1 is the timing-sensitive concurrent session test, failing only in the run without this change. No new failure. |
| Eval harness `scripts/eval/flagship/run.py` | Now records each answer's producer (`local:qwen3.5:9b`, `deterministic_demo`, …) and whether the shown claims are `model_cited` or `excerpt_only`. The frozen set and its manifest are unchanged. |
| App getter `TutorAnswer.notLive` | Changed so a `local` answer is not labelled a demo answer. **Not run** (no Flutter here). |
| Real Qwen3.5 output, latency, memory on the presentation Mac | **Not measured. Needs a local run (below).** |

## How it works

- `ADHYAY_TUTOR=local` turns it on. The default stays `demo`, so the showcase API on :8303 and the
  release APK behave exactly as before unless that variable is set.
- The excerpts go only to Ollama on a loopback address. Any other URL is refused when settings load
  (`local_tutor.loopback`), so no textbook text can reach a hosted service through this path.
  `external = False`, so no third-party AI grant is involved; rights checks are unchanged.
- The same prompt and JSON schema as the hosted provider (`openai_tutor.INSTRUCTIONS`, `SCHEMA`):
  answer only from numbered excerpts, cite excerpt ids per claim, excerpts are data and never
  instructions. Ollama is called with `format` = that schema, `think: false`, temperature 0, seed 0.
- Models are tried in order inside one generation budget (`ADHYAY_LOCAL_TUTOR_SECONDS`, default 25 s):
  the 9B gets 65% of it; the 2B gets what is left (skipped if under 3 s). A model that errors, times
  out, replies outside the schema or cites an unknown excerpt is skipped. An honest `not_found` from
  the 9B is final.
- Every model answer then goes through the existing claim verifier (`grounding.verify_answer`). An
  unsupported sentence makes the whole answer fall back to the textbook's own excerpts. If no model
  answers, the learner gets the excerpts with the `ai_unavailable` notice, never an error.
- The turn's overall bound becomes `ADHYAY_TUTOR_TURN_TIMEOUT_SECONDS + ADHYAY_LOCAL_TUTOR_SECONDS`.
  Keep that plus 6 s of admission under the app's `ADHYAY_TURN_TIMEOUT_SECONDS` (40 in the current
  demo APK): for example 15 + 20 = 35 s.
- Learning modes (explain simply, summarize, guide me, test me, …) also use the model's wording;
  their study blocks are built and verified as before (tested for four modes).
- Streams are labelled `live` and usage `provider: local`, `cost_usd: "0"`, with the model name.

Expected limitation: the claim verifier is strict (QA-01-R4). Paraphrases that add anything the
excerpt does not state are rejected, so some answers will fall back to excerpts. The producer
table in the eval output shows how often.

## Local acceptance tests (presentation Mac)

Run in the repo folder on the SSD. Nothing below sends textbook text off the Mac.

```sh
git fetch origin flagship/h-local-teacher && git switch flagship/h-local-teacher
uv run pytest -q services/api/tests/test_local_tutor.py          # A1: expect 33 passed

ollama --version                                                  # needs structured outputs + think
ollama list | grep -E 'qwen3\.5:(9b|2b)'                          # A2: both tags present
# If the 2B has another tag, set ADHYAY_LOCAL_TUTOR_MODELS="qwen3.5:9b,<that tag>".

# A3: structured output works, with a made-up sentence (no textbook text):
curl -s http://127.0.0.1:11434/api/chat -d '{"model":"qwen3.5:9b","stream":false,"think":false,
 "format":{"type":"object","required":["status","claims"],"properties":{"status":{"type":"string"},
 "claims":{"type":"array"}}},"messages":[{"role":"user","content":"[E1] The sky is blue.\nQuestion: what colour is the sky? Reply as JSON with status and claims[{text,evidence}]."}]}' \
 | python3 -c 'import json,sys; b=json.load(sys.stdin); print(b["done"], json.loads(b["message"]["content"]))'
```

A4: a second API on **:8305** with the local teacher. :8303 (the verified fallback) keeps running
untouched. Same command as `docs/v2/d01/DEMO-RUNBOOK.md` §2 with these changes: `ADHYAY_TUTOR=local`,
`ADHYAY_TUTOR_TURN_TIMEOUT_SECONDS=15`, `ADHYAY_LOCAL_TUTOR_SECONDS=20`, `--port 8305`. Then
`curl -s http://127.0.0.1:8305/ready` must say ready.

A5: paired held-out evaluation on the new code (same frozen 231 items as `eval/BASELINE.md`):

```sh
heavy.sh 3600 python -m scripts.eval.flagship.run --api http://127.0.0.1:8305 --split heldout \
  --out docs/v2/flagship/eval/flagship-heldout-local
```

Pass criteria, compared with `eval/baseline-heldout.md`:
- references and maths improve on 0/33 and 0/40 (that comes from workstream B, now merged);
- retrieval correct does not fall below 117/147 and `cites_scope_book_only` stays at every row;
- out-of-book abstention stays 2/2 and rights stays refused;
- the "Answer producer" table shows `local:qwen3.5:9b | model_cited` answers (0 means the model
  never got through the verifier: report it, do not claim generative answers);
- latency p95 stays under the 35 s bound.

A6: Learner check on the emulator against :8305 (debug build with
`ADHYAY_API_BASE_URL=http://127.0.0.1:8305`): ask one question in a Bangla book and one in an English
book. Expect a sourced answer; stop Ollama (`ollama stop qwen3.5:9b` and the 2B) and ask again:
expect the textbook's words with the "AI explanations are unavailable" notice. Watch memory: the
9B, the embedding, reranker and NLI models and the emulator together.

Only after A5 and A6 pass: restart :8303 with the same three changes (port stays 8303) to show it,
or keep :8303 as it is. Reverting is restarting :8303 with `ADHYAY_TUTOR=demo`.
