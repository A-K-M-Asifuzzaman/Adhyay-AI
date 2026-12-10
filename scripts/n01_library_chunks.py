"""Export the imported official books' quotable blocks for the shared corpus index.

    python -m scripts.n01_library_chunks --database-url URL --out FILE

One row per `paragraph` block (the evidence the AI Teacher may quote), with the block ID and
the exact block text, so the index's point IDs are the app's own (`point_id(Doc(id, text))`)
and the app reuses those vectors instead of embedding a book at request time. Pages whose
text failed the quality gate stay searchable by page text and are shown as the original page.
The file holds book text: keep it outside Git, next to the index.
"""

import argparse
import json
from pathlib import Path

from sqlalchemy import select

from services.api import catalog  # noqa: F401  (registers tables)
from services.api.db import make_sessions
from services.api.nctb_links import catalogue
from services.api.sources import BlockRow, ChapterRow, PageRow, RevisionRow


def main(argv=None) -> None:
    p = argparse.ArgumentParser()
    p.add_argument("--database-url", required=True)
    p.add_argument("--out", type=Path, required=True)
    a = p.parse_args(argv)
    family = {b["token"]: b["subject_family"] for b in catalogue()["books"]}
    rows = books = 0
    with make_sessions(a.database_url)() as db, a.out.open("w") as out:
        for r in db.scalars(
            select(RevisionRow)
            .where(RevisionRow.source_kind == "official_pdf")
            .order_by(RevisionRow.id)
        ):
            books += 1
            token = r.book_id.rsplit("-", 1)[-1]
            chapters = {
                c.id: c.title
                for c in db.scalars(select(ChapterRow).where(ChapterRow.revision_id == r.id))
            }
            query = (
                select(BlockRow, PageRow)
                .join(PageRow, BlockRow.page_id == PageRow.id)
                .where(PageRow.revision_id == r.id, BlockRow.kind == "paragraph")
                .order_by(PageRow.pdf_page_index, BlockRow.ordinal)
            )
            for b, page in db.execute(query):
                row = {
                    "id": b.id, "text": page.original_text[b.span_start : b.span_end],
                    "token": token, "egov_url": r.origin_url, "edition": r.edition_id,
                    "grade": r.grade_id.removeprefix("grade-"), "title": r.title,
                    "pdf_page_index": page.pdf_page_index,
                    "printed_page": page.printed_page_label or None,
                    "verified_eligible": True, "quality_flags": [],
                    "source_sha256": r.source_sha256, "page_text_sha256": page.text_sha256,
                    "ocr_lang": None, "ocr_post": None, "subject_family": family.get(token),
                    "versions": [r.medium], "chapter": chapters.get(page.chapter_id),
                    "section": page.section_title, "ocr_confidence": page.confidence,
                    "source_kind": r.source_kind,
                }  # fmt: skip
                out.write(json.dumps(row, ensure_ascii=False) + "\n")
                rows += 1
    print(json.dumps({"books": books, "chunks": rows}))


if __name__ == "__main__":
    main()
