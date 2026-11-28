"""Human reference transcriptions: the sample plan, blank sheets, agreement checks and scoring.

    python -m services.ingestion.groundtruth plan   --sample FILE --out PLAN.json
    python -m services.ingestion.groundtruth sheets --plan PLAN.json --out DIR
    python -m services.ingestion.groundtruth check  --plan PLAN.json --sheets DIR
    python -m services.ingestion.groundtruth score  --plan PLAN.json --sheets DIR --data DIR \
        --database-url URL

`plan` picks 100 pages from an existing sample's metadata (book, class, version, subject,
content type), stratified by subject; it reads no textbook text. `sheets` writes two blank
sheets per page, one for each of two people who transcribe the page independently from the
page image, without seeing the OCR. `check` validates filled sheets and compares the pair:
two transcriptions that differ in any digit or by more than 1% of characters must be settled
by a third person in an adjudication sheet. `score` measures stored OCR against the settled
transcriptions; it reads OCR text, so it scores only pages of books with a current
local-processing grant for their exact file.

Sheets hold textbook text once filled in, so they live outside the repository. Nothing here
writes a transcription or a name: only people do.
"""

import argparse
import json
import re
from collections import Counter, defaultdict
from pathlib import Path

from services.ingestion.ocr_eval import digits, distance, normalize
from services.ingestion.quality import category

QUOTA = {
    "mathematics": 20,
    "humanities": 12,
    "science": 10,
    "language": 10,
    "physics": 8,
    "chemistry": 8,
    "biology": 8,
    "arabic": 8,
    "pali": 6,
    "accounting_finance": 6,
    "sanskrit": 4,
}
KINDS = ("prose", "formula", "table", "diagram", "mixed")
DISAGREE_CER = 0.01


def plan(sample: list[dict]) -> list[dict]:
    """100 pages: each subject's quota, spread over its (class, version, content type) strata."""
    by_cat: dict[str, dict[tuple, list[dict]]] = defaultdict(lambda: defaultdict(list))
    for p in sample:
        cat = category(p["title"])  # recomputed: titles spell some letters two ways
        by_cat[cat][(p["grade"], "/".join(p["versions"]), p["content_type"])].append(p)
    chosen = []
    for cat, quota in QUOTA.items():
        strata = by_cat[cat]
        keys, i, got = sorted(strata), 0, 0
        while got < quota and any(strata.values()):
            bucket = strata[keys[i % len(keys)]]
            if bucket:
                chosen.append(bucket.pop(0) | {"category": cat})
                got += 1
            i += 1
    return [
        {
            "id": f"R{n:03d}",
            "token": p["token"],
            "pdf_page_index": p["page"],
            "pdf_page_number": p["page"] + 1,  # as a PDF viewer numbers it
            "grade": p["grade"],
            "versions": p["versions"],
            "title": p["title"],
            "category": p["category"],
            "content_type": p["content_type"],
        }
        for n, p in enumerate(chosen, 1)
    ]


def blank(entry: dict, slot: str) -> dict:
    return {
        "id": entry["id"],
        "slot": slot,  # "a" or "b": two independent transcriptions; "adjudication": the third
        "token": entry["token"],
        "pdf_page_index": entry["pdf_page_index"],
        "transcriber": "",
        "transcribed_at": "",  # YYYY-MM-DD
        "content_type": "",  # prose | formula | table | diagram | mixed
        "text": "",
        "uncertain": [],  # exact substrings the transcriber could not read with certainty
        "notes": "",
    }


def validate(sheet: dict) -> list[str]:
    problems = []
    if not sheet.get("transcriber", "").strip():
        problems.append("no transcriber name")
    if not re.fullmatch(r"\d{4}-\d{2}-\d{2}", sheet.get("transcribed_at", "")):
        problems.append("transcribed_at is not YYYY-MM-DD")
    if sheet.get("content_type") not in KINDS:
        problems.append(f"content_type must be one of {KINDS}")
    if not sheet.get("text", "").strip():
        problems.append("empty text")
    if any(u not in sheet.get("text", "") for u in sheet.get("uncertain", [])):
        problems.append("an uncertain span is not in the text")
    return problems


def cer(a: str, b: str) -> float:
    a, b = normalize(a), normalize(b)
    return distance(a, b) / max(1, len(b))


def check(entries: list[dict], sheets: Path) -> dict:
    """Per page: missing, invalid, agreed, needs_adjudication or adjudicated."""
    out, states = {}, Counter()
    for e in entries:
        got = {}
        for slot in ("a", "b", "adjudication"):
            f = sheets / f"{e['id']}-{slot}.json"
            if f.exists():
                s = json.loads(f.read_text())
                if s.get("text") or s.get("transcriber"):
                    got[slot] = s
        problems = {slot: validate(s) for slot, s in got.items() if validate(s)}
        a, b, adj = got.get("a"), got.get("b"), got.get("adjudication")
        if problems:
            state = "invalid"
        elif not (a and b):
            state = "missing"
        elif a["transcriber"].strip().casefold() == b["transcriber"].strip().casefold():
            state, problems = "invalid", {"b": ["the same person transcribed both copies"]}
        elif digits(a["text"]) == digits(b["text"]) and cer(a["text"], b["text"]) <= DISAGREE_CER:
            state = "agreed"
        elif adj and adj["transcriber"].strip().casefold() not in {
            a["transcriber"].strip().casefold(),
            b["transcriber"].strip().casefold(),
        }:
            state = "adjudicated"
        else:
            state = "needs_adjudication"
        states[state] += 1
        out[e["id"]] = {"state": state, "problems": problems}
        if a and b:
            out[e["id"]]["agreement_cer"] = round(cer(a["text"], b["text"]), 4)
    return {"pages": len(entries), "states": dict(states), "per_page": out}


def reference(entries: list[dict], sheets: Path) -> dict[str, str]:
    """The settled text per page: the adjudication, or copy a when a and b agreed."""
    result = check(entries, sheets)["per_page"]
    out = {}
    for e in entries:
        state = result[e["id"]]["state"]
        slot = {"agreed": "a", "adjudicated": "adjudication"}.get(state)
        if slot:
            out[e["id"]] = json.loads((sheets / f"{e['id']}-{slot}.json").read_text())["text"]
    return out


def score(entries: list[dict], sheets: Path, data: Path) -> dict:
    """Stored OCR against the settled transcriptions: CER, WER and digit errors, by subject."""
    from services.ingestion.nctb import post_ocr

    truth = reference(entries, sheets)
    rows = []
    for e in entries:
        if e["id"] not in truth:
            continue
        line = (data / "ocr" / f"{e['token']}.jsonl").read_text().splitlines()[e["pdf_page_index"]]
        ocr = post_ocr(json.loads(line)["text"])
        ref = truth[e["id"]]
        rd, od = digits(ref), digits(ocr)
        rw, ow = normalize(ref).split(), normalize(ocr).split()
        rows.append(
            {
                "id": e["id"],
                "category": e["category"],
                "chars": len(normalize(ref)),
                "char_errors": distance(normalize(ocr), normalize(ref)),
                "words": len(rw),
                "word_errors": distance(ow, rw),
                "digits": len(rd),
                "digit_errors": distance(od, rd),
            }
        )

    def rate(rs, err, n):
        return round(sum(r[err] for r in rs) / max(1, sum(r[n] for r in rs)), 4)

    groups = defaultdict(list)
    for r in rows:
        groups[r["category"]].append(r)
    summary = {
        k: {
            "pages": len(v),
            "cer": rate(v, "char_errors", "chars"),
            "wer": rate(v, "word_errors", "words"),
            "digit_error_rate": rate(v, "digit_errors", "digits"),
        }
        for k, v in sorted(groups.items())
    }
    return {
        "pages_scored": len(rows),
        "pages_planned": len(entries),
        "overall": {
            "cer": rate(rows, "char_errors", "chars"),
            "wer": rate(rows, "word_errors", "words"),
            "digit_error_rate": rate(rows, "digit_errors", "digits"),
        },
        "by_category": summary,
    }


def main(argv=None) -> None:
    p = argparse.ArgumentParser(prog="services.ingestion.groundtruth")
    p.add_argument("command", choices=["plan", "sheets", "check", "score"])
    p.add_argument("--sample", type=Path)
    p.add_argument("--plan", type=Path)
    p.add_argument("--out", type=Path)
    p.add_argument("--sheets", type=Path)
    p.add_argument("--data", type=Path)
    p.add_argument("--database-url", help="rights database (score)")
    a = p.parse_args(argv)
    if a.command == "score" and not a.database_url:
        raise SystemExit(
            "score reads NCTB OCR text: needs --database-url (local-processing grants)"
        )
    if a.command == "plan":
        entries = plan(json.loads(a.sample.read_text()))
        a.out.write_text(json.dumps(entries, ensure_ascii=False, indent=1) + "\n")
        print(json.dumps(dict(Counter(e["category"] for e in entries)), indent=1))
        return
    entries = json.loads(a.plan.read_text())
    if a.command == "sheets":
        a.out.mkdir(parents=True, exist_ok=True)
        for e in entries:
            for slot in ("a", "b"):
                f = a.out / f"{e['id']}-{slot}.json"
                if not f.exists():  # never overwrite someone's work
                    f.write_text(json.dumps(blank(e, slot), ensure_ascii=False, indent=1) + "\n")
        print(f"{len(entries) * 2} sheets in {a.out}")
        return
    if a.command == "check":
        result = check(entries, a.sheets)
    else:
        from services.ingestion.index import authorized_tokens

        sha = {
            f["token"]: f.get("sha256")
            for f in json.loads((a.data / "manifest.json").read_text())["files"]
        }
        files = {(e["token"], sha.get(e["token"])) for e in entries}
        allowed = {token for token, _ in authorized_tokens(a.database_url, "local", files)}
        result = score([e for e in entries if e["token"] in allowed], a.sheets, a.data)
        result["pages_without_local_grant"] = sum(e["token"] not in allowed for e in entries)
    print(json.dumps({k: v for k, v in result.items() if k != "per_page"}, indent=1))


if __name__ == "__main__":
    main()
