"""F-04: how well server grading agrees with a human judgement, by answer type.

    python -m scripts.eval.f04_grading [--out FILE]

Each case is (question kind and key, a learner's typed answer, whether a teacher would accept
it). Labels are developer-written, not teacher-reviewed. The point is to measure, not to
claim: exact and numeric grading should agree almost always; short answers are graded by
normalised matching with a small typo allowance, which is NOT semantic grading, and a correct
paraphrase is expected to be marked wrong.
"""

import argparse
import json
from pathlib import Path

from services.api.practice import typed_correct


class Q:
    def __init__(self, kind, answer):
        self.kind, self.answer = kind, answer


NUM = Q("numeric", {"value": "4", "tolerance": "0", "unit": "chambers"})
PCT = Q("numeric", {"value": "25", "tolerance": "0", "unit": "%"})
FRAC = Q("numeric", {"value": "3/4", "tolerance": "0", "unit": None})
PI = Q("numeric", {"value": "3.14", "tolerance": "0.01", "unit": None})
FB = Q("fill_blank", {"accepted": ["chlorophyll", "ক্লোরোফিল"]})
FB2 = Q("fill_blank", {"accepted": ["air sacs", "air sac", "বায়ুথলি"]})
SA = Q("short_answer", {"accepted": ["condensation", "ঘনীভবন"]})
SA2 = Q("short_answer", {"accepted": ["precipitation", "বৃষ্টিপাত"]})

CASES = [
    # numeric: (question, typed, teacher accepts?)
    (NUM, "4", True), (NUM, "৪", True), (NUM, "4 chambers", True), (NUM, " 4.0 ", True),
    (NUM, "four", True), (NUM, "চারটি", True), (NUM, "5", False), (NUM, "44", False),
    (NUM, "-4", False), (NUM, "4/1", True),
    (PCT, "25%", True), (PCT, "২৫%", True), (PCT, "25 percent", True), (PCT, "0.25", False),
    (PCT, "1/4", False), (FRAC, "3/4", True), (FRAC, "0.75", True), (FRAC, "6/8", True),
    (FRAC, "৩/৪", True), (FRAC, "4/3", False), (PI, "3.14", True), (PI, "3.15", True),
    (PI, "3.2", False), (PI, "22/7", True),
    # exact (fill in the blank)
    (FB, "chlorophyll", True), (FB, " Chlorophyll. ", True), (FB, "ক্লোরোফিল", True),
    (FB, "chlorophyl", True), (FB, "chloroplast", False), (FB, "green pigment", False),
    (FB2, "air sacs", True), (FB2, "Air-sacs", True), (FB2, "alveoli", True), (FB2, "lungs", False),
    # subjective (short answer)
    (SA, "condensation", True), (SA, "Condensation", True), (SA, "condensaton", True),
    (SA, "ঘনীভবন", True), (SA, "evaporation", False), (SA, "condensing", True),
    (SA, "the vapour cools and turns into water drops", True),
    (SA, "it becomes liquid again when it cools", True), (SA, "condensation and evaporation", False),
    (SA2, "precipitation", True), (SA2, "rain falling from clouds", True), (SA2, "rainfall", True),
    (SA2, "বৃষ্টি পড়া", True), (SA2, "precip", False), (SA2, "evaporation", False),
]  # fmt: skip
TYPE = {"numeric": "numerical", "fill_blank": "exact", "short_answer": "subjective"}


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--out")
    out = {}
    misses = []
    for q, typed, human in CASES:
        got = typed_correct(q, typed)
        t = out.setdefault(
            TYPE[q.kind], {"cases": 0, "agree": 0, "false_accept": 0, "false_reject": 0}
        )
        t["cases"] += 1
        t["agree"] += got == human
        t["false_accept"] += got and not human
        t["false_reject"] += human and not got
        if got != human:
            misses.append({"type": TYPE[q.kind], "typed": typed, "teacher": human, "server": got})
    for t in out.values():
        t["agreement"] = round(t["agree"] / t["cases"], 3)
    report = {
        "labels": "developer-written, not teacher-reviewed",
        "by_type": out,
        "disagreements": misses,
    }
    print(json.dumps(report, ensure_ascii=False, indent=1))
    if args := ap.parse_args():
        if args.out:
            Path(args.out).write_text(json.dumps(report, ensure_ascii=False, indent=1))


if __name__ == "__main__":
    main()
