"""Explicit, transactional demo seeding, separate from schema migrations. Never on app startup."""

from pathlib import Path

from sqlalchemy import select
from sqlalchemy.orm import Session

from services.api.catalog import GradeRow  # noqa: F401 (metadata)
from services.api.db import make_sessions
from services.api.practice import QuestionRow
from services.api.settings import Settings
from services.api import rights
from services.api.sources import (
    SELF_AUTHORED,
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


# Self-authored demonstration questions about the self-authored demonstration book above.
# Not NCTB questions. Each cites the one block that supports its correct answer.
QUESTIONS = [
    (
        "demo-q-evaporation-result",
        "demo-r1-p1-evaporation",
        "evaporation",
        "In this demonstration, what does evaporation change liquid water into?",
        [("ice", "Ice"), ("vapour", "Water vapour"), ("salt", "Salt"), ("steel", "Steel")],
        "vapour",
        "The page states that evaporation changes liquid water into water vapour.",
    ),
    (
        "demo-q-condensation-result",
        "demo-r1-p2-condensation",
        "condensation",
        "In this demonstration, what does condensation change water vapour into?",
        [("liquid", "Liquid water"), ("air", "Dry air"), ("sand", "Sand"), ("light", "Light")],
        "liquid",
        "The page states that condensation changes water vapour into liquid water.",
    ),
    (
        "demo-q-tray",
        "demo-r1-p1-tray",
        "evaporation",
        "What holds the liquid water in this demonstration?",
        [
            ("bottle", "A sealed bottle"),
            ("cloud", "A cloud"),
            ("tray", "A shallow tray"),
            ("pipe", "A pipe"),
        ],
        "tray",
        "The page says a shallow tray holds liquid water.",
    ),
    (
        "demo-q-surface",
        "demo-r1-p1-surface",
        "evaporation",
        "From where can some of the water evaporate in this demonstration?",
        [
            ("bottom", "The bottom of the tray"),
            ("label", "The tray's label"),
            ("table", "The table"),
            ("surface", "The exposed surface"),
        ],
        "surface",
        "The page says some water can evaporate from the exposed surface.",
    ),
    (
        "demo-q-name-evaporation",
        "demo-r1-p1-evaporation",
        "evaporation",
        "Which process changes liquid water into water vapour?",
        [
            ("condensation", "Condensation"),
            ("evaporation", "Evaporation"),
            ("melting", "Melting"),
            ("freezing", "Freezing"),
        ],
        "evaporation",
        "Evaporation is the process the page names for liquid water becoming water vapour.",
    ),
    (
        "demo-q-name-condensation",
        "demo-r1-p2-condensation",
        "condensation",
        "Which process changes water vapour into liquid water?",
        [
            ("evaporation", "Evaporation"),
            ("boiling", "Boiling"),
            ("condensation", "Condensation"),
            ("melting", "Melting"),
        ],
        "condensation",
        "Condensation is the process the page names for water vapour becoming liquid water.",
    ),
]


def seed(db: Session) -> None:
    seed_revision(db)
    seed_questions(db)


def seed_questions(db: Session) -> None:
    for qid, block_id, concept, prompt, options, correct, rationale in QUESTIONS:
        block = db.get(BlockRow, block_id)
        page = db.get(PageRow, block.page_id)
        if page.revision_id != REVISION or page.chapter_id != CHAPTER:
            raise ValueError("question cites a block outside its chapter")
        if correct not in {o for o, _ in options} or len({o for o, _ in options}) != 4:
            raise ValueError("question needs four distinct options including the answer")
        row = QuestionRow(
            id=qid,
            version=1,
            revision_id=REVISION,
            chapter_id=CHAPTER,
            block_id=block_id,
            concept_id=f"demo-{concept}",
            difficulty="easy",
            prompt=prompt,
            options=[{"id": o, "text": t} for o, t in options],
            correct_option_id=correct,
            rationale=rationale,
            authorship="self_authored_demo",
        )
        existing = db.get(QuestionRow, qid)
        if existing is None:
            db.add(row)
        elif any(
            getattr(existing, k) != getattr(row, k)
            for k in ("version", "block_id", "prompt", "options", "correct_option_id", "rationale")
        ):
            raise ValueError("immutable question conflict; add a new question id and version")
    db.flush()


def seed_revision(db: Session) -> None:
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
        **SELF_AUTHORED,
    )
    db.add(revision)
    db.flush()
    rights.self_authored(db, BOOK, revision.source_sha256)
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
