"""Reconcile saved official catalogue HTML and local artifact metadata, without network or OCR."""

import argparse
import json
import re
import sqlite3
from collections import Counter, defaultdict
from pathlib import Path
from unicodedata import normalize

from pypdf import PdfReader

from services.ingestion.integrity import sha256_file
from services.ingestion.nctb import CLASS_PAGES, EDITION, EGOV, SITE, parse_class_page, text_of
from services.ingestion.quality import category

PAGES = {("general_secondary", grade): path for grade, path in CLASS_PAGES.items()} | {
    (track, grade): f"/pages/static-pages/{key}"
    for track, grade, key in (
        ("dakhil", "6", "695b992bc4774958d7b704fd"),
        ("dakhil", "7", "695b9aadc4774958d7b70849"),
        ("dakhil", "8", "695b9900c4774958d7b704c2"),
        ("dakhil", "9-10", "695b9a12c4774958d7b7071d"),
        ("technical", "6", "695b988fc4774958d7b70428"),
        ("technical", "7", "695b99cdc4774958d7b70682"),
        ("technical", "8", "695b9addc4774958d7b708ca"),
        ("technical", "9", "695b99d9c4774958d7b706a4"),
        ("technical", "10", "695b9994c4774958d7b705c5"),
    )
}
ROOT = "https://nctb.gov.bd/pages/static-pages/695b98afc4774958d7b7044c"


def load(path):
    return json.loads(path.read_text())


def catalogues(html_dir):
    for (track, grade), path in PAGES.items():
        url = SITE + path
        label = grade if track == "general_secondary" else f"{track}-{grade}"
        html = (html_dir / f"nctb-{label}.html").read_text()
        if track == "general_secondary":
            rows = parse_class_page(html, grade, url)
        else:
            rows = []
            for row in re.findall(r"<tr\b.*?</tr>", html, re.S):
                cells = re.findall(r"<td\b.*?</td>", row, re.S)
                if len(cells) != 3:
                    continue
                serial, title = map(text_of, cells[:2])
                if not serial.isdecimal() or not title:
                    continue
                links = EGOV.findall(cells[2])
                rows.append(
                    dict(
                        grade=grade,
                        version=None,
                        title=title,
                        serial=serial,
                        source_page=url,
                        token=links[0] if links else None,
                    )
                )
        if not rows:
            raise ValueError(f"No entries parsed from {url}")
        yield from (
            dict(
                track=track,
                grade=grade,
                version=r["version"],
                title=r["title"],
                serial=r["serial"],
                source_page=url,
                token=r["token"],
                local_status="missing" if r["token"] else "listing_has_no_egov_identity",
            )
            for r in rows
        )


def chunk_counts(path):
    counts = defaultdict(Counter)
    seen_ids = set()
    with path.open() as stream:
        for line in stream:
            record = json.loads(line)
            token = record["token"]
            counter = counts[token]
            counter["chunks"] += 1
            counter["machine_eligible"] += record.get("verified_eligible") is True
            counter["duplicate_ids"] += record["id"] in seen_ids
            seen_ids.add(record["id"])
    return counts


def ocr_metadata(root, token):
    records = root / f"{token}.jsonl"
    metadata = root / f"{token}.meta.json"
    if not records.is_file() or not metadata.is_file():
        return {"status": "missing"}
    meta = load(metadata)
    indices, confidence = [], []
    with records.open() as stream:
        for line in stream:
            record = json.loads(line)
            indices.append(record["pdf_page_index"])
            confidence.append(record["mean_confidence"])
    scored = [value for value in confidence if value is not None]
    return {
        "status": "sequenced" if indices == list(range(len(indices))) else "invalid_sequence",
        "lang": meta["lang"],
        "page_records": len(indices),
        "reported_pages": meta["pages"],
        "mean_confidence": round(sum(scored) / len(scored), 1) if scored else None,
        "pages_below_60": sum(value < 60 for value in scored),
        "pages_without_confidence": len(indices) - len(scored),
    }


def registry(data, html_dir, prior):
    manifest = load(data / "manifest.json")
    listing = list(catalogues(html_dir))
    by_token = defaultdict(list)
    for row in listing:
        if row["token"]:
            by_token[row["token"]].append(row)
    historical_ocr = {row["token"]: row for row in load(data / "audit.json")["rows"]}
    mapping = load(prior / "mapping-report.json")["per_book"]
    chunks = chunk_counts(data / "chunks-o0.jsonl")
    pdfs = {p.stem: p for p in (data / "pdf").glob("*.pdf")}
    state = "pending_no_documented_grant"
    books = []
    for meta in manifest["files"]:
        token = meta["token"]
        pdf = pdfs.pop(token, None)
        file_status = "missing"
        count = sha = size = None
        if pdf is not None:
            sha, size = sha256_file(pdf), pdf.stat().st_size
            try:
                count = len(PdfReader(pdf).pages)
            except Exception:  # a broken file is recorded and cannot be validated
                pass
            expected = (meta["sha256"], meta["bytes"], meta["page_count"])
            file_status = "matched_manifest" if (sha, size, count) == expected else "changed"
        for row in by_token[token]:
            row["local_status"] = file_status
        expected_rows = {
            (meta["grade"], version, normalize("NFC", meta["title"]))
            for version in meta["versions"]
        }
        actual_rows = {
            (r["grade"], r["version"], normalize("NFC", r["title"]))
            for r in by_token[token]
            if r["track"] == "general_secondary"
        }
        chapter = mapping.get(token, {})
        ocr = ocr_metadata(data / "ocr", token)
        ocr_book = historical_ocr.get(token, {})
        books.append(
            dict(
                token=token,
                track="general_secondary",
                grade=meta["grade"],
                grades=[9, 10] if meta["grade"] == "9-10" else [int(meta["grade"])],
                title=meta["title"],
                subject_family=category(meta["title"]),
                versions=meta["versions"],
                official_general_rows_match=expected_rows == actual_rows,
                pdf_status=file_status,
                sha256=sha,
                bytes=size,
                pdf_pages=count,
                ocr=ocr,
                historic_ocr={
                    key: ocr_book.get(key)
                    for key in (
                        "ocr_lang",
                        "ocr_pages",
                        "mean_confidence",
                        "pages_below_60",
                        "no_text_pages",
                    )
                },
                mapping={
                    key: chapter.get(key)
                    for key in (
                        "state",
                        "reasons",
                        "printed_read",
                        "printed_inferred",
                        "chapters_detected",
                        "chapter_start_pages",
                        "missing_vs_contents",
                    )
                },
                prepared_chunks=dict(chunks[token]),
                authorisation=state,
                human_validated=False,
                accessible=False,
                indexed_for_serving=False,
            )
        )
    files_by_hash = defaultdict(list)
    for b in books:
        if b["sha256"]:
            files_by_hash[b["sha256"]].append(b["token"])
    legacy = []
    for db in sorted((data / "qdrant").glob("collection/*/storage.sqlite")):
        with sqlite3.connect(db.resolve().as_uri() + "?mode=ro&immutable=1", uri=True) as conn:
            points = conn.execute("SELECT count(*) FROM points").fetchone()[0]
        legacy.append({"name": db.parent.name, "stored_points": points, "eligible_to_serve": False})
    known_tokens = {b["token"] for b in books}
    return {
        "schema_version": 1,
        "academic_year": int(EDITION),
        "official_catalogue": ROOT,
        "manifest_retrieved_at": manifest["retrieved_at"],
        "validation_scope": "sha256_size_pdf_page_count_and_existing_metadata",
        "authorization_scope": "no_documented_nctb_grants_in_phase_f01",
        "official_listings": listing,
        "files": books,
        "unmanifested_pdf_names": sorted(pdfs),
        "duplicate_byte_groups": [ts for ts in files_by_hash.values() if len(ts) > 1],
        "historical_local_collections": legacy,
        "totals": {
            "physical_pdfs": sum(b["pdf_status"] != "missing" for b in books) + len(pdfs),
            "pdfs_matching_manifest": sum(b["pdf_status"] == "matched_manifest" for b in books),
            "pdf_pages": sum(b["pdf_pages"] or 0 for b in books),
            "ocr_books_with_matching_page_sequence": sum(
                b["ocr"].get("status") == "sequenced"
                and b["ocr"]["page_records"] == b["ocr"]["reported_pages"] == b["pdf_pages"]
                for b in books
            ),
            "ocr_page_records": sum(b["ocr"].get("page_records", 0) for b in books),
            "ocr_pages_below_60": sum(b["ocr"].get("pages_below_60", 0) for b in books),
            "chunks": sum(c["chunks"] for c in chunks.values()),
            "machine_eligible_chunks": sum(c["machine_eligible"] for c in chunks.values()),
            "duplicate_chunk_ids": sum(c["duplicate_ids"] for c in chunks.values()),
            "chunks_with_unknown_source": sum(
                c["chunks"] for t, c in chunks.items() if t not in known_tokens
            ),
            "official_listings_by_stream": dict(Counter(r["track"] for r in listing)),
            "unmatched_listings_by_stream": dict(
                Counter(r["track"] for r in listing if r["local_status"] != "matched_manifest")
            ),
            "authorized": 0,
            "accessible": 0,
            "indexed_for_serving": 0,
        },
    }


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--data", type=Path, required=True)
    parser.add_argument("--html-dir", type=Path, required=True)
    parser.add_argument("--prior", type=Path, default=Path("docs/phase-c"))
    parser.add_argument("--output", type=Path, required=True)
    args = parser.parse_args()
    result = registry(args.data, args.html_dir, args.prior)
    args.output.write_text(json.dumps(result, ensure_ascii=False, indent=2) + "\n")
    print(json.dumps(result["totals"], indent=2))


if __name__ == "__main__":
    main()
