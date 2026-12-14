"""Layered coverage of the official NCTB books, by class × version × subject family. Each
layer is counted on its own, never folded into one percentage (docs/v2/flagship/COVERAGE.md).

    python -m scripts.eval.flagship.coverage --exercise EXERCISE.tsv \
        --out docs/v2/flagship/eval/coverage

Inputs, all committed or reproducible: eval/reconciliation.csv (catalogue, import, blocks,
Qdrant points), eval/book-probe.json (generated probes through the API), the output of
scripts/ops/exercise_coverage.py --maths-only (exercise parsing), and
E-COVERAGE-chapters.csv (practice generator per chapter, candidates only: generated NCTB
practice is off by default), eval/exercise-probe.json (the exercise router per maths book)
and, read-only, the practice questions served with default settings.
"""

import argparse
import csv
import json
from collections import defaultdict
from pathlib import Path

E = Path("docs/v2/flagship/eval")
LAYERS = ["catalogued", "imported", "readable", "indexed", "retrieval_verified",
          "answer_verified", "exercise_located", "exercise_solved_cited", "exercise_solved_provisional",
          "practice_candidates_generated", "practice_learner_available"]  # fmt: skip
MATHS_ONLY = ("exercise_located", "exercise_solved_cited", "exercise_solved_provisional")


def served_practice(database_url: str) -> dict:
    """Stored questions a learner is served with default settings (ADHYAY_GENERATED_PRACTICE
    off, so nothing is generated on demand for an official book): shared, learner-ready, and
    the revision's practice shown now. Read-only."""
    from sqlalchemy import func, select

    from services.api.db import make_sessions
    from services.api.practice import LEARNER_READY, QuestionRow, practice_shown
    from services.api.sources import RevisionRow

    with make_sessions(database_url)() as db:
        rows = db.execute(select(QuestionRow.revision_id, func.count())
                          .where(QuestionRow.owner_uid.is_(None), QuestionRow.review_status.in_(LEARNER_READY))
                          .group_by(QuestionRow.revision_id)).all()  # fmt: skip
        out = {rid: n for rid, n in rows if practice_shown(db.get(RevisionRow, rid))}
        db.rollback()
    return out


def layers(exercise_tsv: str, served: dict) -> list[dict]:
    rows = list(csv.DictReader(open(E / "reconciliation.csv")))
    probes = defaultdict(list)
    for r in json.loads((E / "book-probe.json").read_text())["items"]:
        probes[r["book_id"]].append(r)
    # Re-probe of the 8 shared English books after their medium was corrected: replaces theirs.
    redo = defaultdict(list)
    for r in json.loads((E / "book-probe-medium8.json").read_text())["items"]:
        redo[r["book_id"]].append(r)
    probes |= redo
    ex = {}
    for line in open(exercise_tsv):
        f = line.rstrip("\n").split("\t")
        if len(f) == 10 and f[0].startswith("nctb-"):
            ex[f[0]] = int(f[9])  # maths subquestions the engine parses
    ex_probe = json.loads((E / "exercise-probe.json").read_text())["books"]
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
            "exercise_subquestions_parsed": ex.get(rid) if maths else None,
            **{k: (final(ex_probe.get(rid, {}), *outs) > 0) if maths else None for k, outs in (
                ("exercise_located", ("solved_cited", "solved_unchecked", "provisional", "type_it")),
                ("exercise_solved_cited", ("solved_cited",)),
                ("exercise_solved_provisional", ("provisional",)))},
            "practice_candidates_generated": practice.get(rid, 0) > 0,
            "practice_candidate_items": practice.get(rid, 0),
            "practice_learner_available": served.get(rid, 0) > 0,
            "practice_learner_items": served.get(rid, 0),
        }  # fmt: skip
        out.append(d)
    return out


def final(book: dict, *outcomes) -> int:
    """Asked items of this book whose outcome, after the learner picks the page, is one of these."""
    return sum(book.get(f"{lv}:final:{o}", 0) for lv in ("question", "sub") for o in outcomes)


def table(books, key):
    groups = defaultdict(lambda: defaultdict(int))
    for b in books:
        for v in b["versions"].split("+"):
            g = groups[key(b, v)]
            g["n"] += 1
            for layer in LAYERS:
                g[layer] += bool(b[layer])
            g["maths"] += b["exercise_located"] is not None
    head = "| " + " | ".join(["Group", *LAYERS]) + " |"
    lines = [head, "|" + "---|" * (len(LAYERS) + 1)]
    for k in sorted(groups):
        g = groups[k]
        cells = [f"{g[layer]}" if layer not in MATHS_ONLY else
                 (f"{g[layer]}/{g['maths']} maths" if g["maths"] else "n/a") for layer in LAYERS]  # fmt: skip
        lines.append(f"| {' · '.join(k)} | " + " | ".join(cells) + " |")
    return "\n".join(lines)


def main():
    p = argparse.ArgumentParser()
    p.add_argument("--exercise", required=True)
    p.add_argument("--out", required=True)
    p.add_argument("--database-url", default="postgresql+psycopg:///adhyay_flagship")
    a = p.parse_args()
    served = served_practice(a.database_url)
    books = layers(a.exercise, served)
    out = Path(a.out)
    with out.with_suffix(".csv").open("w", newline="") as f:
        w = csv.DictWriter(f, list(books[0]))
        w.writeheader()
        w.writerows(books)
    totals = {layer: sum(bool(b[layer]) for b in books) for layer in LAYERS}
    totals["maths_books"] = sum(b["exercise_located"] is not None for b in books)
    totals["practice_learner_available_all_revisions"] = len(served)  # incl. the demo book
    md = ["Unique books (a file shared by both versions counts once):", "",
          json.dumps(totals), "", "### By class × version", "",
          table(books, lambda b, v: (b["grade"], v)), "",
          "### By class × version × subject family", "",
          table(books, lambda b, v: (b["grade"], v, b["subject_family"]))]  # fmt: skip
    out.with_suffix(".md").write_text("\n".join(md) + "\n")
    print(json.dumps(totals))


if __name__ == "__main__":
    main()
