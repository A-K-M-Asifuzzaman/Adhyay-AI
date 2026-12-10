"""N-01 full-scale fixture: a generated corpus with the NCTB corpus's *shape* and none of its text.

    python -m scripts.n01_scale_fixture --registry docs/v2/nctb/nctb-corpus-registry-2026.json \
        --coverage docs/v2/nctb-coverage-2026.json [--lengths-from CHUNKS] --out FILE

- **Gold:** the 58 self-authored demonstration pages (29 topics, English and Bangla), the
  books the F-02 question sets are labelled against. They are the only meaningful text.
- **Restricted copy:** the same 58 pages again under another file identity. Indexed, never
  permitted at query time: if the serving filter leaked, these would rank as high as the gold.
- **Generated distractors:** one fixture book per NCTB file (162), with that file's class,
  subject family and OCR language, and exactly as many chunks as it has machine-eligible ones
  (65,532 in all), each as long as the real chunk it stands for. The text is seeded random
  sentences from a small curriculum word list. It contains no NCTB text.

`--lengths-from` reads only the character count of each eligible chunk (a number), never its
text; without it, lengths are drawn from a fixed distribution.
"""

import argparse
import hashlib
import json
import random
from pathlib import Path

from services.ingestion.demo_books import BOOK, pages_for

EN = """water light energy plant animal soil river rain cloud heat sound force motion cell leaf
root seed food air map country history war culture village city farmer trade market price
number fraction area angle triangle circle equation graph table value government citizen
right duty law vote family health disease medicine computer data network internet program
language poem story letter word sentence grammar music colour drawing religion prayer
festival season climate forest ocean mountain desert island population factory machine
electric magnet metal acid salt sugar oxygen carbon blood heart bone muscle teacher school
book lesson exam knowledge""".split()
BN = """পানি আলো শক্তি উদ্ভিদ প্রাণী মাটি নদী বৃষ্টি মেঘ তাপ শব্দ বল গতি কোষ পাতা মূল বীজ খাদ্য
বায়ু মানচিত্র দেশ ইতিহাস যুদ্ধ সংস্কৃতি গ্রাম শহর কৃষক বাণিজ্য বাজার দাম সংখ্যা ভগ্নাংশ ক্ষেত্রফল
কোণ ত্রিভুজ বৃত্ত সমীকরণ লেখচিত্র সারণি মান সরকার নাগরিক অধিকার কর্তব্য আইন ভোট পরিবার স্বাস্থ্য
রোগ ওষুধ কম্পিউটার তথ্য নেটওয়ার্ক ইন্টারনেট ভাষা কবিতা গল্প চিঠি বাক্য ব্যাকরণ সংগীত রং ছবি ধর্ম
প্রার্থনা উৎসব ঋতু জলবায়ু বন সমুদ্র পাহাড় মরুভূমি দ্বীপ জনসংখ্যা কারখানা যন্ত্র বিদ্যুৎ চুম্বক ধাতু
এসিড লবণ চিনি অক্সিজেন কার্বন রক্ত হৃৎপিণ্ড হাড় পেশি শিক্ষক বিদ্যালয় বই পাঠ পরীক্ষা জ্ঞান""".split()
EN_LINK = "is of the and in with from for about by makes shows has uses gives needs".split()
BN_LINK = "ও এবং থেকে দিয়ে জন্য হয় করে দেয় থাকে বলে নিয়ে আছে হলো".split()


def sha(label: str) -> str:
    return hashlib.sha256(f"n01-fixture:{label}".encode()).hexdigest()


def sentence(rng: random.Random, bangla: bool) -> str:
    words, link = (BN, BN_LINK) if bangla else (EN, EN_LINK)
    n = rng.randint(5, 12)
    out = [rng.choice(words) if i % 3 != 1 else rng.choice(link) for i in range(n)]
    text = " ".join(out)
    return (text + "।") if bangla else (text[0].upper() + text[1:] + ".")


def generated(rng: random.Random, bangla: bool, length: int) -> str:
    parts, size = [], 0
    while size < length:
        s = sentence(rng, bangla)
        parts.append(s)
        size += len(s) + 1
    return " ".join(parts)


def base(cid, token, text, **kw) -> dict:
    return {"id": cid, "text": text, "token": token, "edition": "n01-fixture",
            "verified_eligible": True, "quality_flags": [], "tokens": len(text.split()),
            "source_kind": "synthetic_fixture", "printed_page_status": "read"} | kw  # fmt: skip


def gold() -> list[dict]:
    out = []
    for lang in ("en", "bn"):
        book, version, title = BOOK[lang]
        for p in pages_for(lang):
            n = p["index"] + 1
            common = dict(grade="6", title=title, pdf_page_index=p["index"], printed_page=n,
                          versions=[version], chapter=p["chapter"], section=p["topic"],
                          subject_family="mathematics" if p["chapter"] == "maths" else "science")  # fmt: skip
            out.append(base(f"{book}-p{n}-c0", book, p["text"], source_sha256=sha(book), **common))
            copy = f"fixture-restricted-copy-{lang}"
            out.append(base(f"{copy}-p{n}-c0", copy, p["text"], source_sha256=sha(copy), **common))
    return out


def main(argv=None) -> None:
    p = argparse.ArgumentParser()
    p.add_argument("--registry", type=Path, required=True)
    p.add_argument("--coverage", type=Path, required=True)
    p.add_argument("--lengths-from", type=Path)
    p.add_argument("--out", type=Path, required=True)
    a = p.parse_args(argv)
    registry = json.loads(a.registry.read_text())["books"]
    family = {f["token"]: f["subject_family"] for f in json.loads(a.coverage.read_text())["files"]}
    lengths: dict[str, list[int]] = {}
    if a.lengths_from:
        with a.lengths_from.open() as f:
            for line in f:
                c = json.loads(line)
                if str(c.get("verified_eligible")) == "True":
                    lengths.setdefault(c["token"], []).append(len(c["text"]))
    rng = random.Random(20261210)
    rows = gold()
    for i, b in enumerate(registry):
        token = f"fixture-book-{i:03d}"
        bangla = b["ocr"]["lang"] != "eng"
        sizes = lengths.get(b["token"]) or [
            min(2200, int(rng.lognormvariate(5.8, 0.45))) for _ in range(b["chunks"].get("eligible", 0))
        ]  # fmt: skip
        for k, size in enumerate(sizes):
            rows.append(base(
                f"{token}-c{k}", token, generated(rng, bangla, size), source_sha256=sha(token),
                grade=b["grade"], title=f"Generated fixture {i:03d}", pdf_page_index=k // 4,
                printed_page=k // 4 + 1, versions=b["versions"], chapter=None, section=None,
                subject_family=family[b["token"]],
            ))  # fmt: skip
    a.out.write_text("".join(json.dumps(r, ensure_ascii=False) + "\n" for r in rows))
    kinds = {"gold": 58, "restricted_copy": 58, "generated": len(rows) - 116}
    print(json.dumps({"rows": len(rows), **kinds}))


if __name__ == "__main__":
    main()
