"""Corpus integrity audit: PDFs, official listings, OCR files and chunk lineage.

    python -m services.ingestion.integrity --data DIR [--out FILE] [--offline]

Source identity is never a file name alone. A record is **verified** only when:

- its PDF's SHA-256, size and page count equal the manifest;
- the official NCTB class page still lists the same government-cloud link for that title;
- its OCR has one page per PDF page;
- every chunk of it points at an existing page whose OCR text hashes to the chunk's
  `page_text_sha256`, and whose span lies inside that page.

Other records are **missing**, **changed** or **ambiguous**, each with reasons. Reads local
files and the four public class pages; downloads no PDF and sends nothing anywhere. The
report holds metadata only (titles, links, hashes, counts), never textbook text.
"""

import argparse
import hashlib
import json
from collections import Counter, defaultdict
from pathlib import Path

from services.ingestion.nctb import CLASS_PAGES, SITE, get, load, parse_class_page, post_ocr


def sha256_file(path: Path) -> str:
    h = hashlib.sha256()
    with path.open("rb") as f:
        for block in iter(lambda: f.read(1 << 20), b""):
            h.update(block)
    return h.hexdigest()


def official_listing() -> dict[str, list[dict]]:
    """token -> listings on the live official class pages (title, grade, version)."""
    out: dict[str, list[dict]] = defaultdict(list)
    for grade, path in CLASS_PAGES.items():
        for row in parse_class_page(get(SITE + path).decode("utf-8"), grade, SITE + path):
            out[row["token"]].append(row)
    return out


def page_hashes(data: Path, token: str) -> list[tuple[str, int]] | None:
    """(page-text SHA-256 after the recorded post-OCR step, text length) per PDF page."""
    path = data / "ocr" / f"{token}.jsonl"
    if not path.exists():
        return None
    out = []
    for line in path.read_text().splitlines():
        text = post_ocr(json.loads(line)["text"])
        out.append((hashlib.sha256(text.encode()).hexdigest(), len(text)))
    return out


def chunk_lineage(data: Path, chunks_file: str, pages: dict, manifest: dict) -> dict:
    """Check every chunk against its PDF and page. Returns per-token problem counts."""
    path = data / chunks_file
    problems: dict[str, Counter] = defaultdict(Counter)
    seen: set[str] = set()
    total = 0
    if not path.exists():
        return {"file": chunks_file, "present": False}
    with path.open() as f:
        for line in f:
            c = json.loads(line)
            total += 1
            t = c["token"]
            if c["id"] in seen:
                problems[t]["duplicate_chunk_id"] += 1
            seen.add(c["id"])
            m = manifest.get(t)
            if m is None:
                problems[t]["unknown_source"] += 1
                continue
            if c.get("source_sha256") != m.get("sha256"):
                problems[t]["source_sha256_mismatch"] += 1
            hashes = pages.get(t)
            i = c["pdf_page_index"]
            if hashes is None or not 0 <= i < len(hashes):
                problems[t]["page_out_of_range"] += 1
                continue
            digest, length = hashes[i]
            if c["page_text_sha256"] != digest:
                problems[t]["page_text_hash_mismatch"] += 1
            if not 0 <= c["span_start"] < c["span_end"] <= length:
                problems[t]["span_outside_page"] += 1
    return {
        "file": chunks_file,
        "present": True,
        "chunks": total,
        "problems": {t: dict(p) for t, p in problems.items()},
    }


def audit(data: Path, offline: bool = False) -> dict:
    doc = load(data)
    manifest = {f["token"]: f for f in doc["files"]}
    listing = None if offline else official_listing()
    by_sha: dict[str, list[str]] = defaultdict(list)
    records, pages = [], {}
    from pypdf import PdfReader

    for t, f in manifest.items():
        reasons, state = [], "verified"
        pdf = data / "pdf" / f"{t}.pdf"
        rec = {
            "token": t,
            "grade": f["grade"],
            "title": f["title"],
            "versions": f["versions"],
            "egov_url": f["egov_url"],
            "source_page": f["source_page"],
            "manifest_sha256": f.get("sha256"),
        }
        if not pdf.exists():
            records.append({**rec, "state": "missing", "reasons": ["pdf_absent"]})
            continue
        sha, size = sha256_file(pdf), pdf.stat().st_size
        by_sha[sha].append(t)
        try:
            count = len(PdfReader(pdf).pages)
        except Exception as e:  # noqa: BLE001  (an unreadable PDF is a finding)
            records.append(
                {**rec, "state": "changed", "reasons": [f"unreadable: {type(e).__name__}"]}
            )
            continue
        rec.update(sha256=sha, bytes=size, pages=count)
        if sha != f.get("sha256"):
            state, reasons = "changed", reasons + ["sha256_differs_from_manifest"]
        if size != f.get("bytes"):
            state, reasons = "changed", reasons + ["size_differs_from_manifest"]
        if count != f.get("page_count"):
            state, reasons = "changed", reasons + ["page_count_differs_from_manifest"]
        if listing is not None:
            listed = listing.get(t, [])
            if not listed:
                state = "changed" if state == "verified" else state
                reasons.append("no_longer_listed_on_official_page")
            elif {(r["grade"], r["title"]) for r in listed} != {(f["grade"], f["title"])}:
                if state == "verified":
                    state = "ambiguous"
                reasons.append("official_title_or_class_differs")
            elif sorted(r["version"] for r in listed) != sorted(f["versions"]):
                if state == "verified":
                    state = "ambiguous"
                reasons.append("official_versions_differ")
        hashes = page_hashes(data, t)
        pages[t] = hashes
        if hashes is None:
            state = "missing" if state == "verified" else state
            reasons.append("ocr_absent")
        elif len(hashes) != count:
            state = "changed" if state == "verified" else state
            reasons.append("ocr_page_count_differs")
        records.append({**rec, "state": state, "reasons": reasons})

    duplicates = [ts for ts in by_sha.values() if len(ts) > 1]
    for rec in records:
        if any(rec["token"] in ts for ts in duplicates) and rec["state"] == "verified":
            rec["state"], rec["reasons"] = "ambiguous", rec["reasons"] + ["byte_identical_to_other"]
    unlisted = sorted(set(listing) - set(manifest)) if listing is not None else None
    lineage = chunk_lineage(data, "chunks-o0.jsonl", pages, manifest)
    for rec in records:
        bad = lineage.get("problems", {}).get(rec["token"])
        if bad:
            rec["reasons"].append(f"chunk_lineage: {bad}")
            if rec["state"] == "verified":
                rec["state"] = "changed"
    return {
        "manifest_retrieved_at": doc["retrieved_at"],
        "official_pages_rechecked": listing is not None,
        "official_rows_now": sum(len(v) for v in listing.values()) if listing is not None else None,
        "official_rows_in_manifest": doc["rows"],
        "files": len(records),
        "states": dict(Counter(r["state"] for r in records)),
        "pages": sum(r.get("pages", 0) for r in records),
        "bytes": sum(r.get("bytes", 0) for r in records),
        "byte_identical_groups": duplicates,
        "listed_officially_but_not_in_manifest": unlisted,
        "chunk_lineage": {k: v for k, v in lineage.items() if k != "problems"}
        | {"tokens_with_problems": len(lineage.get("problems", {}))},
        "records": records,
    }


def main(argv=None) -> None:
    p = argparse.ArgumentParser(prog="services.ingestion.integrity")
    p.add_argument("--data", type=Path, required=True)
    p.add_argument("--out", type=Path)
    p.add_argument("--offline", action="store_true", help="skip re-reading the official pages")
    a = p.parse_args(argv)
    result = audit(a.data, a.offline)
    if a.out:
        a.out.write_text(json.dumps(result, ensure_ascii=False, indent=1) + "\n")
    print(
        json.dumps(
            {k: v for k, v in result.items() if k != "records"}, ensure_ascii=False, indent=1
        )
    )


if __name__ == "__main__":
    main()
