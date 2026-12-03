"""Collect local-model claim judgments for a labelled JSONL set (QA-01-R3 design work).

usage: PYTHONPATH=. python scripts/eval/judge_cache.py <model> <out.json> <set.jsonl>...
Calls only the local Ollama server on 127.0.0.1. Results are cached by (model, claim, evidence)
so policies can be compared without re-running the model."""

import json
import os
import sys
import time

from scripts.eval.semantic_judge import LocalVerifier

model, out, *sets = sys.argv[1:]
cache = json.load(open(out)) if os.path.exists(out) else {}
v = LocalVerifier(model=model, timeout=120)
for path in sets:
    for line in open(path):
        r = json.loads(line)
        key = json.dumps([model, r["claim"], r["evidence"]], ensure_ascii=False)
        if key in cache:
            continue
        t = time.perf_counter()
        verdict = v.judge(r["claim"], r["evidence"])
        cache[key] = {
            "verdict": verdict.value if verdict else None,
            "ms": round((time.perf_counter() - t) * 1000),
        }
    json.dump(cache, open(out, "w"), ensure_ascii=False, indent=0)
    print(path, "done", flush=True)
