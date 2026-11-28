"""Write a blind human-label review packet for the self-authored Banglish evaluation sets.

    python -m services.ingestion.review_packet [--out DIR]

The packet shows each question with its expected passage (or "should refuse") and empty
columns for an instructor's judgement. It deliberately contains no system output, so the
reviewer labels relevance and expected answers independently of how Adhyay scored.
"""

import argparse
import csv
import json
from pathlib import Path

from services.ingestion.demo_books import pages_for

ROOT = Path(__file__).parents[2]
EVAL = ROOT / "services/ingestion/eval"
SETS = [
    ("phase-b3-r2/held-out.json", "B3-R2 final"),
    ("phase-b3c/held-out.json", "B3 remediation held-out"),
    ("phase-b3c/development.json", "B3 remediation development"),
]
OUT = ROOT / "docs/rag/phase-b3-r2"


def passages() -> dict[str, str]:
    out = {p["topic"] + "-bn": p["text"] for p in pages_for("bn")}
    pack = EVAL / "phase-b3c/passages.json"
    out |= {p["id"]: p["text"] for p in json.loads(pack.read_text())}
    return out


def main(argv=None) -> None:
    p = argparse.ArgumentParser(prog="services.ingestion.review_packet")
    p.add_argument("--out", type=Path, default=OUT)
    a = p.parse_args(argv)
    a.out.mkdir(parents=True, exist_ok=True)
    text = passages()
    rows = []
    for path, label in SETS:
        for q in json.loads((EVAL / path).read_text()):
            gold = q["gold"]
            rows.append(
                {
                    "set": label,
                    "id": q["id"],
                    "question": q["q"],
                    "scope": q["scope"],
                    "kind": q["kind"],
                    "expected": "should refuse (not answerable from the book scope)"
                    if not gold
                    else f"answer from passage {gold}",
                    "expected_passage": text.get(gold, "").replace("\n\n", " — ") if gold else "",
                    "reviewer_question_is_realistic (Y/N)": "",
                    "reviewer_expected_label_correct (Y/N)": "",
                    "reviewer_notes": "",
                }
            )
    with (a.out / "teacher-review-questions.csv").open("w", newline="") as f:
        w = csv.DictWriter(f, fieldnames=list(rows[0]))
        w.writeheader()
        w.writerows(rows)

    index = json.loads((ROOT / "services/api/fixtures/terminology-demo.json").read_text())
    verified_en = {r["en"] for r in index["entries"] if r["status"] == "verified"}
    groups: dict[str, list] = {}
    for r in index["entries"]:
        if r["status"] == "review" and r["en"] not in verified_en and r.get("dice") == 1.0:
            groups.setdefault(r["en"], []).append(r)
    with (a.out / "teacher-review-terminology.csv").open("w", newline="") as f:
        w = csv.writer(f)
        w.writerow(
            [
                "status",
                "english",
                "bangla (or candidates)",
                "evidence",
                "confidence",
                "reason",
                "sources",
                "reviewer_correct_translation",
                "reviewer_notes",
            ]
        )
        n = 0
        for r in index["entries"]:
            if r["status"] in ("verified", "rejected"):
                topics = "; ".join(sorted({s["topic"] for s in r["sources"]}))
                w.writerow(
                    [
                        r["status"],
                        r["en"],
                        r["bn"],
                        "+".join(r["evidence"]),
                        r["confidence"],
                        r.get("reason", ""),
                        topics,
                        "",
                        "",
                    ]
                )
                n += 1
        # Unresolved English terms: the reviewer picks the right candidate, or none.
        for en, cands in sorted(groups.items()):
            if len(cands) <= 6:
                topics = "; ".join(sorted({s["topic"] for c in cands for s in c["sources"]}))
                w.writerow(
                    [
                        "review",
                        en,
                        " | ".join(c["bn"] for c in cands),
                        "statistical",
                        "",
                        cands[0]["reason"],
                        topics,
                        "",
                        "",
                    ]
                )
                n += 1
    terms = range(n)
    print(f"{len(rows)} questions, {len(terms)} terminology rows -> {a.out}")


if __name__ == "__main__":
    main()
