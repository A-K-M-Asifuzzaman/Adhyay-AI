"""R-02: draw the real-textbook passages the evaluation questions are written from.

    python -m scripts.eval.r02_sample --chunks FILE --out FILE [--seed 2026121]

One cell per class (6, 7, 8, 9-10) x subject group (science, mathematics, humanities,
language) x medium (Bangla, English version). In each cell, two passages are drawn at random
(fixed seed) from quotable chunks: OCR confidence >= 0.85, 200-900 characters, PDF page >= 8,
no quality flags, preferring passages that define something. The question writer reads only
these passages; nothing here looks at retrieval results.
"""

import argparse
import json
import random
import re

GROUP = {"science": "science", "physics": "science", "chemistry": "science", "biology": "science",
         "mathematics": "mathematics", "humanities": "humanities", "language": "language"}  # fmt: skip
DEFINES = re.compile(r"\b(?:is|are)\s+(?:called|known as)\b|\bmeans\b|বলে|বলা হয়|হলো|হল ", re.I)


def main():
    p = argparse.ArgumentParser()
    p.add_argument("--chunks", required=True)
    p.add_argument("--out", required=True)
    p.add_argument("--seed", type=int, default=2026121)
    a = p.parse_args()
    cells = {}
    with open(a.chunks) as f:
        for line in f:
            c = json.loads(line)
            group = GROUP.get(c["subject_family"])
            ok = (
                group and (c["ocr_confidence"] or 0) >= 0.85 and 200 <= len(c["text"]) <= 900
                and c["pdf_page_index"] >= 8 and not c["quality_flags"]
            )  # fmt: skip
            if ok:
                key = (c["grade"], group, c["versions"][0])
                cells.setdefault(key, []).append(c)
    rng = random.Random(a.seed)
    with open(a.out, "w") as out:
        for key in sorted(cells):
            pool = cells[key]
            preferred = [c for c in pool if DEFINES.search(c["text"])] or pool
            for c in rng.sample(preferred, min(2, len(preferred))):
                out.write(json.dumps({k: c[k] for k in ("id", "grade", "title", "versions",
                          "subject_family", "pdf_page_index", "printed_page", "source_sha256",
                          "text")}, ensure_ascii=False) + "\n")  # fmt: skip


if __name__ == "__main__":
    main()
