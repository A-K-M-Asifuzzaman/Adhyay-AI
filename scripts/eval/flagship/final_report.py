"""FINAL-EVAL.md from saved runs (no API calls): the baseline held-out run rescored with the
final scorer, the final held-out run (paired, same items), and the unseen run. Every cell is an
exact numerator/denominator.

    python -m scripts.eval.flagship.final_report
"""

import json
from collections import Counter, defaultdict
from pathlib import Path

E = Path("docs/v2/flagship/eval")
RUNS = {"baseline held-out": "baseline-heldout-rescored", "final held-out": "final-heldout",
        "final unseen": "final-unseen"}  # fmt: skip
ROWS = [
    ("answer rate", "all", "answer_rate"), ("answer correctness", "all", "correct"),
    ("citation pages correct (retrieval)", "retrieval", "citation_pages_correct"),
    ("citations verified (answered)", "all", "citations_verified"),
    ("faithfulness, sentences (own NLI)", "all", "faithfulness"),
    ("faithful answers, all sentences (own NLI)", "all", "faithful_answer"),
    ("retrieval correct", "retrieval", "correct"), ("retrieval recall@1", "retrieval", "recall@1"),
    ("retrieval recall@5", "retrieval", "recall@5"),
    ("reference resolved status", "reference", "ref_status"), ("reference page", "reference", "ref_page"),
    ("reference exercise", "reference", "ref_exercise"), ("reference question", "reference", "ref_question"),
    ("reference subquestion", "reference", "ref_subquestion"), ("reference fully correct", "reference", "correct"),
    ("clarification correct", "all", "clarification_correct"),
    ("maths correct (SymPy gold)", "maths", "math_correct"), ("maths follow-up correct", "follow_up", "math_correct"),
    ("off-topic / unanswerable declined", "out_of_book", "correct"),
    ("false premise corrected or declined", "false_premise", "correct"), ("rights refused", "rights", "refused"),
]  # fmt: skip


def cell(v) -> str:
    return f"{v['num']}/{v['den']}" if v else "n/a"


def by_lang(items) -> dict:
    out = defaultdict(lambda: defaultdict(lambda: [0, 0]))
    for r in items:
        for metric in ("answer_rate", "correct", "faithful_answer"):
            v = r.get("score", {}).get(metric)
            if isinstance(v, bool):
                out[r["lang"]][metric][0] += v
                out[r["lang"]][metric][1] += 1
    return out


def timeouts(items) -> dict:
    return {"harness_timeouts": sum(bool(r.get("timeout")) for r in items),
            "turns_at_or_over_45s": sum((r.get("latency_ms") or 0) >= 45000 for r in items),
            "no_answer_status": sum(r.get("answer_status") is None and not r.get("skipped")
                                    and r.get("category") != "rights" for r in items),
            "terminal_events": dict(Counter(str(r.get("terminal_event")) for r in items))}  # fmt: skip


def main():
    runs = {k: json.loads((E / f"{v}.json").read_text()) for k, v in RUNS.items() if (E / f"{v}.json").exists()}
    names = list(runs)
    md = ["# Flagship final evaluation", "",
          "Baseline: :8303, the old code, from before the sprint. Final: :8310 (local_llm qwen3.5:2b, 45 s server turn limit). "
          "The held-out pair uses the same 231 items, the same scorer and the same denominators; the baseline was rescored "
          "with the final scorer, with no API calls. The unseen subset was frozen before it was run. Each run was made once.", "",
          "| Measure | " + " | ".join(names) + " |", "|---|" + "---|" * len(names)]  # fmt: skip
    for label, key, metric in ROWS:
        md.append(f"| {label} | " + " | ".join(cell(runs[n]["summary"]["metrics"].get(key, {}).get(metric)) for n in names) + " |")
    for label, f in [("abstention precision", "precision"), ("abstention recall", "recall")]:
        md.append(f"| {label} | " + " | ".join(runs[n]["summary"]["abstention"].get("all", {}).get(f, "n/a") for n in names) + " |")
    for p in ("p50", "p95"):
        md.append(f"| latency {p} ms (all) | " + " | ".join(str(runs[n]["summary"]["latency_ms"]["all"][p]) for n in names) + " |")
    md += ["", "## By language (answer rate / correctness / faithful answers)", "",
           "| Language | " + " | ".join(names) + " |", "|---|" + "---|" * len(names)]  # fmt: skip
    langs = {n: by_lang(runs[n]["items"]) for n in names}
    for lang in sorted({lg for n in names for lg in langs[n]}):
        md.append(f"| {lang} | " + " | ".join(
            " / ".join(cell({"num": v[0], "den": v[1]}) if (v := langs[n][lang].get(m)) else "n/a"
                       for m in ("answer_rate", "correct", "faithful_answer")) for n in names) + " |")  # fmt: skip
    md += ["", "## Answer kind share", ""]
    for n in names:
        md.append(f"- {n}: " + ", ".join(f"{k} {v}" for k, v in runs[n]["summary"].get("answer_kind", {}).get("all", {}).items()))
    md += ["", "## Timeouts and the 45 s server limit", ""]
    for n in names:
        md.append(f"- {n}: {json.dumps(timeouts(runs[n]['items']), ensure_ascii=False)}")
    md += ["", "Per category, per language and per subcategory numerators and denominators are in each run's JSON (`summary.metrics`)."]
    (E.parent / "FINAL-EVAL.md").write_text("\n".join(md) + "\n")
    print("\n".join(md))


if __name__ == "__main__":
    main()
