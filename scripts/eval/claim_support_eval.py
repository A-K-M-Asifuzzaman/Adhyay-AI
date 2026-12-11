"""Evaluate the claim-support validator on a labelled JSONL set (QA-01-R1, M02).

usage: python scripts/eval/claim_support_eval.py <set.jsonl> [--validator new|legacy] [--errors]
Acceptance = verdict "supported". Reports acceptance per gold label, per category and per
language, a confusion matrix (gold x verdict) and mean latency."""

import collections
import json
import sys
import time

from services.api.claim_check import assess

path = sys.argv[1]
legacy = "--validator" in sys.argv and sys.argv[sys.argv.index("--validator") + 1] == "legacy"
rows = [json.loads(line) for line in open(path)]
if legacy:
    from services.api.grounding import _legacy_supported_by as old
results, t0 = [], time.perf_counter()
for r in rows:
    if legacy:
        v = "supported" if old(r["claim"], r["evidence"]) else "rejected"
        reason = ""
    else:
        a = assess(r["claim"], r["evidence"])
        v, reason = a.verdict.value, a.reason
    results.append((r, v, reason))
ms = (time.perf_counter() - t0) * 1000 / len(rows)


def acc(rs):
    return sum(v == "supported" for _, v, _ in rs)


print(f"{path}: {len(rows)} cases, {'legacy' if legacy else 'new'} validator, {ms:.2f} ms/claim")
for label in ("supported", "contradicted", "insufficient"):
    rs = [x for x in results if x[0]["label"] == label]
    print(f"  {label:13s} accepted {acc(rs)}/{len(rs)}")
by = collections.defaultdict(list)
for x in results:
    by[("category", x[0]["category"])].append(x)
    by[("lang", x[0]["lang"])].append(x)
for (kind, key), rs in sorted(by.items()):
    sup = [x for x in rs if x[0]["label"] == "supported"]
    bad = [x for x in rs if x[0]["label"] != "supported"]
    print(
        f"  {kind:8s} {key:20s} supported accepted {acc(sup)}/{len(sup)}  unsupported accepted {acc(bad)}/{len(bad)}"
    )
cm = collections.Counter((x[0]["label"], x[1]) for x in results)
verdicts = sorted({v for _, v, _ in results})
print("  confusion (gold \\ verdict):", verdicts)
for label in ("supported", "contradicted", "insufficient"):
    print(f"    {label:13s}", [cm[(label, v)] for v in verdicts])
if "--errors" in sys.argv:
    for r, v, reason in results:
        wrong = (v == "supported") != (r["label"] == "supported") or (
            v != "supported" and r["label"] != v
        )
        if wrong:
            print(f"  ! {r['id']} gold={r['label']} got={v} ({reason}) | {r['claim']}")
