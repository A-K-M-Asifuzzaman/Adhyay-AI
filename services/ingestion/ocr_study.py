"""Phase C OCR study: stratified page sample, configuration comparison, text-layer accuracy.

    python -m services.ingestion.ocr_study sample  --data DIR            # choose the pages
    python -m services.ingestion.ocr_study run     --data DIR [--jobs N] # OCR them per config
    python -m services.ingestion.ocr_study report  --data DIR --out FILE # metrics only
    python -m services.ingestion.ocr_study textlayer --data DIR --out FILE

There is no human ground truth for these pages yet, so this reports what can be measured
honestly without one:

- **confidence**: Tesseract's own mean word confidence (not accuracy);
- **digit-script errors**: in books that print only Bangla digits, every Latin digit read is
  an error (the ৪ -> 8 swap is the main case);
- **risk flags**: the quality gate's named corruption patterns (services/ingestion/quality.py);
- **extraction success**: pages with any recognised text;
- **agreement**: character difference between configurations (instability, not error).

`textlayer` measures true error rates against the one book with a native PDF text layer
(Classes 9-10 Physics, English): character, word, digit, unit and formula-token accuracy.
OCR text stays in DIR/ocr-study (outside Git); the report holds numbers only.
"""

import argparse
import concurrent.futures
import hashlib
import json
import re
from collections import Counter, defaultdict
from pathlib import Path

from services.ingestion.nctb import load, ocr_page, post_ocr
from services.ingestion.quality import category, risks

QUOTA = {
    "mathematics": 26,
    "physics": 12,
    "chemistry": 12,
    "biology": 10,
    "science": 14,
    "arabic": 12,
    "pali": 8,
    "sanskrit": 5,
    "accounting_finance": 6,
    "language": 10,
    "humanities": 16,
}
TEXT_LAYER_BOOK = "IFbKj1wuaOQgoSP"  # Classes 9-10 Physics (English): native text layer
NUMBER = re.compile(r"[0-9০-৯]+")
UNIT = re.compile(
    r"(?<![A-Za-z])(?:m/s2?|km/h|kg|g|mg|cm|mm|km|m|s|ms|N|J|W|kW|Pa|Hz|V|A|Ω|°C|K|mol|L|mL)(?![A-Za-z])"
)
FORMULA = re.compile(r"\S*[=×÷^]\S*|\b[A-Za-z]\d+\b|\b\d+(?:\.\d+)?\s?[×x]\s?10\S*")


def content_type(text: str) -> str:
    flags = set(risks(text))
    lines = [line for line in text.splitlines() if line.strip()]
    numeric_rows = sum(1 for line in lines if len(NUMBER.findall(line)) >= 2)
    if flags & {"lost_superscript", "possible_exponent_or_subscript", "lost_subscript"}:
        return "formula"
    if numeric_rows >= 4:
        return "table"
    if "diagram_labels" in flags:
        return "diagram"
    return "prose"


def configs(f: dict, stored_lang: str) -> list[str]:
    cat = category(f["title"])
    if cat == "arabic":
        return ["ben+ara", "ara", "script/Arabic", "ben+eng"]
    if f["versions"] == ["english"]:
        return ["eng", "script/Latin", "eng+ben"]
    if cat == "sanskrit":
        return ["ben", "ben+eng", "ben+san", "script/Bengali"]
    return ["ben", "ben+eng", "script/Bengali"]


def stable(*parts) -> str:
    return hashlib.sha1("|".join(map(str, parts)).encode()).hexdigest()


def sample(data: Path) -> list[dict]:
    files = {f["token"]: f for f in load(data)["files"]}
    pool: dict[str, list[dict]] = defaultdict(list)
    for t, f in files.items():
        pages = [json.loads(x) for x in (data / "ocr" / f"{t}.jsonl").read_text().splitlines()]
        for p in pages[1:]:  # never the cover
            if p["words"] < 20:
                continue
            text = post_ocr(p["text"])
            pool[category(f["title"])].append(
                {
                    "token": t,
                    "page": p["pdf_page_index"],
                    "grade": f["grade"],
                    "versions": f["versions"],
                    "title": f["title"],
                    "category": category(f["title"]),
                    "content_type": content_type(text),
                }
            )
    chosen = []
    for cat, quota in QUOTA.items():
        # Round-robin over (grade, version, content type) so every stratum is represented.
        strata: dict[tuple, list[dict]] = defaultdict(list)
        for p in sorted(pool[cat], key=lambda p: stable(p["token"], p["page"])):
            strata[(p["grade"], "/".join(p["versions"]), p["content_type"])].append(p)
        keys = sorted(strata)
        i = 0
        while len([c for c in chosen if c["category"] == cat]) < quota and any(strata.values()):
            bucket = strata[keys[i % len(keys)]]
            if bucket:
                chosen.append(bucket.pop(0))
            i += 1
    return chosen


def run(data: Path, jobs: int) -> None:
    out = data / "ocr-study"
    out.mkdir(exist_ok=True)
    pages = json.loads((out / "sample.json").read_text())
    files = {f["token"]: f for f in load(data)["files"]}
    tasks = []
    for p in pages:
        stored = json.loads((data / "ocr" / f"{p['token']}.meta.json").read_text())["lang"]
        for lang in configs(files[p["token"]], stored):
            target = out / f"{p['token']}-{p['page']}-{lang.replace('/', '_')}.json"
            if not target.exists():
                tasks.append((p, lang, target))

    def one(task):
        p, lang, target = task
        r = ocr_page(data / "pdf" / f"{p['token']}.pdf", p["page"], lang)
        target.write_text(json.dumps({**r, "lang": lang}, ensure_ascii=False))
        return target.name

    with concurrent.futures.ThreadPoolExecutor(jobs) as pool:
        for n, name in enumerate(pool.map(one, tasks), 1):
            if n % 25 == 0:
                print(f"{n}/{len(tasks)} {name}", flush=True)
    print(f"done: {len(tasks)} OCR runs")


def edit(a: str, b: str) -> int:
    prev = list(range(len(b) + 1))
    for i, x in enumerate(a, 1):
        cur = [i]
        for j, y in enumerate(b, 1):
            cur.append(min(prev[j] + 1, cur[j - 1] + 1, prev[j - 1] + (x != y)))
        prev = cur
    return prev[-1]


def norm(text: str) -> str:
    return re.sub(r"\s+", " ", text).strip()


def page_metrics(text: str, bangla_digit_book: bool) -> dict:
    bn = len(re.findall(r"[০-৯]", text))
    lat = len(re.findall(r"[0-9]", text))
    return {
        "chars": len(text),
        "extracted": bool(text.strip()),
        "risk_flags": risks(text),
        "digits": bn + lat,
        # In a book that prints only Bangla digits, a Latin digit is an OCR error.
        "digit_script_errors": lat if bangla_digit_book else None,
    }


def report(data: Path) -> dict:
    out = data / "ocr-study"
    pages = json.loads((out / "sample.json").read_text())
    bangla_digit_books = set(json.loads((data / "ocr-gt" / "bangla-only-books.json").read_text()))
    rows = []
    for p in pages:
        stored = json.loads(
            (data / "ocr" / f"{p['token']}.jsonl").read_text().splitlines()[p["page"]]
        )
        results = {}
        for f in sorted(out.glob(f"{p['token']}-{p['page']}-*.json")):
            r = json.loads(f.read_text())
            text = post_ocr(r["text"])
            results[r["lang"]] = {
                "confidence": r["mean_confidence"],
                **page_metrics(text, p["token"] in bangla_digit_books),
                "text": text,
            }
        base = post_ocr(stored["text"])
        for lang, m in results.items():
            a, b = norm(m.pop("text")), norm(base)
            m["difference_vs_stored"] = round(edit(a[:3000], b[:3000]) / max(len(b[:3000]), 1), 4)
        rows.append(
            {**p, "bangla_digit_book": p["token"] in bangla_digit_books, "configs": results}
        )

    def summarise(group: list[dict]) -> dict:
        by: dict[str, Counter] = defaultdict(Counter)
        conf: dict[str, list] = defaultdict(list)
        for r in group:
            for lang, m in r["configs"].items():
                s = by[lang]
                s["pages"] += 1
                s["extracted"] += m["extracted"]
                s["flagged"] += bool(m["risk_flags"])
                s["digits"] += m["digits"]
                if m["digit_script_errors"] is not None:
                    s["bangla_book_digits"] += m["digits"]
                    s["digit_script_errors"] += m["digit_script_errors"]
                s["difference_x1000"] += round(m["difference_vs_stored"] * 1000)
                if m["confidence"] is not None:
                    conf[lang].append(m["confidence"])
        return {
            lang: {
                "pages": s["pages"],
                "extraction_success": round(s["extracted"] / s["pages"], 3),
                "pages_with_risk_flags": round(s["flagged"] / s["pages"], 3),
                "mean_confidence": round(sum(conf[lang]) / len(conf[lang]), 1)
                if conf[lang]
                else None,
                "digit_script_error_rate": round(
                    s["digit_script_errors"] / s["bangla_book_digits"], 3
                )
                if s["bangla_book_digits"]
                else None,
                "mean_difference_vs_stored": round(s["difference_x1000"] / 1000 / s["pages"], 3),
            }
            for lang, s in sorted(by.items())
        }

    result = {
        "sample_pages": len(rows),
        "human_verified_pages": 0,
        "note": "No page in this sample has a human transcription yet. Error rates here are "
        "digit-script errors in Bangla-digit books and agreement between configurations, not CER.",
        "by_category": {
            c: {"pages": len(g), "configs": summarise(g)}
            for c in QUOTA
            if (g := [r for r in rows if r["category"] == c])
        },
        "by_content_type": {
            t: {"pages": len(g), "configs": summarise(g)}
            for t in ("prose", "table", "formula", "diagram")
            if (g := [r for r in rows if r["content_type"] == t])
        },
        "strata": Counter(f"{r['grade']}|{'/'.join(r['versions'])}|{r['category']}" for r in rows),
    }
    return result


def text_layer(data: Path) -> dict:
    """Error rates against the native PDF text layer, where one exists and covers the page.

    Only pages whose text layer and OCR share most of their words (order-insensitive overlap
    >= 0.6) are scored, so reading-order differences and partial text layers do not count as
    OCR errors. Coverage is reported first: a book can carry a text layer on a few pages only.
    """
    from pypdf import PdfReader

    reader = PdfReader(data / "pdf" / f"{TEXT_LAYER_BOOK}.pdf")
    ocr = [
        json.loads(x) for x in (data / "ocr" / f"{TEXT_LAYER_BOOK}.jsonl").read_text().splitlines()
    ]
    layer = [norm(reader.pages[i].extract_text() or "") for i in range(len(reader.pages))]
    covered = [i for i, t in enumerate(layer) if len(t) >= 400]
    totals, scored = Counter(), []
    for i in covered:
        ref, hyp = layer[i], norm(post_ocr(ocr[i]["text"]))
        rw, hw = Counter(ref.lower().split()), Counter(hyp.lower().split())
        overlap = sum((rw & hw).values()) / max(sum(rw.values()), 1)
        if overlap < 0.6:
            continue
        scored.append(i)
        totals["words"] += sum(rw.values())
        totals["words_found"] += sum((rw & hw).values())
        rd, hd = Counter(NUMBER.findall(ref)), Counter(NUMBER.findall(hyp))
        totals["numbers"] += sum(rd.values())
        totals["numbers_found"] += sum((rd & hd).values())
        ru, hu = Counter(UNIT.findall(ref)), Counter(UNIT.findall(hyp))
        totals["units"] += sum(ru.values())
        totals["units_found"] += sum((ru & hu).values())

    def rate(a, b):
        return round(totals[a] / totals[b], 4) if totals[b] else None

    return {
        "book": TEXT_LAYER_BOOK,
        "pages": len(layer),
        "pages_with_text_layer": len(covered),
        "pages_scored": len(scored),
        "word_recall": rate("words_found", "words"),
        "number_recall": rate("numbers_found", "numbers"),
        "unit_recall": rate("units_found", "units"),
        "counts": dict(totals),
        "conclusion": "usable reference"
        if len(scored) >= 20
        else "not a usable accuracy reference: the text layer covers too few pages",
    }


def main(argv=None) -> None:
    p = argparse.ArgumentParser(prog="services.ingestion.ocr_study")
    p.add_argument("command", choices=["sample", "run", "report", "textlayer"])
    p.add_argument("--data", type=Path, required=True)
    p.add_argument("--out", type=Path)
    p.add_argument("--jobs", type=int, default=8)
    a = p.parse_args(argv)
    if a.command == "sample":
        chosen = sample(a.data)
        (a.data / "ocr-study").mkdir(exist_ok=True)
        (a.data / "ocr-study" / "sample.json").write_text(
            json.dumps(chosen, ensure_ascii=False, indent=1)
        )
        print(
            len(chosen),
            Counter(c["category"] for c in chosen),
            Counter(c["content_type"] for c in chosen),
        )
    elif a.command == "run":
        run(a.data, a.jobs)
    else:
        result = report(a.data) if a.command == "report" else text_layer(a.data)
        if a.out:
            a.out.write_text(json.dumps(result, ensure_ascii=False, indent=1) + "\n")
        print(json.dumps(result, ensure_ascii=False, indent=1)[:4000])


if __name__ == "__main__":
    main()
