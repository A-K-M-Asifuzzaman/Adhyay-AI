"""F-05 learner model: Bayesian Knowledge Tracing per concept, adaptive question selection,
explainable recommendations, a deterministic study planner and learning analytics.

Every number comes from this learner's own graded answers and recorded activity. The BKT
parameters are interpretable defaults, NOT calibrated: there is no learner data yet to fit
them, so estimates are labelled "bkt-uncalibrated-v1" and must not be read as measured
learning. With fewer than MIN_EVIDENCE answers a concept is "insufficient_data", never "weak".
"""

import hashlib
import json
from dataclasses import dataclass
from datetime import date, datetime, timedelta, timezone
from functools import cache
from pathlib import Path
from uuid import uuid4

from fastapi import Request
from sqlalchemy import (
    JSON,
    Boolean,
    CheckConstraint,
    Date,
    DateTime,
    Float,
    ForeignKey,
    Integer,
    String,
    Text,
    delete,
    func,
    select,
)
from sqlalchemy.orm import Mapped, mapped_column

from services.api.db import Base
from services.api.practice import (
    AnswerRow,
    AssessmentRow,
    AttemptRow,
    QuestionRow,
    now,
    practice_shown,
    stamp,
    summaries,
)
from services.api.requests import DB, User, missing, owner_lock
from services.api.responses import ApiError, envelope
from services.api.schemas import ErrorCode, Id, StudyActivityPatch, StudyPlanCreate
from services.api.sources import ChapterRow, RevisionRow

POLICY = "bkt-uncalibrated-v1"
P_INIT = 0.25  # prior that a learner already knows a concept before any evidence
P_LEARN = 0.12  # chance of learning the concept from one practice opportunity
GUESS = {"mcq": 0.25, "true_false": 0.5, "numeric": 0.05, "short_answer": 0.1, "fill_blank": 0.1}
SLIP = {"easy": 0.05, "medium": 0.10, "hard": 0.15}
MIN_EVIDENCE = 3
SECURE, DEVELOPING = 0.85, 0.5
BANK = Path(__file__).resolve().parents[1] / "ingestion/fixtures/question-bank-selfauthored.json"


class KnowledgeStateRow(Base):
    __tablename__ = "knowledge_states"
    owner_uid: Mapped[str] = mapped_column(String(128), primary_key=True)
    revision_id: Mapped[str] = mapped_column(ForeignKey("source_revisions.id"), primary_key=True)
    concept_id: Mapped[str] = mapped_column(String(128), primary_key=True)
    chapter_id: Mapped[str] = mapped_column(String(128))
    p_mastery: Mapped[float] = mapped_column(Float)
    answers: Mapped[int] = mapped_column(Integer)
    correct: Mapped[int] = mapped_column(Integer)
    updated_at: Mapped[datetime] = mapped_column(DateTime(timezone=True))


class KnowledgeEventRow(Base):
    """One assessed interaction and the posterior it produced: the explanation trail."""

    __tablename__ = "knowledge_events"
    id: Mapped[int] = mapped_column(Integer, primary_key=True, autoincrement=True)
    owner_uid: Mapped[str] = mapped_column(String(128), index=True)
    attempt_id: Mapped[str] = mapped_column(ForeignKey("practice_attempts.id"))
    question_id: Mapped[str] = mapped_column(ForeignKey("practice_questions.id"))
    revision_id: Mapped[str] = mapped_column(String(128))
    chapter_id: Mapped[str] = mapped_column(String(128))
    concept_id: Mapped[str] = mapped_column(String(128))
    kind: Mapped[str] = mapped_column(String(16))
    difficulty: Mapped[str] = mapped_column(String(16))
    correct: Mapped[bool] = mapped_column(Boolean)
    p_before: Mapped[float] = mapped_column(Float)
    p_after: Mapped[float] = mapped_column(Float)
    created_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), index=True)


class StudyPlanRow(Base):
    __tablename__ = "study_plans"
    id: Mapped[str] = mapped_column(String(128), primary_key=True)
    owner_uid: Mapped[str] = mapped_column(String(128), index=True)
    revision_id: Mapped[str] = mapped_column(ForeignKey("source_revisions.id"))
    chapter_ids: Mapped[list] = mapped_column(JSON)
    exam_date: Mapped[date] = mapped_column(Date)
    daily_minutes: Mapped[int] = mapped_column(Integer)
    weekday_minutes: Mapped[list | None] = mapped_column(JSON(none_as_null=True))
    unscheduled_minutes: Mapped[int] = mapped_column(Integer)
    generated_at: Mapped[datetime] = mapped_column(DateTime(timezone=True))
    active: Mapped[bool] = mapped_column(Boolean)


class StudyActivityRow(Base):
    __tablename__ = "study_activities"
    __table_args__ = (
        CheckConstraint("kind IN ('learn', 'practice', 'revise', 'mock_exam')", name="kind"),
        CheckConstraint("status IN ('planned', 'done', 'skipped')", name="status"),
    )
    id: Mapped[str] = mapped_column(String(128), primary_key=True)
    plan_id: Mapped[str] = mapped_column(ForeignKey("study_plans.id"), index=True)
    owner_uid: Mapped[str] = mapped_column(String(128), index=True)
    day: Mapped[date] = mapped_column(Date)
    position: Mapped[int] = mapped_column(Integer)
    kind: Mapped[str] = mapped_column(String(16))
    chapter_id: Mapped[str] = mapped_column(String(128))
    concept_id: Mapped[str | None] = mapped_column(String(128))
    minutes: Mapped[int] = mapped_column(Integer)
    status: Mapped[str] = mapped_column(String(16))
    reason_code: Mapped[str] = mapped_column(String(32))
    updated_at: Mapped[datetime] = mapped_column(DateTime(timezone=True))
    note: Mapped[str | None] = mapped_column(Text)


# --- Bayesian Knowledge Tracing -------------------------------------------------------


def bkt(p: float, correct: bool, kind: str, difficulty: str) -> float:
    """Posterior after one observed answer, then the chance to learn from the opportunity."""
    g, s = GUESS.get(kind, 0.1), SLIP.get(difficulty, 0.1)
    if correct:
        known = p * (1 - s) / (p * (1 - s) + (1 - p) * g)
    else:
        known = p * s / (p * s + (1 - p) * (1 - g))
    return known + (1 - known) * P_LEARN


def label(p: float, answers: int) -> str:
    if answers < MIN_EVIDENCE:
        return "insufficient_data"
    return "secure" if p >= SECURE else "developing" if p >= DEVELOPING else "needs_practice"


def observe(db, uid: str, attempt: AttemptRow, assessment: AssessmentRow, items: list[dict]):
    """Update the learner's concept estimates from one graded attempt (called on submit)."""
    questions = {
        q.id: q
        for q in db.scalars(
            select(QuestionRow).where(QuestionRow.id.in_([i["question_id"] for i in items]))
        )
    }
    at = now()
    for item in items:
        q = questions[item["question_id"]]
        key = (uid, assessment.revision_id, q.concept_id)
        state = db.get(KnowledgeStateRow, key)
        if state is None:
            state = KnowledgeStateRow(
                owner_uid=uid, revision_id=assessment.revision_id, concept_id=q.concept_id,
                chapter_id=q.chapter_id, p_mastery=P_INIT, answers=0, correct=0, updated_at=at,
            )  # fmt: skip
            db.add(state)
        before = state.p_mastery
        state.p_mastery = bkt(before, item["correct"], q.kind, q.difficulty)
        state.answers += 1
        state.correct += int(item["correct"])
        state.updated_at = at
        db.add(
            KnowledgeEventRow(
                owner_uid=uid, attempt_id=attempt.id, question_id=q.id,
                revision_id=assessment.revision_id, chapter_id=q.chapter_id,
                concept_id=q.concept_id, kind=q.kind, difficulty=q.difficulty,
                correct=item["correct"], p_before=before, p_after=state.p_mastery, created_at=at,
            )
        )  # fmt: skip
    db.flush()


def states(db, uid: str, revision_id: str | None = None) -> dict[tuple[str, str], object]:
    query = select(KnowledgeStateRow).where(KnowledgeStateRow.owner_uid == uid)
    if revision_id:
        query = query.where(KnowledgeStateRow.revision_id == revision_id)
    return {(s.revision_id, s.concept_id): s for s in db.scalars(query)}


def mastery_payload(s) -> dict:
    return {
        "concept_id": s.concept_id,
        "revision_id": s.revision_id,
        "chapter_id": s.chapter_id,
        "estimate": round(s.p_mastery, 4),
        "observed_answers": s.answers,
        "correct_answers": s.correct,
        "label": label(s.p_mastery, s.answers),
        "last_practised_at": stamp(s.updated_at),
        "policy_version": POLICY,
    }


def visible_states(db, uid: str) -> list:
    shown: dict[str, bool] = {}
    out = []
    for s in states(db, uid).values():
        if s.revision_id not in shown:
            shown[s.revision_id] = practice_shown(db.get(RevisionRow, s.revision_id))
        if shown[s.revision_id]:
            out.append(s)
    return sorted(out, key=lambda s: (s.revision_id, s.chapter_id, s.concept_id))


# --- Adaptive selection -----------------------------------------------------------------


@cache
def prerequisites() -> dict[str, list[str]]:
    """Concept prerequisites authored with the self-authored question bank, by concept id."""
    raw = json.loads(BANK.read_text()).get("prerequisites", {})
    return {f"bank-{k}": [f"bank-{x}" for x in v] for k, v in raw.items()}


def target_difficulty(p: float) -> str:
    return "easy" if p < 0.4 else "medium" if p < 0.7 else "hard"


def _jitter(uid: str, qid: str) -> float:
    """Stable per learner and day, so a retry is repeatable but tomorrow's set differs."""
    seed = f"{uid}:{qid}:{date.today().isoformat()}".encode()
    return int(hashlib.sha256(seed).hexdigest()[:6], 16) / 0xFFFFFF * 0.05


def choose(db, uid: str, bank: list, n: int, selection: str) -> list[tuple[object, list[str]]]:
    """Pick up to n questions with the reasons each was chosen (explainable, deterministic).

    Score = mastery gap + bonuses: concept not practised (coverage), the learner's last answer
    to this question was wrong, difficulty matches the estimate, the concept is a weak
    prerequisite of another. Questions answered in the last day are held back while others
    remain, and at most two questions share a concept."""
    if not bank:
        return []
    revision = bank[0].revision_id
    known = {c: s for (r, c), s in states(db, uid, revision).items()}
    rows = db.execute(
        select(AnswerRow.question_id, AnswerRow.correct, AttemptRow.submitted_at)
        .join(AttemptRow, AttemptRow.id == AnswerRow.attempt_id)
        .where(AttemptRow.owner_uid == uid, AnswerRow.question_id.in_([q.id for q in bank]))
        .order_by(AttemptRow.submitted_at)
    ).all()
    last: dict[str, tuple[bool, datetime]] = {qid: (ok, at) for qid, ok, at in rows}
    recent = now() - timedelta(days=1)
    weak_prereqs = {
        pre
        for c, pres in prerequisites().items()
        for pre in pres
        if pre in known and known[pre].answers >= MIN_EVIDENCE and known[pre].p_mastery < DEVELOPING
    }
    scored = []
    for q in bank:
        s = known.get(q.concept_id)
        p = s.p_mastery if s else P_INIT
        reasons, score = [], 1 - p
        if p < DEVELOPING and s is not None and s.answers >= MIN_EVIDENCE:
            reasons.append("low_mastery")
        if s is None:
            reasons.append("not_practised")
            score += 0.3
        wrong_last = q.id in last and not last[q.id][0]
        if wrong_last:
            reasons.append("previous_mistake")
            score += 0.4
        if q.difficulty == target_difficulty(p):
            reasons.append("difficulty_match")
            score += 0.2
        if q.concept_id in weak_prereqs:
            reasons.append("prerequisite")
            score += 0.25
        held = q.id in last and last[q.id][1] is not None and last[q.id][1] >= recent
        if selection == "weak" and not (
            "low_mastery" in reasons or wrong_last or q.concept_id in weak_prereqs
        ):
            continue
        if selection == "mistakes" and not wrong_last:
            continue
        scored.append((held, -(score + _jitter(uid, q.id)), q, reasons))
    scored.sort(key=lambda x: (x[0], x[1], x[2].id))
    picked, per_concept = [], {}
    for held, _, q, reasons in scored:
        if per_concept.get(q.concept_id, 0) >= 2:
            continue
        per_concept[q.concept_id] = per_concept.get(q.concept_id, 0) + 1
        picked.append((q, reasons))
        if len(picked) == n:
            break
    return picked


# --- Recommendations ----------------------------------------------------------------------


def recommendations(db, uid: str) -> list[dict]:
    """Explainable next steps from recorded evidence only, most useful first."""
    from services.api.progress import LearningEventRow
    from services.api.revision import due_count

    out = []
    today = date.today()
    plan = db.scalar(
        select(StudyPlanRow).where(StudyPlanRow.owner_uid == uid, StudyPlanRow.active.is_(True))
    )
    if plan is not None:
        nxt = db.scalar(
            select(StudyActivityRow)
            .where(
                StudyActivityRow.plan_id == plan.id,
                StudyActivityRow.status == "planned",
                StudyActivityRow.day == today,
            )
            .order_by(StudyActivityRow.position)
        )
        if nxt is not None:
            out.append(rec("study_plan", "planned_today", nxt.concept_id, plan.revision_id,
                           nxt.chapter_id, None, {"minutes": nxt.minutes,
                                                   "days_to_exam": (plan.exam_date - today).days}))  # fmt: skip
    known = visible_states(db, uid)
    weak = sorted(
        (s for s in known if label(s.p_mastery, s.answers) == "needs_practice"),
        key=lambda s: s.p_mastery,
    )
    for s in weak[:3]:
        out.append(rec("practice", "weak_concept", s.concept_id, s.revision_id, s.chapter_id,
                       s.p_mastery, {"answers": s.answers, "correct": s.correct}))  # fmt: skip
    wrong = db.scalar(
        select(func.count())
        .select_from(KnowledgeEventRow)
        .where(
            KnowledgeEventRow.owner_uid == uid,
            KnowledgeEventRow.correct.is_(False),
            KnowledgeEventRow.created_at >= now() - timedelta(days=7),
        )
    )
    if wrong:
        latest = db.scalar(
            select(KnowledgeEventRow)
            .where(KnowledgeEventRow.owner_uid == uid, KnowledgeEventRow.correct.is_(False))
            .order_by(KnowledgeEventRow.created_at.desc())
        )
        out.append(rec("review_mistakes", "recent_mistakes", None, latest.revision_id,
                       latest.chapter_id, None, {"wrong_this_week": wrong}))  # fmt: skip
    due = due_count(db, uid)
    if due:
        out.append(rec("flashcards", "cards_due", None, None, None, None, {"due": due}))
    thin = [s for s in known if s.answers < MIN_EVIDENCE]
    for s in thin[:2]:
        out.append(rec("practice", "insufficient_data", s.concept_id, s.revision_id, s.chapter_id,
                       None, {"answers": s.answers, "needed": MIN_EVIDENCE}))  # fmt: skip
    opened = db.execute(
        select(LearningEventRow)
        .where(LearningEventRow.owner_uid == uid)
        .order_by(LearningEventRow.created_at.desc())
        .limit(50)
    ).scalars()
    done = set()
    for e in opened:
        key = (e.revision_id, e.chapter_id)
        if e.kind == "chapter_completed":
            done.add(key)
        elif key not in done and practice_shown(db.get(RevisionRow, e.revision_id)):
            out.append(rec("read", "continue_reading", None, e.revision_id, e.chapter_id, None, {}))
            break
    if known and not weak and not thin:
        out.append(rec("mock_exam", "all_secure", None, known[0].revision_id, known[0].chapter_id,
                       None, {"concepts": len(known)}))  # fmt: skip
    return out


def rec(kind, code, concept, revision, chapter, estimate, evidence) -> dict:
    return {
        "kind": kind,
        "reason_code": code,
        "concept_id": concept,
        "revision_id": revision,
        "chapter_id": chapter,
        "estimate": None if estimate is None else round(estimate, 4),
        "evidence": evidence,
    }


# --- Study planner ------------------------------------------------------------------------

BLOCK = 15  # minutes per learn/practice block
MOCK_MINUTES = 30
REVIEW_MINUTES = 10


@dataclass
class Task:
    kind: str
    chapter_id: str
    concept_id: str | None
    minutes: int
    priority: float
    reason: str
    not_before: int = 0  # day index
    order: int = 0  # the concept's place in the book: ties are studied in reading order


def plan_tasks(concepts: list[tuple[str, str]], known: dict, completed: set[str]) -> list[Task]:
    """Work needed per concept: read it if its chapter is unread and it was never practised,
    practise it by its estimate (unknown concepts get evidence first), then revise it."""
    tasks = []
    for order, (chapter_id, concept) in enumerate(concepts):
        s = known.get(concept)
        p = s.p_mastery if s else P_INIT
        n = s.answers if s else 0
        gap = 1 - p
        if chapter_id not in completed and n == 0:
            tasks.append(
                Task("learn", chapter_id, concept, BLOCK, 2 + gap, "not_read_yet", order=order)
            )
        sessions = 3 if p < 0.4 else 2 if p < 0.7 else 1 if p < SECURE else 0
        reason = "insufficient_data" if n < MIN_EVIDENCE else "low_mastery"
        for i in range(sessions):
            tasks.append(Task("practice", chapter_id, concept, BLOCK, 1 + gap - 0.1 * i, reason,
                              not_before=2 * i, order=order))  # fmt: skip
        tasks.append(Task("revise", chapter_id, concept, REVIEW_MINUTES, 0.5 + gap,
                          "spaced_review", order=order))  # fmt: skip
    return tasks


def schedule(
    start: date,
    exam: date,
    capacity: list[int],
    tasks: list[Task],
    chapters: list[str],
    used: dict[int, int] | None = None,
):
    """Greedy constrained scheduling, deterministic. Mock exams are fixed first (weekly and two
    days before the exam), revision fills the final quarter, learning precedes practice of the
    same concept, practice sessions of one concept are spaced two days apart, and no day exceeds
    its minutes. Returns (placements, unscheduled minutes)."""
    days = (exam - start).days
    if days <= 0:
        return [], sum(t.minutes for t in tasks)
    used = used or {}
    free = [capacity[(start + timedelta(d)).weekday()] - used.get(d, 0) for d in range(days)]
    placed: list[tuple[int, Task]] = []
    mocks = sorted({d for d in range(6, days, 7)} | ({days - 2} if days >= 3 else set()))
    taken: set[int] = set()
    for target in mocks:
        # On a no-study day the rehearsal moves to the nearest earlier day with room.
        options = (x for x in range(target, -1, -1) if free[x] >= MOCK_MINUTES and x not in taken)
        d = next(options, None)
        if d is None:
            continue
        taken.add(d)
        free[d] -= MOCK_MINUTES
        placed.append((d, Task("mock_exam", chapters[0], None, MOCK_MINUTES, 9, "exam_rehearsal")))
    revision_from = max(0, days - max(1, days // 4))
    learned: dict[str, int] = {}
    last_practice: dict[str, int] = {}
    order = sorted(
        tasks,
        key=lambda t: (
            {"learn": 0, "practice": 1, "revise": 2}[t.kind],
            -round(t.priority, 3),
            t.order,
        ),
    )
    unscheduled = 0
    for t in order:
        lo = t.not_before
        if t.kind == "practice" and t.concept_id in learned:
            lo = max(lo, learned[t.concept_id] + 1)
        if t.kind == "practice" and t.concept_id in last_practice:
            lo = max(lo, last_practice[t.concept_id] + 2)
        if t.kind == "revise":
            lo = max(lo, revision_from, last_practice.get(t.concept_id, -1) + 1)
        day = next((d for d in range(min(lo, days - 1), days) if free[d] >= t.minutes), None)
        if day is None:
            unscheduled += t.minutes
            continue
        free[day] -= t.minutes
        placed.append((day, t))
        if t.kind == "learn":
            learned[t.concept_id] = day
        elif t.kind == "practice":
            last_practice[t.concept_id] = day
    placed.sort(
        key=lambda x: (x[0], {"learn": 0, "practice": 1, "revise": 2, "mock_exam": 3}[x[1].kind])
    )
    return placed, unscheduled


def scope_concepts(db, revision_id: str, chapter_ids: list[str]) -> list[tuple[str, str]]:
    """Concepts in scope with checked questions, in the order the book teaches them."""
    from services.api.practice import LEARNER_READY
    from services.api.sources import BlockRow, PageRow

    rows = db.execute(
        select(QuestionRow.chapter_id, QuestionRow.concept_id, func.min(PageRow.pdf_page_index))
        .join(BlockRow, BlockRow.id == QuestionRow.block_id)
        .join(PageRow, PageRow.id == BlockRow.page_id)
        .where(
            QuestionRow.revision_id == revision_id,
            QuestionRow.chapter_id.in_(chapter_ids),
            QuestionRow.review_status.in_(LEARNER_READY),
        )
        .group_by(QuestionRow.chapter_id, QuestionRow.concept_id)
    ).all()
    return [(c, k) for c, k, _ in sorted(rows, key=lambda r: (r[2] is None, r[2], r[1]))]


def build_plan(db, uid: str, plan: StudyPlanRow, start: date, keep_minutes: dict[int, int]):
    from services.api.progress import LearningEventRow

    completed = {
        c
        for (c,) in db.execute(
            select(LearningEventRow.chapter_id).where(
                LearningEventRow.owner_uid == uid,
                LearningEventRow.revision_id == plan.revision_id,
                LearningEventRow.kind == "chapter_completed",
            )
        )
    }
    known = {c: s for (r, c), s in states(db, uid, plan.revision_id).items()}
    concepts = scope_concepts(db, plan.revision_id, plan.chapter_ids)
    capacity = plan.weekday_minutes or [plan.daily_minutes] * 7
    tasks = plan_tasks(concepts, known, completed)
    placements, unscheduled = schedule(
        start, plan.exam_date, capacity, tasks, plan.chapter_ids, keep_minutes
    )
    at = now()
    position = 0
    for d, t in placements:
        day = start + timedelta(d)
        position += 1
        db.add(
            StudyActivityRow(
                id=str(uuid4()), plan_id=plan.id, owner_uid=uid, day=day, position=position,
                kind=t.kind, chapter_id=t.chapter_id, concept_id=t.concept_id, minutes=t.minutes,
                status="planned", reason_code=t.reason, updated_at=at,
            )
        )  # fmt: skip
    plan.unscheduled_minutes = unscheduled
    plan.generated_at = at
    db.flush()


def plan_payload(db, plan: StudyPlanRow) -> dict:
    acts = db.scalars(
        select(StudyActivityRow)
        .where(StudyActivityRow.plan_id == plan.id)
        .order_by(StudyActivityRow.day, StudyActivityRow.position)
    ).all()
    return {
        "id": plan.id,
        "revision_id": plan.revision_id,
        "chapter_ids": plan.chapter_ids,
        "exam_date": plan.exam_date.isoformat(),
        "daily_minutes": plan.daily_minutes,
        "weekday_minutes": plan.weekday_minutes,
        "activities": [
            {
                "id": a.id,
                "day": a.day.isoformat(),
                "kind": a.kind,
                "chapter_id": a.chapter_id,
                "concept_id": a.concept_id,
                "minutes": a.minutes,
                "status": a.status,
                "reason_code": a.reason_code,
            }
            for a in acts
        ],  # fmt: skip
        "unscheduled_minutes": plan.unscheduled_minutes,
        "generated_at": stamp(plan.generated_at),
        "policy_version": "greedy-constrained-v1",
    }


def active_plan(db, uid: str) -> StudyPlanRow:
    plan = db.scalar(
        select(StudyPlanRow).where(StudyPlanRow.owner_uid == uid, StudyPlanRow.active.is_(True))
    )
    if plan is None:
        missing()
    if not practice_shown(db.get(RevisionRow, plan.revision_id)):
        missing()
    return plan


def create_study_plan(request: Request, user: User, db: DB, body: StudyPlanCreate):
    owner_lock(db, user.uid)
    r = db.get(RevisionRow, body.revision_id)
    if not practice_shown(r):
        missing()
    known = set(db.scalars(select(ChapterRow.id).where(ChapterRow.revision_id == r.id)))
    if not set(body.chapter_ids) <= known:
        missing()
    exam = date.fromisoformat(body.exam_date)
    today = date.today()
    if not today < exam <= today + timedelta(days=180):
        raise ApiError(422, ErrorCode.validation_error, "Choose an exam date within 180 days.")
    if body.weekday_minutes is not None and not any(body.weekday_minutes):
        raise ApiError(422, ErrorCode.validation_error, "Plan at least one study day a week.")
    for old in db.scalars(
        select(StudyPlanRow).where(
            StudyPlanRow.owner_uid == user.uid, StudyPlanRow.active.is_(True)
        )
    ):
        old.active = False
    plan = StudyPlanRow(
        id=str(uuid4()), owner_uid=user.uid, revision_id=r.id, chapter_ids=body.chapter_ids,
        exam_date=exam, daily_minutes=body.daily_minutes, weekday_minutes=body.weekday_minutes,
        unscheduled_minutes=0, generated_at=now(), active=True,
    )  # fmt: skip
    db.add(plan)
    db.flush()
    build_plan(db, user.uid, plan, today, {})
    from fastapi.responses import JSONResponse

    return JSONResponse(envelope(request, plan_payload(db, plan)), 201)


def get_study_plan(request: Request, user: User, db: DB):
    return envelope(request, plan_payload(db, active_plan(db, user.uid)))


def recalculate(db, uid: str, plan: StudyPlanRow) -> None:
    """Replan from today with current evidence; done and skipped history is kept, and an
    activity the learner moved to a future day keeps its place."""
    today = date.today()
    db.execute(
        delete(StudyActivityRow).where(
            StudyActivityRow.plan_id == plan.id,
            StudyActivityRow.status == "planned",
            StudyActivityRow.reason_code != "rescheduled",
        )
    )
    kept: dict[int, int] = {}
    for a in db.scalars(
        select(StudyActivityRow).where(
            StudyActivityRow.plan_id == plan.id,
            StudyActivityRow.day >= today,
            StudyActivityRow.status != "skipped",
        )
    ):
        d = (a.day - today).days
        kept[d] = kept.get(d, 0) + a.minutes
    build_plan(db, uid, plan, today, kept)


def recalculate_study_plan(request: Request, user: User, db: DB):
    owner_lock(db, user.uid)
    plan = active_plan(db, user.uid)
    recalculate(db, user.uid, plan)
    return envelope(request, plan_payload(db, plan))


def update_study_activity(
    request: Request, user: User, db: DB, activity_id: Id, body: StudyActivityPatch
):
    owner_lock(db, user.uid)
    a = db.get(StudyActivityRow, activity_id)
    if a is None or a.owner_uid != user.uid:
        missing()
    plan = db.get(StudyPlanRow, a.plan_id)
    if not plan.active:
        missing()
    if body.day is not None:
        day = date.fromisoformat(body.day)
        if not date.today() <= day < plan.exam_date:
            raise ApiError(422, ErrorCode.validation_error, "Move it to a day before the exam.")
        a.day, a.reason_code, a.status = day, "rescheduled", "planned"
    if body.status is not None:
        a.status = body.status
    a.updated_at = now()
    db.flush()
    if body.status == "skipped" or body.day is not None:
        recalculate(db, user.uid, plan)  # circumstances changed: the rest of the plan follows
    return envelope(request, plan_payload(db, plan))


# --- Read handlers ------------------------------------------------------------------------


def get_mastery(request: Request, user: User, db: DB, cursor: str = "0", limit: int = 50):
    items = [mastery_payload(s) for s in visible_states(db, user.uid)]
    start = int(cursor) if cursor.isdigit() else 0
    page = items[start : start + limit]
    nxt = str(start + limit) if start + limit < len(items) else None
    return envelope(request, {"items": page, "next_cursor": nxt})


def get_recommendations(request: Request, user: User, db: DB):
    items = recommendations(db, user.uid)
    return envelope(request, {"items": items, "next_cursor": None})


def analytics(db, uid: str) -> dict:
    from services.api.progress import LearningEventRow
    from services.api.revision import review_minutes

    attempts = db.execute(
        select(AttemptRow, AssessmentRow)
        .join(AssessmentRow, AssessmentRow.id == AttemptRow.assessment_id)
        .where(AttemptRow.owner_uid == uid, AttemptRow.state == "submitted")
        .order_by(AttemptRow.submitted_at.desc())
        .limit(200)
    ).all()
    # Time on a graded attempt, capped at an hour so an abandoned tab is not "study".
    seconds = sum(
        min(3600, max(0, (a.submitted_at - a.created_at).total_seconds())) for a, _ in attempts
    )
    events = db.scalars(select(KnowledgeEventRow).where(KnowledgeEventRow.owner_uid == uid)).all()
    by_kind: dict[str, list[int]] = {}
    for e in events:
        k = by_kind.setdefault(e.kind, [0, 0])
        k[0] += 1
        k[1] += int(e.correct)
    weeks: dict[date, list[int]] = {}
    today = date.today()
    first = today - timedelta(days=today.weekday()) - timedelta(weeks=7)
    for w in range(8):
        weeks[first + timedelta(weeks=w)] = [0, 0]
    for e in events:
        d = e.created_at.astimezone(timezone.utc).date()
        start = d - timedelta(days=d.weekday())
        if start in weeks:
            weeks[start][0] += 1
            weeks[start][1] += int(e.correct)
    completed = db.scalar(
        select(func.count(func.distinct(LearningEventRow.chapter_id))).where(
            LearningEventRow.owner_uid == uid, LearningEventRow.kind == "chapter_completed"
        )
    )
    recs = recommendations(db, uid)
    return {
        "practice_minutes": round(seconds / 60),
        "review_minutes": review_minutes(db, uid),
        "chapters_completed": completed or 0,
        "answered": len(events),
        "correct": sum(e.correct for e in events),
        "by_kind": by_kind,
        "attempts": summaries(db, [tuple(x) for x in attempts[:20]]),
        "mastery": [mastery_payload(s) for s in visible_states(db, uid)],
        "weekly": [
            {"week_start": k.isoformat(), "answered": v[0], "correct": v[1]}
            for k, v in sorted(weeks.items())
        ],
        "next_activity": recs[0] if recs else None,
        "reading_time_measured": False,
    }


def get_analytics(request: Request, user: User, db: DB):
    return envelope(request, analytics(db, user.uid))


HANDLERS = dict(
    getMastery=get_mastery,
    getRecommendations=get_recommendations,
    getAnalytics=get_analytics,
    createStudyPlan=create_study_plan,
    getStudyPlan=get_study_plan,
    recalculateStudyPlan=recalculate_study_plan,
    updateStudyActivity=update_study_activity,
)
