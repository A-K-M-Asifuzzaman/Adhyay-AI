"""Development scoreboard for the claim verifier (QA-01-R4). NOT an evaluation: every set here
has been used for design. usage: PYTHONPATH=. python scripts/eval/dev_suite.py [--errors SET]"""

import json
import sys
from pathlib import Path

from services.api.grounding import supported_by

DIR = Path("services/api/tests/fixtures/claim_support")
SETS = ["dev.jsonl", "heldout.jsonl", "r2_independent.jsonl", "r3_consumed.jsonl", "r4_dev.jsonl"]
show = sys.argv[sys.argv.index("--errors") + 1] if "--errors" in sys.argv else None
for name in SETS:
    rows = [json.loads(line) for line in (DIR / name).read_text().splitlines()]
    acc = {k: [0, 0] for k in ("supported", "contradicted", "insufficient")}
    for r in rows:
        ok = supported_by(r["claim"], r["evidence"])
        acc[r["label"]][0] += ok
        acc[r["label"]][1] += 1
        if show == name and ok != (r["label"] == "supported"):
            print(f"   ! {r['id']} {r['label'][:5]} {r['lang']:8s} {r['claim'][:80]}")
    print(f"{name:22s}", "  ".join(f"{k[:5]} acc {a}/{n}" for k, (a, n) in acc.items()))
