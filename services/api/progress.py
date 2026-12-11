"""Learning progress: reading events the app records, and a report built from them and
from graded practice. Evidence counts and recency only; no mastery estimate."""

from datetime import datetime

from fastapi import Request
from fastapi.responses import JSONResponse
from sqlalchemy import CheckConstraint, DateTime, ForeignKeyConstraint, String, select
from sqlalchemy.orm import Mapped, mapped_column

from services.api.db import Base
from services.api.practice import (
    AnswerRow,
    AssessmentRow,
    AttemptRow,
    QuestionRow,
    now,
    stamp,
    summaries,
    under_quota,
)
from services.api.reader import chapter
from services.api.requests import DB, User, missing, owner_lock
from services.api.responses import ApiError, envelope
from services.api.schemas import ErrorCode, LearningEventCreate
from services.api.rights import student_visible
from services.api.sources import BlockRow, ChapterRow, PageRow, RevisionRow

MAX_EVENTS_PER_DAY = 500
WEAK_BELOW = 0.6


class LearningEventRow(Base):
    __tablename__ = "learning_events"
    __table_args__ = (
        ForeignKeyConstraint(
            ["chapter_id", "revision_id"], ["source_chapters.id", "source_chapters.revision_id"]
        ),
        CheckConstraint("kind IN ('chapter_opened', 'chapter_completed')", name="kind"),
    )
    owner_uid: Mapped[str] = mapped_column(String(128), primary_key=True)
    event_id: Mapped[str] = mapped_column(String(128), primary_key=True)
    kind: Mapped[str] = mapped_column(String(32))
    book_id: Mapped[str] = mapped_column(String(128))
    revision_id: Mapped[str] = mapped_column(String(128))
    chapter_id: Mapped[str] = mapped_column(String(128))
    created_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), index=True)


def event_payload(e: LearningEventRow, title: str) -> dict:
    return {
        "id": e.event_id,
        "kind": e.kind,
        "book_id": e.book_id,
        "revision_id": e.revision_id,
        "chapter_id": e.chapter_id,
        "chapter_title": title,
        "recorded_at": stamp(e.created_at),
    }


def record_event(request: Request, user: User, db: DB, body: LearningEventCreate):
    owner_lock(db, user.uid)
    c, r = chapter(db, body.chapter_id, body.revision_id)
    if r.book_id != body.book_id:
        missing()
    previous = db.get(LearningEventRow, (user.uid, body.id))
    if previous:
        # Retried delivery of the same event: record it once, answer the same way.
        if (previous.kind, previous.book_id, previous.revision_id, previous.chapter_id) != (
            body.kind,
            body.book_id,
            body.revision_id,
            body.chapter_id,
        ):
            raise ApiError(409, ErrorCode.conflict, "Event id reused with different content.")
        return JSONResponse(envelope(request, event_payload(previous, c.title)), 201)
    under_quota(db, LearningEventRow, user.uid, MAX_EVENTS_PER_DAY)
    row = LearningEventRow(
        owner_uid=user.uid,
        event_id=body.id,
        kind=body.kind,
        book_id=body.book_id,
        revision_id=body.revision_id,
        chapter_id=body.chapter_id,
        created_at=now(),
    )
    db.add(row)
    db.flush()
    return envelope(request, event_payload(row, c.title))


def progress_report(db, uid: str) -> dict:
    """The learner's recorded reading and graded practice. Counts only, no estimate."""
    # ponytail: bounded recent windows (200 events, 50 attempts); paginate if history matters.
    # Chapter and section titles are textbook text: only from books the learner may see now.
    visible: dict[str, bool] = {}

    def shown(revision_id: str) -> bool:
        if revision_id not in visible:
            r = db.get(RevisionRow, revision_id)
            visible[revision_id] = r is not None and student_visible(r)
        return visible[revision_id]

    events = db.execute(
        select(LearningEventRow, ChapterRow.title)
        .join(ChapterRow, ChapterRow.id == LearningEventRow.chapter_id)
        .where(LearningEventRow.owner_uid == uid)
        .order_by(LearningEventRow.created_at.desc(), LearningEventRow.event_id)
        .limit(200)
    ).all()
    history = [event_payload(e, t) for e, t in events if shown(e.revision_id)]
    opened = [h for h in history if h["kind"] == "chapter_opened"]
    completed, seen = [], set()
    for h in history:
        key = (h["revision_id"], h["chapter_id"])
        if h["kind"] == "chapter_completed" and key not in seen:
            seen.add(key)
            completed.append(h)
    attempts = db.execute(
        select(AttemptRow, AssessmentRow)
        .join(AssessmentRow, AssessmentRow.id == AttemptRow.assessment_id)
        .where(AttemptRow.owner_uid == uid, AttemptRow.state == "submitted")
        .order_by(AttemptRow.submitted_at.desc(), AttemptRow.id)
        .limit(50)
    ).all()
    answers = db.execute(
        select(AnswerRow, QuestionRow, PageRow, ChapterRow)
        .join(QuestionRow, QuestionRow.id == AnswerRow.question_id)
        .join(BlockRow, BlockRow.id == QuestionRow.block_id)
        .join(PageRow, PageRow.id == BlockRow.page_id)
        .join(ChapterRow, ChapterRow.id == QuestionRow.chapter_id)
        .where(AnswerRow.attempt_id.in_([a.id for a, _ in attempts]))
    ).all()
    by_attempt: dict[str, list] = {}
    for row in answers:
        by_attempt.setdefault(row[0].attempt_id, []).append(row)
    weak, suggestions, judged = [], [], set()
    # Each chapter is judged on the learner's latest graded practice that covered it.
    for a, s in attempts:
        chapters: dict[str, list] = {}
        for row in by_attempt.get(a.id, []):
            chapters.setdefault(row[1].chapter_id, []).append(row)
        for cid, rows in chapters.items():
            if cid in judged or not shown(s.revision_id):
                continue
            judged.add(cid)
            correct = sum(answer.correct for answer, *_ in rows)
            if correct / len(rows) >= WEAK_BELOW:
                continue
            weak.append(
                {
                    "book_id": s.scope["book_id"],
                    "revision_id": s.revision_id,
                    "chapter_id": cid,
                    "chapter_title": rows[0][3].title,
                    "correct_count": correct,
                    "total_count": len(rows),
                    "attempt_id": a.id,
                    "submitted_at": stamp(a.submitted_at),
                }
            )
            missed: dict[str, list] = {}
            for answer, _, page, _ in rows:
                if not answer.correct:
                    missed.setdefault(page.section_id, []).append(page)
            for section_id, pages in sorted(missed.items(), key=lambda x: x[1][0].pdf_page_index):
                suggestions.append(
                    {
                        "chapter_id": cid,
                        "section_id": section_id,
                        "section_title": pages[0].section_title,
                        "missed_count": len(pages),
                        "evidence_attempt_id": a.id,
                    }
                )
    return {
        "continue_reading": opened[0] if opened else None,
        "completed_chapters": completed,
        "recent_scores": summaries(db, [tuple(x) for x in attempts[:5]]),
        "weak_chapters": weak,
        "suggestions": suggestions,
        "history": history[:20],
        "policy_version": "latest-attempt-below-60pct-v1",
    }


def get_progress(request: Request, user: User, db: DB):
    return envelope(request, progress_report(db, user.uid))


HANDLERS = dict(recordLearningEvent=record_event, getProgress=get_progress)
