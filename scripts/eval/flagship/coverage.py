"""Layered coverage of the official NCTB books, by class × version × subject family. Each
layer is counted on its own, never folded into one percentage (docs/v2/flagship/COVERAGE.md).

    python -m scripts.eval.flagship.coverage --exercise EXERCISE.tsv \
        --out docs/v2/flagship/eval/coverage

Inputs, all committed or reproducible: eval/reconciliation.csv (catalogue, import, blocks,
Qdrant points), eval/book-probe.json (generated probes through the API), the output of
scripts/ops/exercise_coverage.py --maths-only (exercise parsing), and
E-COVERAGE-chapters.csv (practice generator per chapter).
"""

import argparse
import csv
import json
from collections import defaultdict
from pathlib import Path

E = Path("docs/v2/flagship/eval")
LAYERS = ["catalogued", "imported", "readable", "indexed", "retrieval_verified",
          "answer_verified", "exercise_solving", "practice_enabled"]  # fmt: skip


def layers(exercise_tsv: str) -> list[dict]:
    rows = list(csv.DictReader(open(E / "reconciliation.csv")))
    probes = defaultdict(list)
    for r in json.loads((E / "book-probe.json").read_text())["items"]:
        probes[r["book_id"]].append(r)
    ex = {}
    for line in open(exercise_tsv):
        f = line.rstrip("\n").split("\t")
        if len(f) == 10 and f[0].startswith("nctb-"):
            ex[f[0]] = int(f[9])  # maths subquestions the engine parses
    practice = defaultdict(int)
    for r in csv.DictReader(open("docs/v2/flagship/E-COVERAGE-chapters.csv")):
        practice[r["revision_id"]] += int(r["mcq"]) + int(r["fill_blank"])
    out = []
    for r in rows:
        p = probes.get(r["book_id"], [])
        half = max(2, (len(p) + 1) // 2)  # at least two, and at least half, of its probes
        found = sum((x.get("gold_rank") or 99) <= 5 for x in p)
        verified = sum(x.get("answer_status") in ("grounded", "partial") and (x.get("gold_rank") or 99) <= 5
                       and x.get("verified") == x.get("citations") for x in p)  # fmt: skip
        rid = r.get("revision_id") or ""
        maths = r["subject_family"] == "mathematics"
        d = {
            "book_id": r["book_id"], "grade": r["grade"], "versions": r["versions"],
            "subject_family": r["subject_family"], "title": r["title"],
            "catalogued": True,
            "imported": bool(rid),
            "readable": int(r["quotable_blocks"] or 0) > 0,
            "indexed": int(r["qdrant_points"] or 0) > 0 and r["qdrant_points"] == r["quotable_blocks"],
            "probes": len(p), "probe_gold_cited": found, "probe_answer_verified": verified,
            "retrieval_verified": len(p) >= 2 and found >= half,
            "answer_verified": len(p) >= 2 and verified >= half,
            "exercise_solving": (ex.get(rid, 0) > 0) if maths else None,
            "exercise_subquestions_parsed": ex.get(rid) if maths else None,
            "practice_enabled": practice.get(rid, 0) > 0,
            "practice_items": practice.get(rid, 0),
        }  # fmt: skip
        out.append(d)
    return out


def table(books, key):
    groups = defaultdict(lambda: defaultdict(int))
    for b in books:
        for v in b["versions"].split("+"):
            g = groups[key(b, v)]
            g["n"] += 1
            for layer in LAYERS:
                g[layer] += bool(b[layer])
            g["maths"] += b["exercise_solving"] is not None
    head = "| " + " | ".join(["Group", *LAYERS]) + " |"
    lines = [head, "|" + "---|" * (len(LAYERS) + 1)]
    for k in sorted(groups):
        g = groups[k]
        cells = [f"{g[layer]}" if layer != "exercise_solving" else
                 (f"{g[layer]}/{g['maths']} maths" if g["maths"] else "n/a") for layer in LAYERS]  # fmt: skip
        lines.append(f"| {' · '.join(k)} | " + " | ".join(cells) + " |")
    return "\n".join(lines)


def main():
    p = argparse.ArgumentParser()
    p.add_argument("--exercise", required=True)
    p.add_argument("--out", required=True)
    a = p.parse_args()
    books = layers(a.exercise)
    out = Path(a.out)
    with out.with_suffix(".csv").open("w", newline="") as f:
        w = csv.DictWriter(f, list(books[0]))
        w.writeheader()
        w.writerows(books)
    totals = {layer: sum(bool(b[layer]) for b in books) for layer in LAYERS}
    totals["maths_books"] = sum(b["exercise_solving"] is not None for b in books)
    md = ["Unique books (a file shared by both versions counts once):", "",
          json.dumps(totals), "", "### By class × version", "",
          table(books, lambda b, v: (b["grade"], v)), "",
          "### By class × version × subject family", "",
          table(books, lambda b, v: (b["grade"], v, b["subject_family"]))]  # fmt: skip
    out.with_suffix(".md").write_text("\n".join(md) + "\n")
    print(json.dumps(totals))


if __name__ == "__main__":
    main()
