"""Revision-scoped source records. PostgreSQL owns bytes, text and lineage; no file paths."""

import hashlib
from datetime import datetime
from functools import lru_cache
from io import BytesIO

from pypdf import PdfReader
from sqlalchemy import (
    JSON,
    Boolean,
    CheckConstraint,
    DateTime,
    ForeignKey,
    ForeignKeyConstraint,
    Integer,
    LargeBinary,
    String,
    Text,
    UniqueConstraint,
    func,
)
from sqlalchemy.orm import Mapped, mapped_column

from services.api.db import Base
from services.api.responses import ApiError
from services.api.schemas import ErrorCode

MAX_PDF_BYTES = 262144


def digest(value: str | bytes) -> str:
    return hashlib.sha256(value.encode("utf-8") if isinstance(value, str) else value).hexdigest()


class RevisionRow(Base):
    __tablename__ = "source_revisions"
    __table_args__ = (
        UniqueConstraint("book_id", "edition_id", "id"),
        CheckConstraint("pdf_page_count BETWEEN 1 AND 10", name="page_count"),
        CheckConstraint("octet_length(pdf_bytes) <= 262144", name="pdf_size"),
        CheckConstraint("medium IN ('bangla', 'english')", name="medium"),
    )
    id: Mapped[str] = mapped_column(String(128), primary_key=True)
    book_id: Mapped[str] = mapped_column(String(128), index=True)
    edition_id: Mapped[str] = mapped_column(String(128))
    grade_id: Mapped[str] = mapped_column(ForeignKey("grades.id"))
    subject_id: Mapped[str] = mapped_column(String(128))
    subject_title: Mapped[str] = mapped_column(String(200))
    title: Mapped[str] = mapped_column(String(200))
    medium: Mapped[str] = mapped_column(String(16))
    source_sha256: Mapped[str] = mapped_column(String(64))
    pdf_page_count: Mapped[int] = mapped_column(Integer)
    pdf_bytes: Mapped[bytes] = mapped_column(LargeBinary)
    approved: Mapped[bool] = mapped_column(Boolean, default=False)


class ChapterRow(Base):
    __tablename__ = "source_chapters"
    __table_args__ = (
        UniqueConstraint("id", "revision_id"),
        UniqueConstraint("revision_id", "ordinal"),
        CheckConstraint("ordinal >= 0", name="ordinal"),
    )
    id: Mapped[str] = mapped_column(String(128), primary_key=True)
    revision_id: Mapped[str] = mapped_column(ForeignKey("source_revisions.id"))
    title: Mapped[str] = mapped_column(String(200))
    ordinal: Mapped[int] = mapped_column(Integer)


class PageRow(Base):
    __tablename__ = "source_pages"
    __table_args__ = (
        ForeignKeyConstraint(
            ["chapter_id", "revision_id"], ["source_chapters.id", "source_chapters.revision_id"]
        ),
        UniqueConstraint("revision_id", "pdf_page_index"),
        CheckConstraint("pdf_page_index >= 0", name="page_index"),
        CheckConstraint("length(original_text) <= 100000", name="text_size"),
        CheckConstraint("confidence IS NULL OR confidence BETWEEN 0 AND 1", name="confidence"),
    )
    id: Mapped[str] = mapped_column(String(128), primary_key=True)
    chapter_id: Mapped[str] = mapped_column(String(128))
    revision_id: Mapped[str] = mapped_column(ForeignKey("source_revisions.id"))
    section_id: Mapped[str] = mapped_column(String(128), unique=True)
    section_title: Mapped[str] = mapped_column(String(200))
    pdf_page_index: Mapped[int] = mapped_column(Integer)
    printed_page_label: Mapped[str] = mapped_column(String(32))
    original_text: Mapped[str] = mapped_column(Text)
    text_sha256: Mapped[str] = mapped_column(String(64))
    extraction_method: Mapped[str] = mapped_column(String(100))
    confidence: Mapped[float | None]
    representation: Mapped[str] = mapped_column(String(16))


class BlockRow(Base):
    __tablename__ = "source_blocks"
    __table_args__ = (
        UniqueConstraint("page_id", "ordinal"),
        CheckConstraint("ordinal >= 0", name="ordinal"),
        CheckConstraint("span_start >= 0 AND span_end > span_start", name="span"),
        CheckConstraint("kind IN ('heading','paragraph','pdf_fallback')", name="kind"),
    )
    id: Mapped[str] = mapped_column(String(128), primary_key=True)
    page_id: Mapped[str] = mapped_column(ForeignKey("source_pages.id"))
    ordinal: Mapped[int] = mapped_column(Integer)
    kind: Mapped[str] = mapped_column(String(16))
    span_start: Mapped[int] = mapped_column(Integer)
    span_end: Mapped[int] = mapped_column(Integer)
    citation_id: Mapped[str] = mapped_column(String(128), unique=True)


class TutorSessionRow(Base):
    __tablename__ = "tutor_sessions"
    __table_args__ = (UniqueConstraint("owner_uid", "idempotency_key"),)
    id: Mapped[str] = mapped_column(String(128), primary_key=True)
    owner_uid: Mapped[str] = mapped_column(String(128), index=True)
    revision_id: Mapped[str] = mapped_column(ForeignKey("source_revisions.id"))
    scope: Mapped[dict] = mapped_column(JSON)
    mode: Mapped[str] = mapped_column(String(32))
    idempotency_key: Mapped[str] = mapped_column(String(128))
    fingerprint: Mapped[str] = mapped_column(String(64))
    response: Mapped[dict] = mapped_column(JSON)
    created_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), server_default=func.now())


class TutorTurnRow(Base):
    __tablename__ = "tutor_turns"
    __table_args__ = (UniqueConstraint("session_id", "idempotency_key"),)
    id: Mapped[str] = mapped_column(String(128), primary_key=True)
    session_id: Mapped[str] = mapped_column(ForeignKey("tutor_sessions.id"), index=True)
    idempotency_key: Mapped[str] = mapped_column(String(128))
    fingerprint: Mapped[str] = mapped_column(String(64))
    response: Mapped[dict] = mapped_column(JSON)
    events: Mapped[list] = mapped_column(JSON)
    usage: Mapped[dict] = mapped_column(JSON)
    created_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), server_default=func.now())


@lru_cache(maxsize=4)
def pdf_texts(data: bytes) -> tuple[str, ...]:
    """Only bounded, approved local PDFs enter this parser; never uploaded student files."""
    if not data or len(data) > MAX_PDF_BYTES or not data.startswith(b"%PDF-"):
        raise ValueError("invalid PDF")
    reader = PdfReader(BytesIO(data), strict=True)
    root = reader.trailer["/Root"]
    if (
        reader.is_encrypted
        or any(k in root for k in ("/OpenAction", "/AA", "/AcroForm"))
        or root.get("/Names")
        or not 1 <= len(reader.pages) <= 10
    ):
        raise ValueError("unsupported PDF")
    if any(p.get("/Annots") or p.get("/AA") for p in reader.pages):
        raise ValueError("active PDF content")
    return tuple(p.extract_text() for p in reader.pages)


def checked_pdf(revision: RevisionRow) -> tuple[str, ...]:
    try:
        if not revision.approved or digest(revision.pdf_bytes) != revision.source_sha256:
            raise ValueError("source mismatch")
        texts = pdf_texts(revision.pdf_bytes)
        if len(texts) != revision.pdf_page_count:
            raise ValueError("page count mismatch")
        return texts
    except Exception:
        raise ApiError(503, ErrorCode.dependency_unavailable, "Source asset unavailable.") from None


def checked_page(revision: RevisionRow, page: PageRow) -> None:
    texts = checked_pdf(revision)
    if (
        page.revision_id != revision.id
        or not 0 <= page.pdf_page_index < len(texts)
        or texts[page.pdf_page_index] != page.original_text
        or digest(page.original_text) != page.text_sha256
    ):
        raise ApiError(503, ErrorCode.dependency_unavailable, "Source page unavailable.")
