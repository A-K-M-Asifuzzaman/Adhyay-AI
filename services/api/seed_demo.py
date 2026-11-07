"""Explicit, transactional demo seeding, separate from schema migrations. Never on app startup."""

from pathlib import Path

from sqlalchemy import select
from sqlalchemy.orm import Session

from services.api.catalog import GradeRow  # noqa: F401 (metadata)
from services.api.db import make_sessions
from services.api.settings import Settings
from services.api.sources import (
    BlockRow,
    ChapterRow,
    PageRow,
    RevisionRow,
    checked_page,
    digest,
    pdf_texts,
)

REVISION = "demo-water-r1"
BOOK = "demo-water"
EDITION = "demo-original-2026"
CHAPTER = "demo-r1-changes"
PDF = Path(__file__).with_name("fixtures") / "water-demo-r1.pdf"
QUOTES = [
    ("Evaporation", "Evaporation changes liquid water into water vapour.", "evaporation"),
    ("Condensation", "Condensation changes water vapour into liquid water.", "condensation"),
]


def seed(db: Session) -> None:
    data = PDF.read_bytes()
    existing = db.get(RevisionRow, REVISION)
    if existing:
        if existing.source_sha256 != digest(data) or existing.pdf_bytes != data:
            raise ValueError("immutable revision conflict; create a new revision")
        pages = db.scalars(
            select(PageRow).where(PageRow.revision_id == REVISION).order_by(PageRow.pdf_page_index)
        ).all()
        blocks = db.scalars(
            select(BlockRow).join(PageRow).where(PageRow.revision_id == REVISION)
        ).all()
        if len(pages) != 2 or len(blocks) != 6:
            raise ValueError(
                "incomplete demonstration revision; do not silently repair approved content"
            )
        for p in pages:
            checked_page(existing, p)
        return
    texts = pdf_texts(data)
    if len(texts) != 2:
        raise ValueError("fixture must have two pages")
    revision = RevisionRow(
        id=REVISION,
        book_id=BOOK,
        edition_id=EDITION,
        grade_id="grade-6",
        subject_id="demo-science",
        subject_title="DEMONSTRATION CONTENT - Science",
        title="DEMONSTRATION CONTENT - Water changes (not NCTB)",
        medium="english",
        source_sha256=digest(data),
        pdf_page_count=2,
        pdf_bytes=data,
        approved=True,
    )
    db.add(revision)
    db.flush()
    db.add(
        ChapterRow(
            id=CHAPTER,
            revision_id=REVISION,
            title="DEMONSTRATION CONTENT - Changes of state",
            ordinal=0,
        )
    )
    db.flush()
    for index, (title, quote, name) in enumerate(QUOTES):
        text = texts[index]
        page = PageRow(
            id=f"demo-r1-page-{index}",
            chapter_id=CHAPTER,
            revision_id=REVISION,
            section_id=f"demo-r1-section-{index}",
            section_title=title,
            pdf_page_index=index,
            printed_page_label=f"D-{7 + index}",
            original_text=text,
            text_sha256=digest(text),
            extraction_method="pypdf-6.21.4-born-digital",
            confidence=None,
            representation="structured" if index == 0 else "pdf_fallback",
        )
        db.add(page)
        db.flush()
        checked_page(revision, page)
        content_blocks = [
            ("heading", title, "heading"),
            ("paragraph" if index == 0 else "pdf_fallback", quote, name),
        ]
        if index == 0:
            content_blocks.extend(
                [
                    (
                        "paragraph",
                        "In this demonstration, a shallow tray holds liquid water.",
                        "tray",
                    ),
                    (
                        "paragraph",
                        "Some of the water can evaporate from the exposed surface.",
                        "surface",
                    ),
                ]
            )
        for ordinal, (kind, content, suffix) in enumerate(content_blocks):
            if text.splitlines().count(content) != 1:
                raise ValueError("ambiguous fixture span")
            start = text.index("\n" + content + "\n") + 1
            db.add(
                BlockRow(
                    id=f"demo-r1-p{index + 1}-{suffix}",
                    page_id=page.id,
                    ordinal=ordinal,
                    kind=kind,
                    span_start=start,
                    span_end=start + len(content),
                    citation_id=f"demo-r1-cite-{index + 1}-{suffix}",
                )
            )
    db.flush()


def main():
    settings = Settings.from_env()
    if not settings.demo_enabled or settings.env not in {"development", "test"}:
        raise RuntimeError("Demo seeding requires explicit development/test demo activation")
    with make_sessions(settings.database_url.get_secret_value())() as db, db.begin():
        seed(db)


if __name__ == "__main__":
    main()
