"""N-01: verify the local NCTB corpus and measure its quality, per book, without moving or
exposing any textbook text.

    python -m scripts.nctb_n01_registry --data DIR --out docs/v2/nctb/nctb-corpus-registry-2026.json

Reads the existing artifacts in DIR (manifest.json, pdf/, ocr/, chunks-o0.jsonl): re-hashes
every PDF against the manifest, reconciles OCR pages and chunks, and counts quality signals
(broken Bangla sequences, replacement characters, mixed-script numbers, repeated running
headers, duplicate chunks, unfinished sentences, formulas, tables, figure references, printed
page status). The output holds numbers, identifiers and public catalogue titles only. Nothing
is OCR'd again, nothing is embedded, nothing leaves the machine.
"""

import argparse
import collections
import hashlib
import json
import re
from pathlib import Path

DANGLING = re.compile(r"(?:^|[\s(\"'])[া-ৌৗঁ-ঃ]")  # sign with no base letter
DOUBLE_SIGN = re.compile(r"[া-ৌ]{2,}")
MIXED_NUMBER = re.compile(r"(?:[0-9][০-৯]|[০-৯][0-9])")
FORMULA = re.compile(r"[=+×÷√∑π^²³±≤≥]")
FIGURE = re.compile(r"চিত্র|Figure|Fig\.|ছবি", re.I)
TABLE_LINE = re.compile(r"(?:\S+\s{2,}){2,}\S+")
END = re.compile(r"[।.?!:;)\]\"'”]\s*$")


def sha256(path: Path) -> str:
    h = hashlib.sha256()
    with path.open("rb") as f:
        for block in iter(lambda: f.read(1 << 20), b""):
            h.update(block)
    return h.hexdigest()


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--data", type=Path, required=True)
    ap.add_argument("--out", type=Path, required=True)
    args = ap.parse_args()
    d = args.data
    manifest = json.loads((d / "manifest.json").read_text())
    files = {f["token"]: f for f in manifest["files"]}
    pdfs = {p.stem: p for p in (d / "pdf").glob("*.pdf")}
    books: dict[str, dict] = {}
    for token, f in sorted(files.items()):
        pdf = pdfs.get(token)
        actual = sha256(pdf) if pdf else None
        meta_path = d / "ocr" / f"{token}.meta.json"
        meta = json.loads(meta_path.read_text()) if meta_path.exists() else {}
        pages = conf_low = empty = 0
        lines_per_page: list[set[str]] = []
        ocr_path = d / "ocr" / f"{token}.jsonl"
        if ocr_path.exists():
            for line in ocr_path.open():
                p = json.loads(line)
                pages += 1
                c = p.get("mean_confidence")
                if c is not None and float(c) >= 0 and float(c) < 60:
                    conf_low += 1
                text = p.get("text") or ""
                if not text.strip():
                    empty += 1
                lines_per_page.append(
                    {x.strip() for x in text.splitlines() if 3 <= len(x.strip()) <= 60}
                )
        counts = collections.Counter(x for page in lines_per_page for x in page)
        running = sum(1 for _, n in counts.items() if pages and n >= max(5, 0.3 * pages))
        books[token] = {
            "token": token, "grade": f["grade"], "title": f["title"], "serial": f.get("serial"),
            "versions": f.get("versions"), "official_page": f.get("source_page"),
            "academic_year": 2026, "bytes": int(f["bytes"]), "manifest_pages": int(f["page_count"]),
            "pdf_present": pdf is not None, "sha256_matches_manifest": actual == f["sha256"],
            "ocr": {"engine": meta.get("engine"), "lang": meta.get("lang"), "dpi": meta.get("dpi"),
                    "pages": pages, "mean_confidence": meta.get("mean_confidence"),
                    "pages_below_60": conf_low, "empty_pages": empty,
                    "pages_match_pdf": pages == int(f["page_count"]),
                    "running_header_or_footer_lines": running},
            "chunks": collections.Counter(), "printed_page_status": collections.Counter(),
        }  # fmt: skip
    seen_global: dict[str, str] = {}
    total = collections.Counter()
    with (d / "chunks-o0.jsonl").open() as fh:
        for line in fh:
            c = json.loads(line)
            b = books.get(c["token"])
            if b is None:
                total["chunks_without_book"] += 1
                continue
            text = c.get("text") or ""
            k = b["chunks"]
            k["total"] += 1
            k["eligible"] += str(c.get("verified_eligible")) == "True"
            k["broken_bangla_sign"] += bool(DANGLING.search(text) or DOUBLE_SIGN.search(text))
            k["replacement_char"] += "�" in text
            k["mixed_script_number"] += bool(MIXED_NUMBER.search(text))
            k["unfinished_ending"] += not END.search(text)
            k["formula"] += bool(FORMULA.search(text))
            k["table_like"] += sum(1 for x in text.splitlines() if TABLE_LINE.search(x)) >= 3
            k["figure_reference"] += bool(FIGURE.search(text))
            flags = (
                json.loads(c.get("quality_flags") or "[]")
                if isinstance(c.get("quality_flags"), str)
                else c.get("quality_flags") or []
            )
            for flag in flags:
                k[f"flag:{flag}"] += 1
            h = hashlib.sha256(" ".join(text.split()).encode()).hexdigest()
            if h in seen_global:
                k["duplicate_text"] += 1
                k["duplicate_across_books"] += seen_global[h] != c["token"]
            else:
                seen_global[h] = c["token"]
            b["printed_page_status"][str(c.get("printed_page_status"))] += 1
    for b in books.values():
        b["chunks"] = dict(b["chunks"])
        b["printed_page_status"] = dict(b["printed_page_status"])
        for key in ("total", "eligible"):
            total[f"chunks_{key}"] += b["chunks"].get(key, 0)
    out = {
        "schema_version": 1,
        "generated_by": "scripts/nctb_n01_registry.py",
        "official_catalogue": "https://nctb.gov.bd/pages/static-pages/695b98afc4774958d7b7044c",
        "official_rows": manifest["rows"],
        "files_in_manifest": len(files),
        "pdfs_present": sum(b["pdf_present"] for b in books.values()),
        "pdfs_hash_verified": sum(b["sha256_matches_manifest"] for b in books.values()),
        "pdf_pages": sum(b["manifest_pages"] for b in books.values()),
        "ocr_pages": sum(b["ocr"]["pages"] for b in books.values()),
        "ocr_pages_below_60": sum(b["ocr"]["pages_below_60"] for b in books.values()),
        "books_ocr_pages_match_pdf": sum(b["ocr"]["pages_match_pdf"] for b in books.values()),
        "chunks": total["chunks_total"], "eligible_chunks": total["chunks_eligible"],
        "chunks_without_book": total["chunks_without_book"],
        "usage_basis": "official-link only; local processing, indexing and learner display restricted (see CONTENT-USAGE-DECISION-MATRIX.md)",
        "indexed_for_serving": 0, "learner_accessible": 0,
        "books": list(books.values()),
    }  # fmt: skip
    args.out.parent.mkdir(parents=True, exist_ok=True)
    args.out.write_text(json.dumps(out, ensure_ascii=False, indent=1) + "\n")
    print({k: v for k, v in out.items() if k != "books"})


if __name__ == "__main__":
    main()
