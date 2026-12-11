"""Practice Arena and learning progress. The server owns the answer key, grading and history;
clients only ever see questions before submission and their own records after it."""

import random
import re
import unicodedata
from datetime import datetime, timedelta, timezone
from difflib import SequenceMatcher
from fractions import Fraction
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
from services.api.reader import validate_scope
from services.api.requests import DB, Key, User, fingerprint, missing, owner_lock, replay
from services.api.responses import ApiError, envelope
from services.api.rights import display_terms, full_pages, presented, student_visible
from services.api.schemas import (
    AssessmentCreate,
    AttemptCreate,
    Citation,
    ErrorCode,
    Id,
    Scope,
    Submission,
)
from services.api.sources import BlockRow, ChapterRow, PageRow, RevisionRow

MAX_ASSESSMENTS_PER_DAY = 50
MAX_ATTEMPTS_PER_DAY = 100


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
        CheckConstraint(
            "(kind IN ('mcq', 'true_false') AND correct_option_id IS NOT NULL) "
            "OR (kind IN ('numeric', 'short_answer', 'fill_blank') AND answer IS NOT NULL)",
            name="kind",
        ),
        CheckConstraint(
            "review_status IN ('draft', 'developer_checked', 'teacher_reviewed', 'rejected')",
            name="review_status",
        ),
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
    correct_option_id: Mapped[str | None] = mapped_column(String(128))
    # F-04: "mcq", "true_false" (options), "numeric" ({"value", "tolerance", "unit"}),
    # "short_answer" or "fill_blank" ({"accepted"}).
    kind: Mapped[str] = mapped_column(String(16), server_default="mcq")
    # Only checked questions reach learners; drafts (e.g. generated) wait for review.
    review_status: Mapped[str] = mapped_column(String(24), server_default="developer_checked")
    answer: Mapped[dict | None] = mapped_column(JSON(none_as_null=True))
    rationale: Mapped[str] = mapped_column(Text)
    authorship: Mapped[str] = mapped_column(String(32))


class AssessmentRow(Base):
    __tablename__ = "practice_assessments"
    __table_args__ = (
        UniqueConstraint("owner_uid", "idempotency_key"),
        CheckConstraint(
            "(mode = 'practice' AND time_limit_seconds IS NULL) "
            "OR (mode = 'exam' AND time_limit_seconds BETWEEN 60 AND 7200)",
            name="mode",
        ),
    )
    id: Mapped[str] = mapped_column(String(128), primary_key=True)
    owner_uid: Mapped[str] = mapped_column(String(128), index=True)
    revision_id: Mapped[str] = mapped_column(ForeignKey("source_revisions.id"))
    scope: Mapped[dict] = mapped_column(JSON)
    question_ids: Mapped[list] = mapped_column(JSON)
    idempotency_key: Mapped[str] = mapped_column(String(128))
    fingerprint: Mapped[str] = mapped_column(String(64))
    response: Mapped[dict] = mapped_column(JSON)
    created_at: Mapped[datetime] = mapped_column(DateTime(timezone=True))
    mode: Mapped[str] = mapped_column(String(16), server_default="practice")
    time_limit_seconds: Mapped[int | None] = mapped_column(Integer)
    selection: Mapped[str] = mapped_column(String(16), server_default="random")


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
    given: Mapped[str | None] = mapped_column(Text)  # a typed numeric or short answer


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


def practice_shown(r) -> bool:
    """May practice from this revision be shown now? Practice quotes whole source blocks
    and states questions written from the book, outside any excerpt allowance, so it needs
    the book visible to this deployment's learners with whole pages permitted. Checked on
    every route, so a stored assessment or result follows the permission in force now."""
    return r is not None and student_visible(r) and full_pages(r)


def shown_revision(db, assessment: "AssessmentRow"):
    """The assessment's revision if its practice may be shown now; otherwise 404, as for a
    reader record or a stored answer of a book no longer available."""
    r = db.get(RevisionRow, assessment.revision_id)
    if not practice_shown(r):
        missing()
    return r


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
        shown_revision(db, previous)  # a replay shows the questions again
        return replay(previous, fp, 201)
    r, scope = validate_scope(db, body.scope)
    if not practice_shown(r):
        missing()
    under_quota(db, AssessmentRow, user.uid, MAX_ASSESSMENTS_PER_DAY)
    bank = db.scalars(
        select(QuestionRow)
        .where(
            QuestionRow.revision_id == r.id,
            QuestionRow.chapter_id.in_(scope.chapter_ids),
            QuestionRow.review_status.in_(LEARNER_READY),
            *([] if body.difficulty == "any" else [QuestionRow.difficulty == body.difficulty]),
        )
        .order_by(QuestionRow.id)
    ).all()
    if not bank:
        raise ApiError(404, ErrorCode.not_found, "No practice questions for this scope yet.")
    if body.selection == "random":
        chosen = random.SystemRandom().sample(bank, min(body.item_count, len(bank)))
        reasons = {q.id: [] for q in chosen}
    else:
        from services.api.learning import choose

        picked = choose(db, user.uid, bank, body.item_count, body.selection)
        if not picked:
            raise ApiError(404, ErrorCode.not_found, "Nothing to review in this scope yet.")
        chosen, reasons = [q for q, _ in picked], {q.id: why for q, why in picked}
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
                "kind": q.kind,
                "options": q.options if q.kind in OPTION_KINDS else [],
                "difficulty": q.difficulty,
                # Omitted when empty, exactly as the response model serialises it, so a
                # replay of the stored response is byte-identical.
                **({"reasons": reasons[q.id]} if reasons[q.id] else {}),
                **(
                    {"unit": q.answer["unit"]}
                    if q.kind == "numeric" and q.answer.get("unit")
                    else {}
                ),
                "time_limit_seconds": 120,
                "provenance_status": "mock",
            }
            for q in chosen
        ],
        "use": "timed_exam" if body.mode == "exam" else "formative",
        "selection": body.selection,
    }
    limit = body.time_limit_minutes * 60 if body.mode == "exam" else None
    if limit is not None:
        data["time_limit_seconds"] = limit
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
            mode=body.mode,
            time_limit_seconds=limit,
            selection=body.selection,
        )
    )
    db.flush()
    return result


def get_assessment(request: Request, user: User, db: DB, assessment_id: Id):
    assessment = owned(db, AssessmentRow, user.uid, assessment_id)
    shown_revision(db, assessment)
    return envelope(request, assessment.response["data"])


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
    shown_revision(db, assessment)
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


BN_DIGITS = str.maketrans("০১২৩৪৫৬৭৮৯", "0123456789")
OPTION_KINDS = ("mcq", "true_false")
LEARNER_READY = ("developer_checked", "teacher_reviewed")
EXAM_GRACE = timedelta(seconds=30)  # network and clock slack after the countdown ends


def number(text: str) -> Fraction | None:
    """A typed number: digits in Bangla or English, a decimal, a fraction or a percentage;
    trailing units are ignored ("40 square metres", "২৫%")."""
    raw = unicodedata.normalize("NFC", text).translate(BN_DIGITS).replace(",", "").strip()
    match = re.match(r"^\s*(-?\d+(?:\.\d+)?)(?:\s*/\s*(\d+))?", raw)
    if not match:
        return None
    value = Fraction(match[1])
    if match[2]:
        if int(match[2]) == 0:
            return None
        value /= int(match[2])
    return value


def phrase(text: str) -> str:
    text = unicodedata.normalize("NFC", text).casefold().translate(BN_DIGITS)
    # Keep the whole Bengali block: vowel signs and the virama are not \w in Python.
    return " ".join(re.sub(r"[^\w\s\u0980-\u09ff]", " ", text).split())


def typed_correct(q, given: str) -> bool:
    if q.kind == "numeric":
        value, expected = number(given), number(q.answer["value"])
        return value is not None and abs(value - expected) <= Fraction(q.answer["tolerance"])
    answer = phrase(given)
    accepted = [phrase(a) for a in q.answer["accepted"]]
    if q.kind == "fill_blank":  # exact after normalization: the blank has one textbook term
        return answer in accepted
    # Exact after normalization, or one small slip in a longer word (spelling, not meaning).
    # This is typo tolerance, not semantic grading: a correct paraphrase is marked wrong.
    return answer in accepted or any(
        len(a) >= 5 and SequenceMatcher(None, answer, a).ratio() >= 0.85 for a in accepted
    )


def expected_text(q) -> str | None:
    if q.kind == "numeric":
        unit = q.answer.get("unit")
        return f"{q.answer['value']} {unit}".strip() if unit else q.answer["value"]
    if q.kind in ("short_answer", "fill_blank"):
        return q.answer["accepted"][0]
    return None


def grade(db, attempt: AttemptRow, body: Submission) -> dict:
    """Grades a submission against the server-held key, saves one answer row per
    question, and returns the result with each answer's verified citation. No HTTP."""
    assessment = db.get(AssessmentRow, attempt.assessment_id)
    questions = {
        q.id: q
        for q in db.scalars(select(QuestionRow).where(QuestionRow.id.in_(assessment.question_ids)))
    }
    chosen, typed = {}, {}
    for selection in body.answers:
        q = questions.get(selection.question_id)
        fits = q is not None and (
            selection.option_id in {o["id"] for o in q.options}
            if q.kind in OPTION_KINDS
            else (selection.value if q.kind == "numeric" else selection.text) is not None
        )
        if not fits:
            raise ApiError(
                422, ErrorCode.validation_error, "Answer does not belong to this attempt."
            )
        if q.kind in OPTION_KINDS:
            chosen[q.id] = selection.option_id
        else:
            typed[q.id] = selection.value if q.kind == "numeric" else selection.text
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
        selected, given = chosen.get(qid), typed.get(qid)
        if q.kind in OPTION_KINDS:
            correct = selected == q.correct_option_id
        else:
            correct = given is not None and typed_correct(q, given)
        item = {
            "question_id": qid,
            "selected_option_id": selected,
            "correct_option_id": q.correct_option_id,
            "kind": q.kind,
            "concept_id": q.concept_id,
            "correct": correct,
            "rationale": q.rationale,
            "citations": [citation.model_dump(mode="json")],
        }
        if q.kind not in OPTION_KINDS:
            item |= {"given": given, "expected": expected_text(q)}
            if given is None:
                del item["given"]
        items.append(item)
        db.add(
            AnswerRow(
                attempt_id=attempt.id,
                question_id=qid,
                selected_option_id=selected,
                correct=correct,
                given=given,
            )
        )
    return {
        "attempt_id": attempt.id,
        "correct_count": sum(i["correct"] for i in items),
        "total_count": len(items),
        "items": items,
        "policy_version": "formative-v1",
    }


def submit_attempt(
    request: Request, user: User, db: DB, attempt_id: Id, body: Submission, idempotency_key: Key
):
    owner_lock(db, user.uid)  # serializes concurrent submits of the same attempt
    attempt = owned(db, AttemptRow, user.uid, attempt_id)
    shown_revision(db, db.get(AssessmentRow, attempt.assessment_id))
    fp = fingerprint(body)
    if attempt.state == "submitted":
        if attempt.submit_key == idempotency_key:
            if attempt.submit_fingerprint != fp:
                raise ApiError(
                    409, ErrorCode.conflict, "Idempotency key reused with different input."
                )
            return JSONResponse(
                shown_result(db, attempt), headers={"X-Request-ID": attempt.result["request_id"]}
            )
        raise ApiError(409, ErrorCode.conflict, "This attempt was already submitted.")
    assessment = db.get(AssessmentRow, attempt.assessment_id)
    if assessment.mode == "exam":
        deadline = attempt.created_at + timedelta(seconds=assessment.time_limit_seconds)
        if now() > deadline + EXAM_GRACE:
            raise ApiError(409, ErrorCode.conflict, "The exam time is over.")
    result = envelope(request, grade(db, attempt, body))
    from services.api.learning import observe

    observe(db, user.uid, attempt, assessment, result["data"]["items"])  # BKT update (F-05)
    attempt.state = "submitted"
    attempt.result = result
    attempt.correct_count = result["data"]["correct_count"]
    attempt.submit_key = idempotency_key
    attempt.submit_fingerprint = fp
    attempt.submitted_at = now()
    db.flush()
    return shown_result(db, attempt)


def get_result(request: Request, user: User, db: DB, attempt_id: Id):
    attempt = owned(db, AttemptRow, user.uid, attempt_id)
    if attempt.state != "submitted":
        raise ApiError(409, ErrorCode.conflict, "Submit the attempt to see its result.")
    return envelope(request, shown_result(db, attempt)["data"])


def shown_result(db, attempt: "AttemptRow") -> dict:
    """The stored result as the permission in force now lets it be shown: 404 when the
    book's practice may no longer be shown, or when a quoted block is longer than today's
    excerpt limit; otherwise each citation with today's attribution and PDF link. The
    stored result itself is never changed."""
    r = shown_revision(db, db.get(AssessmentRow, attempt.assessment_id))
    terms = display_terms(r)
    stored = attempt.result
    items = []
    for item in stored["data"]["items"]:
        citations = []
        for c in item["citations"]:
            citation = Citation.model_validate(c)
            if (
                terms.max_excerpt_chars is not None
                and len(citation.quote) > terms.max_excerpt_chars
            ):
                missing()
            citations.append(presented(citation, r).model_dump(mode="json"))
        items.append(item | {"citations": citations})
    return stored | {"data": stored["data"] | {"items": items}}


def summaries(db, rows: list[tuple[AttemptRow, AssessmentRow]]) -> list[dict]:
    """The learner's own history. Scores stay; chapter titles (textbook text) are shown only
    while the book's practice may be shown."""
    shown = {
        rid: practice_shown(db.get(RevisionRow, rid)) for rid in {s.revision_id for _, s in rows}
    }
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
            "chapter_titles": [titles.get(c, "") for c in s.scope["chapter_ids"]]
            if shown[s.revision_id]
            else [],
            "correct_count": a.correct_count,
            "total_count": a.total_count,
            "created_at": stamp(a.created_at),
            "submitted_at": stamp(a.submitted_at),
            "use": "timed_exam" if s.mode == "exam" else "formative",
            "selection": s.selection,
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


HANDLERS = dict(
    createAssessment=create_assessment,
    getAssessment=get_assessment,
    createAttempt=create_attempt,
    getAttempt=get_attempt,
    submitAttempt=submit_attempt,
    getResult=get_result,
    listAttempts=list_attempts,
)
