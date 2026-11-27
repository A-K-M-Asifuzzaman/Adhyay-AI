"""Import an OCR'd book into the serving database (local only; unapproved by default).

    python -m services.ingestion.importer --data DIR --token TOKEN --database-url URL \
        --blob-dir DIR [--approve-for-local-review]

The PDF goes to the content-addressed blob store; pages keep their OCR text, its hash, the
printed page number and the OCR method; blocks are the page-accurate chunks. A block that
fails the evidence quality gate is stored as `pdf_fallback`, and a page with any such block is
shown as its original image. Nothing is approved for learners unless asked, and an existing
revision is never silently replaced.
"""

import argparse
import json
import re
from pathlib import Path

from sqlalchemy import select
from sqlalchemy.orm import Session

from services.api import sources
from services.api.sources import BlockRow, ChapterRow, PageRow, RevisionRow, digest, store_blob
from services.ingestion.nctb import CHUNK_TOKENS, ENCODING, EDITION, chunk_page, printed_pages
from services.ingestion.quality import gate

HEADING = re.compile(r"^\s*(?:অধ্যায়|Chapter|CHAPTER)\s*[-–:]?\s*([০-৯0-9]+)\b")
BN = str.maketrans("০১২৩৪৫৬৭৮৯", "0123456789")


def detect_chapters(texts: list[str]) -> list[tuple[int, str]]:
    """(first PDF page index, title) for each chapter heading near the top of a page.

    Contents pages (several headings on one page) are skipped, and chapter numbers must rise.
    A book with no detectable headings becomes one chapter. Mapping still needs review.
    """
    starts, last = [], 0
    for i, text in enumerate(texts):
        lines = [line.strip() for line in text.splitlines() if line.strip()]
        hits = [(line, m) for line in lines if (m := HEADING.match(line))]
        if len(hits) != 1 or hits[0][0] not in lines[:6]:
            continue
        number = int(hits[0][1].group(1).translate(BN))
        if number > last:
            starts.append((i, hits[0][0][:200]))
            last = number
    if not starts:
        return [(0, "Whole book")]
    if starts[0][0] > 0:
        starts.insert(0, (0, "Front matter"))
    return starts


def import_book(
    db: Session, *, meta: dict, pdf: bytes, pages: list[dict], ocr: dict, approved: bool = False
) -> dict:
    import tiktoken

    enc = tiktoken.get_encoding(ENCODING)
    sha = store_blob(pdf)
    page_count = sources.check_book_pdf(pdf)
    if len(pages) != page_count:
        raise ValueError("OCR pages do not match the PDF")
    book_id = f"nctb-{EDITION}-{meta['token']}"
    revision_id = f"{book_id}-{sha[:12]}"
    if db.get(RevisionRow, revision_id) or db.scalar(
        select(RevisionRow).where(RevisionRow.book_id == book_id)
    ):
        raise ValueError(f"{book_id} already imported; never replaced silently")
    grade = meta["grade"].split("-")[0]  # ponytail: Class 9-10 books are filed under grade 9
    revision = RevisionRow(
        id=revision_id,
        book_id=book_id,
        edition_id=f"nctb-{EDITION}",
        grade_id=f"grade-{grade}",
        subject_id=f"nctb-{meta['token']}",
        subject_title=meta["title"][:200],
        title=meta["title"][:200],
        medium="english" if meta["versions"] == ["english"] else "bangla",
        source_sha256=sha,
        pdf_page_count=page_count,
        pdf_bytes=None,
        pdf_store="blob",
        source_kind="official_pdf",
        text_source="ocr",
        origin_url=meta["egov_url"],
        approved=approved,
    )
    db.add(revision)
    db.flush()
    texts = [p["text"] for p in pages]
    starts = detect_chapters(texts)
    chapter_of = {}
    for ordinal, (first, title) in enumerate(starts):
        chapter = ChapterRow(
            id=f"{revision_id}-ch{ordinal}", revision_id=revision_id, title=title, ordinal=ordinal
        )
        db.add(chapter)
        end = starts[ordinal + 1][0] if ordinal + 1 < len(starts) else len(pages)
        chapter_of.update({i: chapter.id for i in range(first, end)})
    db.flush()
    labels = printed_pages(texts)
    blocks = flagged = 0
    for page, (printed, _status) in zip(pages, labels):
        i, text = page["pdf_page_index"], page["text"]
        spans = chunk_page(text, CHUNK_TOKENS, enc)
        gates = [
            gate(meta["token"], page["mean_confidence"], ocr["lang"], text[s:e]) for s, e in spans
        ]
        page_id = f"{revision_id}-p{i}"
        db.add(
            PageRow(
                id=page_id,
                chapter_id=chapter_of[i],
                revision_id=revision_id,
                section_id=f"{revision_id}-s{i}",
                section_title=f"Page {printed}" if printed else f"PDF page {i + 1}",
                pdf_page_index=i,
                printed_page_label=str(printed) if printed else "",
                original_text=text,
                text_sha256=digest(text),
                extraction_method=f"{ocr['engine']} {ocr['lang']} {ocr['dpi']}dpi"[:100],
                confidence=None
                if page["mean_confidence"] is None
                else page["mean_confidence"] / 100,
                representation="structured"
                if spans and all(g["verified_eligible"] for g in gates)
                else "pdf_fallback",
            )
        )
        db.flush()
        for ordinal, ((s, e), g) in enumerate(zip(spans, gates)):
            db.add(
                BlockRow(
                    id=f"{page_id}-b{ordinal}",
                    page_id=page_id,
                    ordinal=ordinal,
                    kind="paragraph" if g["verified_eligible"] else "pdf_fallback",
                    span_start=s,
                    span_end=e,
                    citation_id=f"{page_id}-c{ordinal}",
                )
            )
            blocks += 1
            flagged += not g["verified_eligible"]
    db.flush()
    return {
        "book_id": book_id,
        "revision_id": revision_id,
        "approved": approved,
        "pages": page_count,
        "chapters": len(starts),
        "blocks": blocks,
        "pdf_fallback_blocks": flagged,
        "source_sha256": sha,
    }


def main(argv=None) -> None:
    from services.api.db import make_sessions

    p = argparse.ArgumentParser(prog="services.ingestion.importer")
    p.add_argument("--data", type=Path, required=True)
    p.add_argument("--token", required=True)
    p.add_argument("--database-url", required=True)
    p.add_argument("--blob-dir", type=Path, required=True)
    p.add_argument(
        "--approve-for-local-review",
        action="store_true",
        help="mark it approved so a local app can show it; NOT clearance to publish",
    )
    a = p.parse_args(argv)
    sources.BLOB_DIR = a.blob_dir
    manifest = json.loads((a.data / "manifest.json").read_text())
    meta = next(f for f in manifest["files"] if f["token"] == a.token)
    pages = [
        json.loads(line) for line in (a.data / "ocr" / f"{a.token}.jsonl").read_text().splitlines()
    ]
    ocr = json.loads((a.data / "ocr" / f"{a.token}.meta.json").read_text())
    with make_sessions(a.database_url)() as db, db.begin():
        result = import_book(
            db,
            meta=meta,
            pdf=(a.data / "pdf" / f"{a.token}.pdf").read_bytes(),
            pages=pages,
            ocr=ocr,
            approved=a.approve_for_local_review,
        )
    print(json.dumps(result, indent=1))


if __name__ == "__main__":
    main()
