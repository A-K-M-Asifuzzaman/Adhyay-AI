"""Import an OCR'd book into the serving database (local only; unapproved by default).

    python -m services.ingestion.importer --data DIR --token TOKEN --database-url URL \
        --blob-dir DIR [--approve-for-local-review]

The PDF goes to the content-addressed blob store; pages keep their OCR text, its hash, the
printed page number and the OCR method; blocks are the page-accurate chunks. A block that
fails the evidence quality gate is stored as `pdf_fallback`, and a page with any such block is
shown as its original image. Nothing is approved unless asked, an existing revision is never
silently replaced, and nothing is imported unless the central content policy gives local
processing a basis (services.api.content_policy: an official book is processed once, for the
learners who hold that exact file; any other source needs its recorded grant).
"""

import argparse
import json
import re
from pathlib import Path

from sqlalchemy import select
from sqlalchemy.orm import Session

from services.api import catalog, sources  # noqa: F401  (catalog registers grades)
from services.api import content_policy
from services.api.rights import grant_for
from services.api.sources import BlockRow, ChapterRow, PageRow, RevisionRow, digest, store_blob
from services.ingestion.nctb import (
    CHUNK_TOKENS,
    EDITION,
    ENCODING,
    OCR_POST,
    chunk_page,
    post_ocr,
    printed_pages,
)
from services.ingestion.quality import gate

BN = str.maketrans("০১২৩৪৫৬৭৮৯", "0123456789")
EN_WORDS = (
    "one two three four five six seven eight nine ten eleven twelve thirteen fourteen fifteen "
    "sixteen seventeen eighteen nineteen twenty".split()
)
BN_ORDINALS = (
    "প্রথম দ্বিতীয় তৃতীয় চতুর্থ পঞ্চম ষষ্ঠ সপ্তম অষ্টম নবম দশম একাদশ দ্বাদশ ত্রয়োদশ চতুর্দশ পঞ্চদশ "
    "ষোড়শ সপ্তদশ অষ্টাদশ ঊনবিংশ বিংশ".split()
)
# "CHAPTER ONE", "Chapter 3 Matter", "অধ্যায় ৩", "প্রথম অধ্যায়" — a short heading line.
EN_HEADING = re.compile(r"^chapter\s*[-–:]?\s*(\d+|[a-z]+)\b(.{0,60})$", re.I)
BN_NUMBERED = re.compile(r"^অধ্যায়\s*[-–:]?\s*([০-৯0-9]+)\b(.{0,60})$")
BN_ORDINAL = re.compile(r"^(\S+)\s+অধ্যায়\s*[:।|-]?\s*$")


def chapter_number(line: str, last: int) -> int | None:
    """The chapter number a heading line announces, or None if it is not a heading."""
    if m := EN_HEADING.match(line):
        word = m.group(1).lower()
        if word.isdigit():
            return int(word)
        return EN_WORDS.index(word) + 1 if word in EN_WORDS else None
    if m := BN_NUMBERED.match(line):
        return int(m.group(1).translate(BN))
    if m := BN_ORDINAL.match(line):
        word = m.group(1)
        # An ordinal OCR damaged ("ব্রয়োদশ" for ত্রয়োদশ) still marks the next chapter.
        return BN_ORDINALS.index(word) + 1 if word in BN_ORDINALS else last + 1
    return None


def detect_chapters(texts: list[str]) -> list[tuple[int, str]]:
    """(first PDF page index, title) for each chapter heading near the top of a page.

    Contents pages (several headings on one page) are skipped, and chapter numbers must rise.
    A book with no detectable headings becomes one chapter. Mapping still needs review.
    """
    starts, last = [], 0
    for i, text in enumerate(texts):
        lines = [line.strip() for line in text.splitlines() if line.strip()]
        hits = [(line, n) for line in lines if (n := chapter_number(line, last)) is not None]
        if len(hits) != 1 or hits[0][0] not in lines[:6]:
            continue
        line, number = hits[0]
        if number > last:
            m = EN_HEADING.match(line) or BN_NUMBERED.match(line)
            bare = not (m and m.group(2).strip())  # "CHAPTER ONE": its title is the next line
            after = lines[lines.index(line) + 1 : lines.index(line) + 2]
            title = after[0] if bare and after and len(after[0]) <= 60 else ""
            starts.append((i, f"{line} {title}".strip()[:200]))
            last = number
    if not starts:
        return [(0, "Whole book")]
    if starts[0][0] > 0:
        starts.insert(0, (0, "Front matter"))
    return starts


def import_book(
    db: Session,
    *,
    meta: dict,
    pdf: bytes,
    pages: list[dict],
    ocr: dict,
    approved: bool = False,
    library: bool = False,
    safe: bytes | None = None,
) -> dict:
    import tiktoken

    enc = tiktoken.get_encoding(ENCODING)
    book_id = f"nctb-{EDITION}-{meta['token']}"
    # Importing is local processing of this exact file: it needs a basis. `library` imports it
    # once for the learners who will hold this exact file (content_policy: learner copy);
    # otherwise a current local-processing grant for it.
    learner_copy = library and (
        content_policy.basis("official_pdf", "local_processing") == content_policy.LEARNER_COPY
    )
    if not learner_copy and grant_for(db, book_id, digest(pdf), "local_processing") is None:
        raise ValueError(f"{book_id}: no current local-processing grant for this exact file")
    sha = store_blob(pdf, safe)
    page_count = sources.check_book_pdf(safe or pdf)
    if len(pages) != page_count:
        raise ValueError("OCR pages do not match the PDF")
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
        edition_year=int(EDITION),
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
        approved=approved or learner_copy,
        # A library import has passed the file checks above (stored hash, safe PDF, one OCR
        # page per PDF page); its OCR stays unreviewed: blocks failing the quality gate are
        # shown as the original page image, never quoted, and only learners holding the
        # file see it. Otherwise unreviewed OCR waits for the review workflow.
        technical_status="technically_validated" if learner_copy else "needs_review",
    )
    db.add(revision)
    db.flush()
    pages = [{**p, "text": post_ocr(p["text"])} for p in pages]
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
            gate(meta["token"], page["mean_confidence"], ocr["lang"], text[s:e], meta["title"])
            for s, e in spans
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
                extraction_method=f"{ocr['engine']} {ocr['lang']} {ocr['dpi']}dpi +{OCR_POST}"[
                    :100
                ],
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
        "--library",
        action="store_true",
        help="import for learners who hold this exact file (content_policy: learner copy)",
    )
    p.add_argument(
        "--sanitized",
        type=Path,
        help="form-stripped copy of the official PDF; the revision keeps the official hash",
    )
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
            library=a.library,
            safe=a.sanitized.read_bytes() if a.sanitized else None,
        )
    print(json.dumps(result, indent=1))


if __name__ == "__main__":
    main()
