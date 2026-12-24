"""Revision-scoped source records. PostgreSQL owns text and lineage. A small fixture keeps its
PDF bytes inline; a real book's PDF lives in a content-addressed file store (BLOB_DIR), named
by its SHA-256 and re-verified against it before anything is served."""

import hashlib
import os
import re
from datetime import datetime
from functools import lru_cache
from io import BytesIO
from pathlib import Path

from pypdf import PdfReader
from sqlalchemy import (
    JSON,
    Boolean,
    CheckConstraint,
    DateTime,
    ForeignKey,
    ForeignKeyConstraint,
    Index,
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
MAX_BOOK_PAGES = 2000
# Set from settings by create_app; None means no blob-stored book can be served.
BLOB_DIR: Path | None = None


def digest(value: str | bytes) -> str:
    return hashlib.sha256(value.encode("utf-8") if isinstance(value, str) else value).hexdigest()


class RevisionRow(Base):
    __tablename__ = "source_revisions"
    __table_args__ = (
        UniqueConstraint("book_id", "edition_id", "id"),
        CheckConstraint("pdf_page_count BETWEEN 1 AND 2000", name="page_count"),
        # Small fixtures keep their PDF inline; real books live in the content-addressed store.
        CheckConstraint(
            "(pdf_store = 'inline' AND pdf_bytes IS NOT NULL AND octet_length(pdf_bytes) <= 262144)"
            " OR (pdf_store = 'blob' AND pdf_bytes IS NULL)",
            name="pdf_storage",
        ),
        CheckConstraint("edition_year BETWEEN 2000 AND 2100", name="edition_year"),
        CheckConstraint("medium IN ('bangla', 'english')", name="medium"),
        CheckConstraint(
            "source_kind IN ('synthetic_fixture', 'official_pdf', 'learner_import')",
            name="source_kind",
        ),
        CheckConstraint(
            "technical_status IN ('discovered', 'downloaded', 'extracted', 'needs_review',"
            " 'technically_validated')",
            name="technical_status",
        ),
        # pdf_text: page text equals the PDF's own text layer. ocr: text came from OCR of scans.
        # authored: the exact source text of a self-authored book (its PDF is a rendering of it).
        CheckConstraint("text_source IN ('pdf_text', 'ocr', 'authored')", name="text_source"),
        CheckConstraint(
            "text_source IN ('ocr', 'authored') OR pdf_store = 'inline'", name="text_layer_inline"
        ),
        CheckConstraint(
            "source_kind = 'synthetic_fixture' OR origin_url IS NOT NULL", name="origin"
        ),
    )
    id: Mapped[str] = mapped_column(String(128), primary_key=True)
    book_id: Mapped[str] = mapped_column(String(128), index=True)
    edition_id: Mapped[str] = mapped_column(String(128))
    edition_year: Mapped[int] = mapped_column(Integer, default=2026, server_default="2026")
    grade_id: Mapped[str] = mapped_column(ForeignKey("grades.id"))
    subject_id: Mapped[str] = mapped_column(String(128))
    subject_title: Mapped[str] = mapped_column(String(200))
    title: Mapped[str] = mapped_column(String(200))
    medium: Mapped[str] = mapped_column(String(16))
    source_sha256: Mapped[str] = mapped_column(String(64))
    pdf_page_count: Mapped[int] = mapped_column(Integer)
    pdf_bytes: Mapped[bytes | None] = mapped_column(LargeBinary, nullable=True)
    pdf_store: Mapped[str] = mapped_column(String(16), default="inline", server_default="inline")
    source_kind: Mapped[str] = mapped_column(
        String(32), default="synthetic_fixture", server_default="synthetic_fixture"
    )
    text_source: Mapped[str] = mapped_column(
        String(16), default="pdf_text", server_default="pdf_text"
    )
    origin_url: Mapped[str | None] = mapped_column(String(500), nullable=True)
    # Publication switch. A revision reaches learners only when it is also technically
    # validated and a current grant allows display (services.api.rights).
    approved: Mapped[bool] = mapped_column(Boolean, default=False)
    # Technical quality and legal authorisation are separate dimensions: an accurate book is
    # not thereby licensed, and a licensed book is not thereby accurate.
    technical_status: Mapped[str] = mapped_column(
        String(32), default="needs_review", server_default="needs_review"
    )


# The team's own books are validated by construction; their rights are grants
# (services.api.rights.self_authored), like every other book's.
SELF_AUTHORED = dict(technical_status="technically_validated")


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
    __table_args__ = (
        UniqueConstraint("owner_uid", "idempotency_key"),
        Index("ix_tutor_sessions_owner_updated", "owner_uid", "updated_at"),  # history list
    )
    id: Mapped[str] = mapped_column(String(128), primary_key=True)
    owner_uid: Mapped[str] = mapped_column(String(128), index=True)
    revision_id: Mapped[str] = mapped_column(ForeignKey("source_revisions.id"))
    scope: Mapped[dict] = mapped_column(JSON)
    mode: Mapped[str] = mapped_column(String(32))
    idempotency_key: Mapped[str] = mapped_column(String(128))
    fingerprint: Mapped[str] = mapped_column(String(64))
    response: Mapped[dict] = mapped_column(JSON)
    created_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), server_default=func.now())
    # R-03 conversations: a learner-chosen title, last activity, and a deletion mark (content
    # is purged at deletion; see services/api/conversations.py).
    title: Mapped[str | None] = mapped_column(String(120))
    updated_at: Mapped[datetime | None] = mapped_column(DateTime(timezone=True))
    deleted_at: Mapped[datetime | None] = mapped_column(DateTime(timezone=True))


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
    # R-03: the learner's own question (shown in history), and how the turn was asked.
    question: Mapped[str | None] = mapped_column(Text)
    language: Mapped[str | None] = mapped_column(String(8))
    mode: Mapped[str | None] = mapped_column(String(32))
    follow_up_to: Mapped[str | None] = mapped_column(String(128))


class IssuedCitationRow(Base):
    """A citation shown to one learner in one tutor turn. Where only excerpts are permitted,
    a learner can open a citation only if it was issued to them, so citation IDs cannot be
    enumerated to read a book piece by piece; the rows also meter the daily allowance."""

    __tablename__ = "issued_citations"
    __table_args__ = (
        Index("ix_issued_citations_owner_citation", "owner_uid", "citation_id"),
        Index("ix_issued_citations_owner_revision", "owner_uid", "revision_id", "issued_at"),
    )
    # Issuance belongs to its turn: deleting the turn deletes it.
    turn_id: Mapped[str] = mapped_column(
        ForeignKey("tutor_turns.id", ondelete="CASCADE"), primary_key=True
    )
    citation_id: Mapped[str] = mapped_column(String(128), primary_key=True)
    owner_uid: Mapped[str] = mapped_column(String(128))
    revision_id: Mapped[str] = mapped_column(String(128))
    quote_chars: Mapped[int] = mapped_column(Integer)
    issued_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), server_default=func.now())


class ReviewRow(Base):
    """Append-only audit trail of human review: page decisions and changes to a revision's
    technical status or rights. Never edits the PDF or the stored OCR text."""

    __tablename__ = "source_reviews"
    __table_args__ = (
        CheckConstraint(
            "action IN ('page_accept', 'page_correct', 'page_exclude', 'authorize')",
            name="action",
        ),
        CheckConstraint("(action = 'authorize') = (pdf_page_index IS NULL)", name="page_scope"),
        CheckConstraint("(action = 'page_correct') = (correction IS NOT NULL)", name="correction"),
        CheckConstraint("role IS NULL OR role IN ('first', 'second', 'adjudicator')", name="role"),
    )
    id: Mapped[int] = mapped_column(Integer, primary_key=True, autoincrement=True)
    revision_id: Mapped[str] = mapped_column(ForeignKey("source_revisions.id"), index=True)
    pdf_page_index: Mapped[int | None] = mapped_column(Integer, nullable=True)
    # The reviewer's assignment for this page, when the page was assigned.
    role: Mapped[str | None] = mapped_column(String(16), nullable=True)
    # The page text the reviewer saw; a decision about other text is never applied.
    page_text_sha256: Mapped[str | None] = mapped_column(String(64), nullable=True)
    reviewer: Mapped[str] = mapped_column(String(200))
    action: Mapped[str] = mapped_column(String(32))
    correction: Mapped[str | None] = mapped_column(Text, nullable=True)
    changes: Mapped[dict | None] = mapped_column(JSON, nullable=True)
    note: Mapped[str | None] = mapped_column(Text, nullable=True)
    created_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), server_default=func.now())


class AssignmentRow(Base):
    """Who reviews which page in which role. With assignments, only the assigned person may
    record a decision in that role, and the roles on one page are held by different people."""

    __tablename__ = "review_assignments"
    __table_args__ = (
        UniqueConstraint(
            "revision_id", "pdf_page_index", "role", name="uq_review_assignments_page_role"
        ),
        UniqueConstraint(
            "revision_id", "pdf_page_index", "reviewer", name="uq_review_assignments_page_reviewer"
        ),
        CheckConstraint("role IN ('first', 'second', 'adjudicator')", name="role"),
    )
    id: Mapped[int] = mapped_column(Integer, primary_key=True, autoincrement=True)
    revision_id: Mapped[str] = mapped_column(ForeignKey("source_revisions.id"), index=True)
    pdf_page_index: Mapped[int] = mapped_column(Integer)
    reviewer: Mapped[str] = mapped_column(String(200))
    role: Mapped[str] = mapped_column(String(16))
    stage: Mapped[str] = mapped_column(String(64))
    assigned_by: Mapped[str] = mapped_column(String(200))
    assigned_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True), server_default=func.now()
    )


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
    # Stored pages must equal this text exactly. pypdf 7 dropped the final newline that 6 wrote,
    # so end every page with one. A page stored with pypdf 6 stays valid if its text ended in
    # newlines, as the demonstration book's does; any other mismatch is still refused (503).
    return tuple(p.extract_text().rstrip("\n") + "\n" for p in reader.pages)


def blob_path(sha256: str) -> Path:
    if BLOB_DIR is None or not re.fullmatch(r"[0-9a-f]{64}", sha256):
        raise ValueError("no blob store")
    return BLOB_DIR / sha256[:2] / f"{sha256}.pdf"


def safe_path(sha256: str) -> Path:
    """Sanitized derivative of an official file that fails the safety check as published."""
    p = blob_path(sha256)
    return p.with_name(f"{sha256}.safe.pdf")


def _write(path: Path, data: bytes) -> None:
    if not path.exists():
        path.parent.mkdir(parents=True, exist_ok=True)
        tmp = path.with_suffix(f".{os.getpid()}.part")
        tmp.write_bytes(data)
        tmp.replace(path)


def store_blob(data: bytes, safe: bytes | None = None) -> str:
    """Write a checked book PDF under its SHA-256 (atomic; idempotent). Returns the hash.

    `safe`: a copy of `data` with only the form/widget objects removed (same pages), for an
    official file the safety check refuses. The revision keeps the OFFICIAL file's hash, so
    the learner-library and rights matching still bind to the file the learner holds; the
    safe copy is what is parsed and served."""
    if safe is None:
        check_book_pdf(data)
    elif check_book_pdf(safe) != len(PdfReader(BytesIO(data)).pages):
        raise ValueError("sanitized copy has a different page count")
    sha = digest(data)
    _write(blob_path(sha), data)
    if safe is not None:
        _write(safe_path(sha), safe)
    return sha


MAX_FORM_NODES = 5000
INERT_ACTIONS = (None, "/URI", "/GoTo")


def active_form(root) -> bool:
    """True unless the PDF's interactive form (if any) is inert. Two official NCTB books carry an
    `/AcroForm` with plain fields that only draw. A form is refused when it has XFA, a calculation
    order, or any field with additional actions (scripts on keystroke, focus, calculation, …) or
    an action other than a link; a field tree too large or too deep to walk is refused too."""
    form = root.get("/AcroForm")
    if form is None:
        return False
    form = form.get_object()
    if not hasattr(form, "get") or "/XFA" in form or "/CO" in form:
        return True
    stack, walked = list(form.get("/Fields") or []), 0
    while stack:
        walked += 1
        if walked > MAX_FORM_NODES:
            return True
        field = stack.pop().get_object()
        if not hasattr(field, "get") or "/AA" in field:
            return True
        action = field.get("/A")
        if action is not None and action.get_object().get("/S") not in INERT_ACTIONS:
            return True
        stack.extend(field.get("/Kids") or [])
    return False


def check_book_pdf(data: bytes) -> int:
    """A real book PDF: not encrypted, no scripts, launches, active forms or embedded files. Page
    links, view settings and inert form fields are allowed. Returns the page count."""
    if not data.startswith(b"%PDF-"):
        raise ValueError("invalid PDF")
    reader = PdfReader(BytesIO(data))
    if reader.is_encrypted:
        raise ValueError("encrypted PDF")
    root = reader.trailer["/Root"]
    names = root.get("/Names")
    if (
        "/AA" in root
        or active_form(root)
        or (names and any(k in names.get_object() for k in ("/JavaScript", "/EmbeddedFiles")))
    ):
        raise ValueError("active PDF content")
    action = root.get("/OpenAction")
    if action is not None and hasattr(action.get_object(), "get") and action.get_object().get("/S"):
        raise ValueError("active PDF content")  # a view destination is fine; an action is not
    for page in reader.pages:
        if "/AA" in page:
            raise ValueError("active PDF content")
        for annot in page.get("/Annots") or []:
            act = annot.get_object().get("/A")
            if act is not None and act.get_object().get("/S") not in (None, "/URI", "/GoTo"):
                raise ValueError("active PDF content")
    if not 1 <= len(reader.pages) <= MAX_BOOK_PAGES:
        raise ValueError("unsupported page count")
    return len(reader.pages)


@lru_cache(maxsize=64)
def _verified_blob(path: str, size: int, mtime_ns: int, sha256: str) -> int:
    """Hash and check each stored file once per version (path, size, mtime)."""
    data = Path(path).read_bytes()
    if digest(data) != sha256:
        raise ValueError("stored PDF does not match its hash")
    safe = safe_path(sha256)
    if not safe.exists():
        return check_book_pdf(data)
    pages = check_book_pdf(safe.read_bytes())
    if pages != len(PdfReader(BytesIO(data)).pages):
        raise ValueError("sanitized copy does not match the official file")
    return pages


def verified_blob(sha256: str) -> int:
    path = blob_path(sha256)
    stat = path.stat()
    return _verified_blob(str(path), stat.st_size, stat.st_mtime_ns, sha256)


def checked_pdf(revision: RevisionRow) -> int:
    """The revision's PDF is approved, matches its SHA-256 and has the recorded page count."""
    try:
        if not revision.approved:
            raise ValueError("not approved")
        # Anything not explicitly blob-stored gets the strict inline checks.
        if revision.pdf_store != "blob":
            if digest(revision.pdf_bytes) != revision.source_sha256:
                raise ValueError("source mismatch")
            pages = len(pdf_texts(revision.pdf_bytes))
        else:
            pages = verified_blob(revision.source_sha256)
        if pages != revision.pdf_page_count:
            raise ValueError("page count mismatch")
        return pages
    except Exception:
        raise ApiError(503, ErrorCode.dependency_unavailable, "Source asset unavailable.") from None


def checked_page(revision: RevisionRow, page: PageRow) -> None:
    """The page belongs to this verified revision and its text is unchanged. Text taken from the
    PDF's text layer must still equal it; OCR text is held to its recorded hash."""
    checked_pdf(revision)
    ok = (
        page.revision_id == revision.id
        and 0 <= page.pdf_page_index < revision.pdf_page_count
        and digest(page.original_text) == page.text_sha256
    )
    # OCR and authored text are held to their recorded hash; anything else (pdf_text or an
    # unknown value) must still equal the PDF's own text layer.
    if ok and revision.text_source not in ("ocr", "authored"):
        ok = pdf_texts(revision.pdf_bytes)[page.pdf_page_index] == page.original_text
    if not ok:
        raise ApiError(503, ErrorCode.dependency_unavailable, "Source page unavailable.")
