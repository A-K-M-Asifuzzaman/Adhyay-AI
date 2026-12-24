# S01: one question embedding, device setting and fallback logging

Four backend changes made for the December 2026 showcase. No app, contract, threshold or migration change.

| Change | Where |
|---|---|
| A question is embedded once when both the shared index and the fallback index are searched | `corpus_retrieval.py`, `multilingual_index.py` |
| `ADHYAY_LOCAL_EMBEDDING_DEVICE` chooses `cpu`, `mps` or `auto` | `settings.py`, `app.py`, `multilingual_index.py` |
| When a generated answer falls back to the textbook's words, the log records a reason code, counts and the time | `generative_teacher.py` |
| Reading a page no longer shortens the time the AI Teacher's model stays loaded, also when that model is the default one | `vision_exercise.py` |

## What the embedding change does and does not do

It removes one of two identical embedding calls when a question searches books in both indexes. Tests count the calls for mixed, all-shared and all-fallback scopes and compare order and scores. A supplied vector with the wrong size, a non-finite value or a different embedding identity is refused.

**It does not make any current book faster.** Every indexed passage of the official books is in the shared index, and the demonstration books use only the fallback index, so no current question takes the path that was slow. Do not describe this as a general speed improvement.

No reliable speed figures exist for this branch. The timings taken during the showcase came from one computer that was short of memory. The differences between old and new code were judged to be noise at the time: some questions were faster, others slower. A claim about speed needs a new measurement on a machine with free memory, with old and new code run in turn.

## Embedding device

- `cpu` is the default and the only setting supported for serving.
- `mps` (Apple GPU) is experimental. It has not been tested under concurrent requests. It refuses to start on a machine without an Apple GPU.
- `auto` takes `mps` when it is available and `cpu` otherwise.
- The device is chosen at start-up. To recover from a GPU error, restart with `cpu`.

## Fallback log

Reason codes are `verification`, `timeout`, `model_unavailable`, `bad_reply` and `model_not_found`. The log never contains the question, a passage or the answer.

## Limits seen during the showcase

- Several answers were the textbook's own words, because the generated explanation did not pass verification. That is the intended behaviour.
- A question over a whole official chapter could pass the turn limit and end in a retryable 504, with both the old and the new code.
- The claim checker accepted 1 of 14 false statements in its self-authored test set, as before. Verification reduces wrong statements and does not exclude them.
