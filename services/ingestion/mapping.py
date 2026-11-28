"""Chapter and page-number mapping check, per book, from the stored OCR.

    python -m services.ingestion.mapping --data DIR --out FILE

The PDF page index stays the navigation key; the printed number is a separate label. For each
book this reports how many printed numbers were read from the page itself or inferred from
neighbours, front and back matter, unnumbered pages inside the run, duplicate or skipped
numbers, roman-numbered front matter, and chapter headings found against the contents page.
A book whose headings cannot be found stays one chapter: no heading is invented. The report
holds counts, page indexes and chapter numbers only, never textbook text.
"""

import argparse
import json
import re
from collections import Counter
from pathlib import Path

from services.ingestion.importer import BN, BN_ORDINALS, EN_WORDS, chapter_number, detect_chapters
from services.ingestion.nctb import load, post_ocr, printed_pages

ROMAN = re.compile(r"^\(?(i{1,3}|iv|v|vi{1,3}|ix|x{1,2}|xi{1,3})\)?$", re.I)


def roman_marked(text: str) -> bool:
    lines = [line.strip() for line in text.splitlines() if line.strip()]
    return any(ROMAN.match(w) for line in lines[:2] + lines[-2:] for w in line.split())


CONTENTS_ENTRY = re.compile(
    r"(?:chapter|unit|lesson)\s*[-–:]?\s*(\d+|[a-z]+)\b|অধ্যায়\s*[-–:]?\s*([০-৯0-9]+)"
    r"|(\S+)\s+অধ্যায়",
    re.I,
)


def contents_numbers(texts: list[str]) -> set[int]:
    """Chapter numbers listed on contents pages (a front page naming three or more chapters,
    each entry anywhere on its line, as contents tables print them)."""
    found: set[int] = set()
    for text in texts[:30]:
        nums = set()
        for m in CONTENTS_ENTRY.finditer(text):
            word, digits, ordinal = m.groups()
            if digits:
                nums.add(int(digits.translate(BN)))
            elif ordinal in BN_ORDINALS:
                nums.add(BN_ORDINALS.index(ordinal) + 1)
            elif word and word.isdigit():
                nums.add(int(word))
            elif word and word.lower() in EN_WORDS:
                nums.add(EN_WORDS.index(word.lower()) + 1)
        if len(nums) >= 3:
            found |= nums
    return found


def book(texts: list[str]) -> dict:
    labels = printed_pages(texts)
    numbered = [i for i, (n, _) in enumerate(labels) if n is not None]
    status = Counter(s for _, s in labels if s)
    first, last = (numbered[0], numbered[-1]) if numbered else (len(texts), -1)
    seq = [(i, labels[i][0]) for i in numbered]
    gaps = [i for (_, a), (i, b) in zip(seq, seq[1:]) if b - a > 1]
    backwards = [i for (_, a), (i, b) in zip(seq, seq[1:]) if b <= a]
    dup = [n for n, k in Counter(n for _, n in seq).items() if k > 1]
    starts = detect_chapters(texts)
    detected = []
    for i, _ in starts:
        lines = [line.strip() for line in texts[i].splitlines() if line.strip()][:6]
        nums = [n for line in lines if (n := chapter_number(line, len(detected))) is not None]
        if nums:
            detected.append(nums[0])
    toc = contents_numbers(texts)
    reasons = []
    if not numbered:
        reasons.append("no_printed_numbers")
    elif status["read"] / len(numbered) < 0.5:
        reasons.append("most_numbers_inferred")
    if gaps or backwards or dup:
        reasons.append("numbering_breaks")
    if starts == [(0, "Whole book")]:
        reasons.append("no_chapter_headings")
    if detected and detected != list(range(detected[0], detected[0] + len(detected))):
        reasons.append("chapter_numbers_skip_or_repeat")
    if toc and set(detected) != toc:
        reasons.append("chapters_differ_from_contents")
    return {
        "pdf_pages": len(texts),
        "numbered_pages": len(numbered),
        "printed_read": status["read"],
        "printed_inferred": status["inferred"],
        "front_matter_pages": first,
        "back_matter_pages": len(texts) - 1 - last,
        "unnumbered_inside_run": sum(1 for i in range(first, last + 1) if labels[i][0] is None),
        "roman_front_matter_pages": sum(roman_marked(t) for t in texts[:first]),
        "first_printed": seq[0][1] if seq else None,
        "last_printed": seq[-1][1] if seq else None,
        "number_gaps_at": gaps,
        "number_backwards_at": backwards,
        "duplicate_numbers": sorted(dup),
        "chapters_detected": len(detected),
        "chapter_numbers": detected,
        "chapter_start_pages": [i for i, t in starts if t not in ("Front matter", "Whole book")],
        "contents_chapter_numbers": sorted(toc),
        "missing_vs_contents": sorted(toc - set(detected)),
        # Machine checks only: "consistent" is never "verified".
        "state": "needs_review"
        if reasons
        else "consistent_with_contents"
        if toc
        else "no_problem_found_contents_unread",
        "reasons": reasons,
    }


def report(data: Path) -> dict:
    out = {}
    for f in load(data)["files"]:
        path = data / "ocr" / f"{f['token']}.jsonl"
        if path.exists():
            texts = [post_ocr(json.loads(line)["text"]) for line in path.read_text().splitlines()]
            out[f["token"]] = {"grade": f["grade"], "title": f["title"], **book(texts)}
    states = Counter(b["state"] for b in out.values())
    reasons = Counter(r for b in out.values() for r in b["reasons"])
    pages = sum(b["pdf_pages"] for b in out.values())
    read = sum(b["printed_read"] for b in out.values())
    inferred = sum(b["printed_inferred"] for b in out.values())
    return {
        "books": len(out),
        "states": dict(states),
        "reasons": dict(reasons),
        "pdf_pages": pages,
        "printed_read": read,
        "printed_inferred": inferred,
        "unlabelled": pages - read - inferred,
        "human_verified_books": 0,
        "per_book": out,
    }


def main(argv=None) -> None:
    p = argparse.ArgumentParser(prog="services.ingestion.mapping")
    p.add_argument("--data", type=Path, required=True)
    p.add_argument("--out", type=Path, required=True)
    a = p.parse_args(argv)
    r = report(a.data)
    a.out.write_text(json.dumps(r, ensure_ascii=False, indent=1) + "\n")
    print(json.dumps({k: v for k, v in r.items() if k != "per_book"}, indent=1))


if __name__ == "__main__":
    main()
