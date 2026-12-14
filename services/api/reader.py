"""Authenticated, bounded demonstration catalogue on the S1 routes."""

from typing import Annotated, Literal
from unicodedata import normalize

from fastapi import Query, Request, Response
from fastapi.responses import FileResponse
from sqlalchemy import select
from sqlalchemy.orm import Session, defer

from services.api.catalog import Cursor, Limit
from services.api.practice_bank import chapters_with_practice
from services.api.requests import DB, User, missing
from services.api.grounding import Evidence, asset_path, make_citation, verify_citation
from services.api.responses import ApiError, envelope
from services.api.schemas import ErrorCode, Grade, Id, Scope
from services.api.rights import (
    display_terms,
    full_pages,
    learner_copy,
    may_download_pdf,
    pdf_linked,
    may_offline,
    presented,
    student_visible,
)
from services.api.reference import grade_of
from services.api.sources import (
    BlockRow,
    ChapterRow,
    IssuedCitationRow,
    PageRow,
    RevisionRow,
    TutorSessionRow,
    TutorTurnRow,
    blob_path,
    safe_path,
    checked_page,
    checked_pdf,
)


def candidates():
    """Revisions that could be visible; the grant check (student_visible) is applied to each."""
    return select(RevisionRow).where(
        RevisionRow.approved.is_(True), RevisionRow.technical_status == "technically_validated"
    )


def revision(db: Session, book_id: str, revision_id: str | None) -> RevisionRow:
    query = candidates().where(RevisionRow.book_id == book_id)
    if revision_id is not None:
        query = query.where(RevisionRow.id == revision_id)
    # Every candidate is checked (a book has a handful of revisions), in a fixed order.
    rows = [r for r in db.scalars(query.order_by(RevisionRow.id)) if student_visible(r)]
    if not rows:
        missing()
    if len(rows) != 1:
        raise ApiError(409, ErrorCode.version_mismatch, "Select an exact source revision.")
    return rows[0]


def chapter(
    db: Session, chapter_id: str, revision_id: str | None
) -> tuple[ChapterRow, RevisionRow]:
    row = db.get(ChapterRow, chapter_id)
    if row is None:
        missing()
    r = db.get(RevisionRow, row.revision_id)
    if r is None or not student_visible(r) or (revision_id is not None and revision_id != r.id):
        missing()
    return row, r


def scope_for(r: RevisionRow, chapters: list[str]) -> Scope:
    return Scope(
        grade=int(r.grade_id.removeprefix("grade-")),
        medium=r.medium,
        track="general_secondary",
        edition_id=r.edition_id,
        book_id=r.book_id,
        revision_id=r.id,
        chapter_ids=chapters,
    )


def validate_scope(db: Session, scope: Scope) -> tuple[RevisionRow, Scope]:
    r = revision(db, scope.book_id, scope.revision_id)
    if (
        scope.edition_id != r.edition_id
        or scope.medium != r.medium
        or grade_of(scope.grade) != r.grade_id
    ):
        missing()
    chapters = scope.chapter_ids
    if chapters is not None:  # None: the whole book (flagship 4.1), same revision checks
        if len(set(chapters)) != len(chapters):
            missing()
        rows = db.scalars(
            select(ChapterRow.id).where(ChapterRow.id.in_(chapters), ChapterRow.revision_id == r.id)
        ).all()
        if set(rows) != set(chapters):
            missing()
    if scope.page_id is not None:
        page = db.get(PageRow, scope.page_id)
        if (
            page is None
            or page.revision_id != r.id
            or (chapters is not None and page.chapter_id not in chapters)
        ):
            missing()
        require_full_pages(r)
    return r, scope.model_copy(update={"revision_id": r.id})


# ponytail: the selected chapters' blocks are loaded per question; a chapter of a real book is
# a few hundred blocks. Scope retrieval to the vector index first if scopes grow past this.
MAX_SCOPE_BLOCKS = 2000


def evidence(
    db: Session, r: RevisionRow, chapter_ids: list[str] | None, page_id: str | None = None
) -> list[Evidence]:
    """The scope's blocks; `chapter_ids` None is the whole book (the largest book in the
    corpus has under MAX_SCOPE_BLOCKS blocks)."""
    query = (
        select(ChapterRow, PageRow, BlockRow)
        .join(PageRow, PageRow.chapter_id == ChapterRow.id)
        .join(BlockRow, BlockRow.page_id == PageRow.id)
        .where(ChapterRow.revision_id == r.id)
    )
    if chapter_ids is not None:
        query = query.where(ChapterRow.id.in_(chapter_ids))
    if page_id is not None:
        query = query.where(PageRow.id == page_id)
    rows = db.execute(
        query.order_by(PageRow.pdf_page_index, BlockRow.ordinal).limit(MAX_SCOPE_BLOCKS + 1)
    ).all()
    if len(rows) > MAX_SCOPE_BLOCKS:
        raise ApiError(503, ErrorCode.dependency_unavailable, "Source exceeds scope limits.")
    return [Evidence(r, c, p, b) for c, p, b in rows]


def official(r: RevisionRow) -> bool:
    return r.source_kind == "official_pdf"


def status(r: RevisionRow) -> dict:
    """Honest labels: a real book is unverified OCR awaiting review, never 'mock'."""
    if official(r):
        return dict(origin_url=r.origin_url, provenance_status="unverified")
    return dict(origin_url=None, provenance_status="mock")


def attribution(r: RevisionRow) -> str | None:
    terms = display_terms(r)
    return terms.attribution if terms else None


def require_full_pages(r: RevisionRow) -> None:
    """Whole pages and sections are shown only under a grant allowing it; otherwise only
    limited excerpts (citations) are."""
    if not full_pages(r):
        missing()


def page_payload(r: RevisionRow, p: PageRow) -> dict:
    checked_page(r, p)
    return dict(
        attribution=attribution(r),
        id=p.id,
        book_id=r.book_id,
        edition_id=r.edition_id,
        revision_id=r.id,
        source_kind=r.source_kind,
        pdf_page_index=p.pdf_page_index,
        printed_page_label=p.printed_page_label,
        original_text=p.original_text,
        text_sha256=p.text_sha256,
        source_sha256=r.source_sha256,
        **status(r),
        extraction_method=p.extraction_method,
        extraction_confidence=p.confidence,
        representation=p.representation,
        # The page image is drawn from the whole PDF on the device: an official book's from
        # NCTB's own download, anything else only when this API may send the PDF.
        pdf_asset_path=asset_path(r) if pdf_linked(r) else None,
        offset_unit="unicode_code_points",
    )


def book_payload(r: RevisionRow) -> dict:
    return dict(
        id=r.book_id,
        subject_id=r.subject_id,
        title=r.title,
        edition_id=r.edition_id,
        edition_year=r.edition_year,
        grades=[int(r.grade_id.removeprefix("grade-"))],
        medium=r.medium,
        track="general_secondary",
        source_sha256=r.source_sha256,
        **status(r),
        rights_status=(
            "synthetic"
            if not official(r)
            # The learner's own copy: offline text from here, the PDF from NCTB.
            else "learner_copy"
            if learner_copy(r)
            # The app keeps a book offline as its records plus the original PDF.
            else "rehosting_authorized"
            if may_offline(r) and may_download_pdf(r)
            else "unknown"
        ),
        ingestion_status="review_required" if official(r) else "mock",
        pdf_page_count=r.pdf_page_count,
        revision_id=r.id,
    )


def chapter_payloads(db: Session, r: RevisionRow, chapters) -> list[dict]:
    available = chapters_with_practice(db, r, [c.id for c in chapters])
    return [
        dict(
            id=c.id,
            book_id=r.book_id,
            title=c.title,
            order=c.ordinal,
            mapping_status="review_required" if official(r) else "mock",
            revision_id=r.id,
            has_practice_questions=c.id in available,
        )
        for c in chapters
    ]


def sections_of(db: Session, r: RevisionRow, c: ChapterRow) -> list[dict]:
    """A chapter's sections with their blocks; each block's text is its verified quote."""
    records = evidence(db, r, [c.id])
    pages = {}
    values = []
    credit = attribution(r)
    for e in records:
        citation = verify_citation(make_citation(e), records, scope_for(r, [c.id]))
        p, b = e.page, e.block
        if p.id not in pages:
            item = dict(
                id=p.section_id,
                chapter_id=c.id,
                title=p.section_title,
                source_page_ids=[p.id],
                revision_id=r.id,
                attribution=credit,
                source_kind=r.source_kind,
                blocks=[],
            )
            pages[p.id] = item
            values.append(item)
        pages[p.id]["blocks"].append(
            dict(
                id=b.id,
                order=b.ordinal,
                kind=b.kind,
                text=citation.quote,
                source_page_id=p.id,
                span_start=b.span_start,
                span_end=b.span_end,
                citation_id=b.citation_id,
            )
        )
    return values


def page_result(request, values, cursor, limit):
    offset = int(cursor)
    return envelope(
        request,
        {
            "items": values[offset : offset + limit],
            "next_cursor": str(offset + limit) if len(values) > offset + limit else None,
        },
    )


# ponytail: the grant check runs per revision in Python, so the catalogue is filtered after the
# query; fine for hundreds of revisions, move it into SQL if the catalogue grows past that.
def visible_revisions(db: Session, grade: int, medium: str, edition_id: str) -> list[RevisionRow]:
    """A version lists its own-language books and every official file NCTB lists under it: one
    file serves both versions for Bangla literature, English For Today and others, and its
    `medium` is the language of its text, not the version."""
    from services.api.nctb_links import catalogue

    group = str(grade) if grade <= 8 else "9-10"
    listed = [f"nctb-2026-{b['token']}" for b in catalogue()["books"]
              if b["grade"] == group and b["version"] == medium]  # fmt: skip
    rows = db.scalars(
        candidates()
        .options(defer(RevisionRow.pdf_bytes))
        .where(
            RevisionRow.grade_id == grade_of(grade),
            (RevisionRow.medium == medium) | RevisionRow.book_id.in_(listed),
            RevisionRow.edition_id == edition_id,
        )
        .order_by(RevisionRow.book_id, RevisionRow.id)
    )
    return [r for r in rows if student_visible(r)]


def list_editions(request: Request, _: User, db: DB, cursor: Cursor = "0", limit: Limit = 20):
    visible = {
        (r.edition_year, r.edition_id)
        for r in db.scalars(candidates().options(defer(RevisionRow.pdf_bytes)))
        if student_visible(r)
    }
    return page_result(
        request,
        [{"id": eid, "year": year} for year, eid in sorted(visible, key=lambda e: (-e[0], e[1]))],
        cursor,
        limit,
    )


def search_pages(
    request: Request,
    _: User,
    db: DB,
    book_id: Id,
    revision_id: Annotated[Id, Query()],
    q: Annotated[str, Query(min_length=2, max_length=120)],
    cursor: Cursor = "0",
    limit: Limit = 20,
):
    r = revision(db, book_id, revision_id)
    # Search would reveal where words occur, even if it returned no quotes.
    require_full_pages(r)
    needle = normalize("NFC", q.strip())
    if len(needle) < 2 or "\x00" in needle:
        raise ApiError(422, ErrorCode.validation_error, "Enter at least two searchable characters.")
    offset = int(cursor)
    rows = db.scalars(
        select(PageRow)
        .where(
            PageRow.revision_id == r.id, PageRow.original_text.icontains(needle, autoescape=True)
        )
        .order_by(PageRow.pdf_page_index)
        .offset(offset)
        .limit(limit + 1)
    ).all()
    # Verify every returned anchor against the source before exposing it.
    items = []
    for page in rows[:limit]:
        checked_page(r, page)
        items.append(
            dict(
                page_id=page.id,
                chapter_id=page.chapter_id,
                section_id=page.section_id,
                printed_page_label=page.printed_page_label,
            )
        )
    return envelope(
        request,
        {"items": items, "next_cursor": str(offset + limit) if len(rows) > limit else None},
    )


def list_subjects(
    request: Request,
    _: User,
    db: DB,
    grade: Grade,
    medium: Literal["bangla", "english"],
    edition_id: Id,
    cursor: Cursor = "0",
    limit: Limit = 20,
):
    visible = visible_revisions(db, grade, medium, edition_id)
    subjects = sorted({(r.subject_id, r.subject_title) for r in visible})
    rows = subjects[int(cursor) : int(cursor) + limit + 1]
    values = [
        {"id": sid, "title": title, "provenance_status": "mock"} for sid, title in rows[:limit]
    ]
    return envelope(
        request,
        {"items": values, "next_cursor": str(int(cursor) + limit) if len(rows) > limit else None},
    )


def list_books(
    request: Request,
    _: User,
    db: DB,
    grade: Grade,
    medium: Literal["bangla", "english"],
    edition_id: Id,
    cursor: Cursor = "0",
    limit: Limit = 20,
):
    rows = visible_revisions(db, grade, medium, edition_id)[int(cursor) : int(cursor) + limit + 1]
    return envelope(
        request,
        {
            "items": [book_payload(r) for r in rows[:limit]],
            "next_cursor": str(int(cursor) + limit) if len(rows) > limit else None,
        },
    )


def list_chapters(
    request: Request,
    _: User,
    db: DB,
    book_id: Id,
    revision_id: Id | None = None,
    cursor: Cursor = "0",
    limit: Limit = 20,
):
    r = revision(db, book_id, revision_id)
    rows = db.scalars(
        select(ChapterRow)
        .where(ChapterRow.revision_id == r.id)
        .order_by(ChapterRow.ordinal)
        .offset(int(cursor))
        .limit(limit + 1)
    ).all()
    return envelope(
        request,
        {
            "items": chapter_payloads(db, r, rows[:limit]),
            "next_cursor": str(int(cursor) + limit) if len(rows) > limit else None,
        },
    )


def list_sections(
    request: Request,
    _: User,
    db: DB,
    chapter_id: Id,
    revision_id: Id | None = None,
    cursor: Cursor = "0",
    limit: Limit = 20,
):
    c, r = chapter(db, chapter_id, revision_id)
    require_full_pages(r)
    values = sections_of(db, r, c)
    return page_result(request, values, cursor, limit)


def get_page(request: Request, _: User, db: DB, page_id: Id, revision_id: Id | None = None):
    p = db.get(PageRow, page_id)
    if p is None:
        missing()
    _, r = chapter(db, p.chapter_id, revision_id)
    require_full_pages(r)
    return envelope(request, page_payload(r, p))


def get_citation(
    request: Request, user: User, db: DB, citation_id: Id, revision_id: Id | None = None
):
    b = db.scalar(select(BlockRow).where(BlockRow.citation_id == citation_id))
    if b is None:
        missing()
    p = db.get(PageRow, b.page_id)
    c, r = chapter(db, p.chapter_id, revision_id)
    if not full_pages(r) and not issued_to(db, user.uid, r.id, citation_id):
        # Only excerpts are permitted: a learner opens the citations they were given, so
        # predictable IDs cannot be walked to read the book piece by piece.
        missing()
    e = Evidence(r, c, p, b)
    citation = verify_citation(make_citation(e), [e], scope_for(r, [c.id]))
    terms = display_terms(r)
    if terms.max_excerpt_chars is not None and len(citation.quote) > terms.max_excerpt_chars:
        missing()  # longer than the permitted excerpt: the learner reads the page instead
    return envelope(request, presented(citation, r).model_dump(mode="json"))


def issued_to(db: Session, uid: str, revision_id: str, citation_id: str) -> bool:
    return (
        db.scalar(
            select(IssuedCitationRow.turn_id)
            .join(TutorTurnRow, TutorTurnRow.id == IssuedCitationRow.turn_id)
            .join(TutorSessionRow, TutorSessionRow.id == TutorTurnRow.session_id)
            .where(
                IssuedCitationRow.owner_uid == uid,
                IssuedCitationRow.citation_id == citation_id,
                IssuedCitationRow.revision_id == revision_id,
                TutorSessionRow.owner_uid == uid,
            )
            .limit(1)
        )
        is not None
    )


def revision_availability(request: Request, _: User, db: DB, revision_id: Id):
    """Is this exact revision still available to this learner, and may a copy of it stay
    on their device? Answered for any ID alike: an unknown revision reads as unavailable."""
    r = db.get(RevisionRow, revision_id)
    available = r is not None and student_visible(r)
    return envelope(
        request,
        dict(
            revision_id=revision_id,
            available=available,
            offline_copy=available and may_offline(r) and pdf_linked(r),
        ),
    )


def source_pdf(request: Request, _: User, db: DB, book_id: Id, revision_id: Annotated[Id, Query()]):
    r = revision(db, book_id, revision_id)
    if not may_download_pdf(r):
        missing()  # the whole file may not leave the server
    checked_pdf(r)
    headers = {
        "Content-Disposition": 'inline; filename="'
        + ("book.pdf" if official(r) else "demonstration-content.pdf")
        + '"',
        "X-Source-SHA256": r.source_sha256,
        "X-Data-Status": "unverified" if official(r) else "mock",
        "Content-Security-Policy": "sandbox; default-src 'none'",
    }
    if r.pdf_store == "blob":
        # Verified against its hash by checked_pdf; streamed rather than held in memory.
        return FileResponse(
            (
                safe_path(r.source_sha256)
                if safe_path(r.source_sha256).exists()
                else blob_path(r.source_sha256)
            ),
            media_type="application/pdf",
            headers=headers,
        )
    return Response(r.pdf_bytes, media_type="application/pdf", headers=headers)


MAX_PACK_PAGES = 400  # ponytail: one response per revision; stream or page it for larger books


def offline_pack(
    request: Request, _: User, db: DB, book_id: Id, revision_id: Annotated[Id, Query()]
):
    """Every record needed to read one exact revision without a connection, in one
    response, shaped as the app stores it. Each citation is verified like getCitation."""
    r = revision(db, book_id, revision_id)
    if not may_offline(r):
        missing()  # a pack puts whole pages on the device: redistribution and full pages
    checked_pdf(r)
    chapters = db.scalars(
        select(ChapterRow).where(ChapterRow.revision_id == r.id).order_by(ChapterRow.ordinal)
    ).all()
    pages = db.scalars(
        select(PageRow).where(PageRow.revision_id == r.id).limit(MAX_PACK_PAGES + 1)
    ).all()
    if len(pages) > MAX_PACK_PAGES:
        raise ApiError(503, ErrorCode.dependency_unavailable, "Book too large for one pack.")
    sections, citations = {}, {}
    for c in chapters:
        sections[c.id] = sections_of(db, r, c)
        for e in evidence(db, r, [c.id]):
            citation = verify_citation(make_citation(e), [e], scope_for(r, [c.id]))
            citations[citation.id] = presented(citation, r).model_dump(mode="json")
    return envelope(
        request,
        dict(
            book=book_payload(r),
            chapters=chapter_payloads(db, r, chapters),
            sections=sections,
            pages={p.id: page_payload(r, p) for p in pages},
            citations=citations,
        ),
    )


def capabilities(request: Request, _: User, db: DB):
    """What this deployment actually offers: the tutor only with a configured provider, and
    the curriculum as demonstration data, a rights-visible subset, or empty."""
    if request.app.state.demo_enabled:
        status = "mock"
    else:
        visible = any(student_visible(r) for r in db.scalars(candidates()))
        status = "verified_subset" if visible else "empty"
    return envelope(
        request,
        dict(
            catalog=True,
            tutor=request.app.state.tutor_provider is not None,
            assessments=True,
            analytics=False,
            image_upload=False,
            jev_mode="off",
            curriculum_status=status,
            tutor_modes=tutor_modes(request.app.state.tutor_provider),
        ),
    )


LEGACY_MODES = ("guided_lesson", "hint", "practice_review", "exam_review", "remediate",
                "compare_chapters")  # fmt: skip


def tutor_modes(provider) -> list[dict]:
    """Every mode the session schema accepts, and whether this server offers it. The seven
    learning modes are built on the verified-excerpt path; the paid live provider does not
    apply them yet, so with it only Explain is offered. Legacy values are never offered."""
    from services.api.schemas import LEARNING_MODES

    tutor = provider is not None
    learning = tutor and not getattr(provider, "external", False)
    return (
        [{"id": "explain", "available": tutor}]
        + [{"id": m, "available": learning} for m in LEARNING_MODES]
        + [{"id": m, "available": False} for m in LEGACY_MODES]
    )


HANDLERS = dict(
    listEditions=list_editions,
    searchBookPages=search_pages,
    listSubjects=list_subjects,
    listBooks=list_books,
    listChapters=list_chapters,
    listSections=list_sections,
    getSourcePage=get_page,
    getCitation=get_citation,
    getRevisionAvailability=revision_availability,
    getCapabilities=capabilities,
    getOfflinePack=offline_pack,
)
