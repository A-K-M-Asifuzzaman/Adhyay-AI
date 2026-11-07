"""Practice Arena and learning progress. The server owns the answer key, grading and history;
clients only ever see questions before submission and their own records after it."""

import random
from datetime import datetime, timedelta, timezone
from uuid import uuid4

from fastapi import Request
from fastapi.responses import JSONResponse
from sqlalchemy import (
    JSON,
    Boolean,
    CheckConstraint,
    DateTime,
    ForeignKey,
    ForeignKeyConstraint,
    Integer,
    String,
    Text,
    UniqueConstraint,
    func,
    select,
)
from sqlalchemy.orm import Mapped, mapped_column

from services.api.catalog import Cursor, Limit
from services.api.db import Base
from services.api.grounding import Evidence, make_citation, verify_citation
from services.api.reader import DB, User, chapter, missing, validate_scope
from services.api.responses import ApiError, envelope
from services.api.schemas import (
    AssessmentCreate,
    AttemptCreate,
    ErrorCode,
    Id,
    LearningEventCreate,
    Scope,
    Submission,
)
from services.api.sources import BlockRow, ChapterRow, PageRow, RevisionRow
from services.api.tutor import Key, fingerprint, owner_lock, replay

MAX_ASSESSMENTS_PER_DAY = 50
MAX_ATTEMPTS_PER_DAY = 100
MAX_EVENTS_PER_DAY = 500
WEAK_BELOW = 0.6


class QuestionRow(Base):
    """Self-authored demonstration MCQ, cited to one block of an approved source revision.
    Immutable: a changed question is a new id with a higher version."""

    __tablename__ = "practice_questions"
    __table_args__ = (
        ForeignKeyConstraint(
            ["chapter_id", "revision_id"], ["source_chapters.id", "source_chapters.revision_id"]
        ),
        CheckConstraint("authorship = 'self_authored_demo'", name="authorship"),
        CheckConstraint("difficulty IN ('easy', 'medium', 'hard')", name="difficulty"),
        CheckConstraint("version >= 1", name="version"),
    )
    id: Mapped[str] = mapped_column(String(128), primary_key=True)
    version: Mapped[int] = mapped_column(Integer)
    revision_id: Mapped[str] = mapped_column(ForeignKey("source_revisions.id"))
    chapter_id: Mapped[str] = mapped_column(String(128))
    block_id: Mapped[str] = mapped_column(ForeignKey("source_blocks.id"))
    concept_id: Mapped[str] = mapped_column(String(128))
    difficulty: Mapped[str] = mapped_column(String(16))
    prompt: Mapped[str] = mapped_column(Text)
    options: Mapped[list] = mapped_column(JSON)
    correct_option_id: Mapped[str] = mapped_column(String(128))
    rationale: Mapped[str] = mapped_column(Text)
    authorship: Mapped[str] = mapped_column(String(32))


class AssessmentRow(Base):
    __tablename__ = "practice_assessments"
    __table_args__ = (UniqueConstraint("owner_uid", "idempotency_key"),)
    id: Mapped[str] = mapped_column(String(128), primary_key=True)
    owner_uid: Mapped[str] = mapped_column(String(128), index=True)
    revision_id: Mapped[str] = mapped_column(ForeignKey("source_revisions.id"))
    scope: Mapped[dict] = mapped_column(JSON)
    question_ids: Mapped[list] = mapped_column(JSON)
    idempotency_key: Mapped[str] = mapped_column(String(128))
    fingerprint: Mapped[str] = mapped_column(String(64))
    response: Mapped[dict] = mapped_column(JSON)
    created_at: Mapped[datetime] = mapped_column(DateTime(timezone=True))


class AttemptRow(Base):
    __tablename__ = "practice_attempts"
    __table_args__ = (
        UniqueConstraint("owner_uid", "idempotency_key"),
        CheckConstraint("state IN ('in_progress', 'submitted')", name="state"),
        CheckConstraint(
            "(state = 'submitted') = (result IS NOT NULL AND submitted_at IS NOT NULL"
            " AND submit_key IS NOT NULL AND correct_count IS NOT NULL)",
            name="graded_once",
        ),
    )
    id: Mapped[str] = mapped_column(String(128), primary_key=True)
    owner_uid: Mapped[str] = mapped_column(String(128), index=True)
    assessment_id: Mapped[str] = mapped_column(ForeignKey("practice_assessments.id"), index=True)
    state: Mapped[str] = mapped_column(String(16))
    idempotency_key: Mapped[str] = mapped_column(String(128))
    fingerprint: Mapped[str] = mapped_column(String(64))
    response: Mapped[dict] = mapped_column(JSON)
    total_count: Mapped[int] = mapped_column(Integer)
    correct_count: Mapped[int | None] = mapped_column(Integer)
    submit_key: Mapped[str | None] = mapped_column(String(128))
    submit_fingerprint: Mapped[str | None] = mapped_column(String(64))
    result: Mapped[dict | None] = mapped_column(JSON(none_as_null=True))
    created_at: Mapped[datetime] = mapped_column(DateTime(timezone=True))
    submitted_at: Mapped[datetime | None] = mapped_column(DateTime(timezone=True))


class AnswerRow(Base):
    __tablename__ = "practice_answers"
    attempt_id: Mapped[str] = mapped_column(ForeignKey("practice_attempts.id"), primary_key=True)
    question_id: Mapped[str] = mapped_column(ForeignKey("practice_questions.id"), primary_key=True)
    selected_option_id: Mapped[str | None] = mapped_column(String(128))
    correct: Mapped[bool] = mapped_column(Boolean)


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


def now() -> datetime:
    return datetime.now(timezone.utc)


def stamp(value: datetime | None) -> str | None:
    return None if value is None else value.astimezone(timezone.utc).isoformat()


def under_quota(db, model, uid: str, limit: int) -> None:
    since = now() - timedelta(days=1)
    count = db.scalar(
        select(func.count())
        .select_from(model)
        .where(model.owner_uid == uid, model.created_at >= since)
    )
    if count >= limit:
        raise ApiError(429, ErrorCode.quota_exceeded, "Daily practice limit reached.")


def owned(db, model, uid: str, object_id: str):
    row = db.get(model, object_id)
    if row is None or row.owner_uid != uid:
        missing()  # another learner's object is indistinguishable from a missing one
    return row


def create_assessment(
    request: Request, user: User, db: DB, body: AssessmentCreate, idempotency_key: Key
):
    owner_lock(db, user.uid)
    fp = fingerprint(body)
    previous = db.scalar(
        select(AssessmentRow).where(
            AssessmentRow.owner_uid == user.uid, AssessmentRow.idempotency_key == idempotency_key
        )
    )
    if previous:
        return replay(previous, fp, 201)
    r, scope = validate_scope(db, body.scope)
    under_quota(db, AssessmentRow, user.uid, MAX_ASSESSMENTS_PER_DAY)
    bank = db.scalars(
        select(QuestionRow)
        .where(
            QuestionRow.revision_id == r.id,
            QuestionRow.chapter_id.in_(scope.chapter_ids),
            QuestionRow.difficulty == body.difficulty,
        )
        .order_by(QuestionRow.id)
    ).all()
    if not bank:
        raise ApiError(404, ErrorCode.not_found, "No practice questions for this scope yet.")
    chosen = random.SystemRandom().sample(bank, min(body.item_count, len(bank)))
    aid = str(uuid4())
    # Questions only: the answer key and rationale stay in the database until grading.
    data = {
        "id": aid,
        "scope": scope.model_dump(),
        "questions": [
            {
                "id": q.id,
                "concept_id": q.concept_id,
                "prompt": q.prompt,
                "options": q.options,
                "time_limit_seconds": 120,
                "provenance_status": "mock",
            }
            for q in chosen
        ],
        "use": "formative",
    }
    result = envelope(request, data)
    db.add(
        AssessmentRow(
            id=aid,
            owner_uid=user.uid,
            revision_id=r.id,
            scope=scope.model_dump(),
            question_ids=[q.id for q in chosen],
            idempotency_key=idempotency_key,
            fingerprint=fp,
            response=result,
            created_at=now(),
        )
    )
    db.flush()
    return result


def get_assessment(request: Request, user: User, db: DB, assessment_id: Id):
    return envelope(request, owned(db, AssessmentRow, user.uid, assessment_id).response["data"])


def attempt_payload(a: AttemptRow) -> dict:
    return {"id": a.id, "assessment_id": a.assessment_id, "state": a.state}


def create_attempt(request: Request, user: User, db: DB, body: AttemptCreate, idempotency_key: Key):
    owner_lock(db, user.uid)
    fp = fingerprint(body)
    previous = db.scalar(
        select(AttemptRow).where(
            AttemptRow.owner_uid == user.uid, AttemptRow.idempotency_key == idempotency_key
        )
    )
    if previous:
        return replay(previous, fp, 201)
    assessment = owned(db, AssessmentRow, user.uid, body.assessment_id)
    under_quota(db, AttemptRow, user.uid, MAX_ATTEMPTS_PER_DAY)
    row = AttemptRow(
        id=str(uuid4()),
        owner_uid=user.uid,
        assessment_id=assessment.id,
        state="in_progress",
        idempotency_key=idempotency_key,
        fingerprint=fp,
        response={},
        total_count=len(assessment.question_ids),
        created_at=now(),
    )
    row.response = envelope(request, attempt_payload(row))
    db.add(row)
    db.flush()
    return row.response


def get_attempt(request: Request, user: User, db: DB, attempt_id: Id):
    return envelope(request, attempt_payload(owned(db, AttemptRow, user.uid, attempt_id)))


def submit_attempt(
    request: Request, user: User, db: DB, attempt_id: Id, body: Submission, idempotency_key: Key
):
    owner_lock(db, user.uid)  # serializes concurrent submits of the same attempt
    attempt = owned(db, AttemptRow, user.uid, attempt_id)
    fp = fingerprint(body)
    if attempt.state == "submitted":
        if attempt.submit_key == idempotency_key:
            if attempt.submit_fingerprint != fp:
                raise ApiError(
                    409, ErrorCode.conflict, "Idempotency key reused with different input."
                )
            return JSONResponse(
                attempt.result, headers={"X-Request-ID": attempt.result["request_id"]}
            )
        raise ApiError(409, ErrorCode.conflict, "This attempt was already submitted.")
    assessment = db.get(AssessmentRow, attempt.assessment_id)
    questions = {
        q.id: q
        for q in db.scalars(select(QuestionRow).where(QuestionRow.id.in_(assessment.question_ids)))
    }
    chosen = {}
    for selection in body.answers:
        q = questions.get(selection.question_id)
        if q is None or selection.option_id not in {o["id"] for o in q.options}:
            raise ApiError(
                422, ErrorCode.validation_error, "Answer does not belong to this attempt."
            )
        chosen[q.id] = selection.option_id
    r = db.get(RevisionRow, assessment.revision_id)
    scope = Scope.model_validate(assessment.scope)
    items = []
    for qid in assessment.question_ids:
        q = questions[qid]
        b = db.get(BlockRow, q.block_id)
        p = db.get(PageRow, b.page_id)
        e = Evidence(r, db.get(ChapterRow, p.chapter_id), p, b)
        try:
            citation = verify_citation(make_citation(e), [e], scope)
        except ValueError:
            raise ApiError(
                503, ErrorCode.dependency_unavailable, "Question evidence could not be verified."
            ) from None
        selected = chosen.get(qid)
        correct = selected == q.correct_option_id
        items.append(
            {
                "question_id": qid,
                "selected_option_id": selected,
                "correct_option_id": q.correct_option_id,
                "correct": correct,
                "rationale": q.rationale,
                "citations": [citation.model_dump(mode="json")],
            }
        )
        db.add(
            AnswerRow(
                attempt_id=attempt.id, question_id=qid, selected_option_id=selected, correct=correct
            )
        )
    result = envelope(
        request,
        {
            "attempt_id": attempt.id,
            "correct_count": sum(i["correct"] for i in items),
            "total_count": len(items),
            "items": items,
            "policy_version": "formative-v1",
        },
    )
    attempt.state = "submitted"
    attempt.result = result
    attempt.correct_count = result["data"]["correct_count"]
    attempt.submit_key = idempotency_key
    attempt.submit_fingerprint = fp
    attempt.submitted_at = now()
    db.flush()
    return result


def get_result(request: Request, user: User, db: DB, attempt_id: Id):
    attempt = owned(db, AttemptRow, user.uid, attempt_id)
    if attempt.state != "submitted":
        raise ApiError(409, ErrorCode.conflict, "Submit the attempt to see its result.")
    return envelope(request, attempt.result["data"])


def summaries(db, rows: list[tuple[AttemptRow, AssessmentRow]]) -> list[dict]:
    chapter_ids = {c for _, s in rows for c in s.scope["chapter_ids"]}
    titles = dict(
        db.execute(select(ChapterRow.id, ChapterRow.title).where(ChapterRow.id.in_(chapter_ids)))
        .tuples()
        .all()
    )
    return [
        {
            "id": a.id,
            "assessment_id": a.assessment_id,
            "state": a.state,
            "scope": s.scope,
            "chapter_titles": [titles.get(c, "") for c in s.scope["chapter_ids"]],
            "correct_count": a.correct_count,
            "total_count": a.total_count,
            "created_at": stamp(a.created_at),
            "submitted_at": stamp(a.submitted_at),
        }
        for a, s in rows
    ]


def list_attempts(request: Request, user: User, db: DB, cursor: Cursor = "0", limit: Limit = 20):
    rows = db.execute(
        select(AttemptRow, AssessmentRow)
        .join(AssessmentRow, AssessmentRow.id == AttemptRow.assessment_id)
        .where(AttemptRow.owner_uid == user.uid)
        .order_by(AttemptRow.created_at.desc(), AttemptRow.id)
        .offset(int(cursor))
        .limit(limit + 1)
    ).all()
    return envelope(
        request,
        {
            "items": summaries(db, [tuple(x) for x in rows[:limit]]),
            "next_cursor": str(int(cursor) + limit) if len(rows) > limit else None,
        },
    )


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


def get_progress(request: Request, user: User, db: DB):
    # ponytail: bounded recent windows (200 events, 50 attempts); paginate if history matters.
    events = db.execute(
        select(LearningEventRow, ChapterRow.title)
        .join(ChapterRow, ChapterRow.id == LearningEventRow.chapter_id)
        .where(LearningEventRow.owner_uid == user.uid)
        .order_by(LearningEventRow.created_at.desc(), LearningEventRow.event_id)
        .limit(200)
    ).all()
    history = [event_payload(e, t) for e, t in events]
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
        .where(AttemptRow.owner_uid == user.uid, AttemptRow.state == "submitted")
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
            if cid in judged:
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
    return envelope(
        request,
        {
            "continue_reading": opened[0] if opened else None,
            "completed_chapters": completed,
            "recent_scores": summaries(db, [tuple(x) for x in attempts[:5]]),
            "weak_chapters": weak,
            "suggestions": suggestions,
            "history": history[:20],
            "policy_version": "latest-attempt-below-60pct-v1",
        },
    )


HANDLERS = dict(
    createAssessment=create_assessment,
    getAssessment=get_assessment,
    createAttempt=create_attempt,
    getAttempt=get_attempt,
    submitAttempt=submit_attempt,
    getResult=get_result,
    listAttempts=list_attempts,
    recordLearningEvent=record_event,
    getProgress=get_progress,
)
