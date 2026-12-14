"""R-03: AI Teacher conversations (history, restore, rename, delete), answer feedback and
server-side cancellation of in-flight turns.

A conversation is a tutor session; its turns are the stored, verified tutor turns. Nothing
here creates answers: history re-verifies each stored answer against the pages in force now
(tutor.replayable), so a revoked or narrowed grant also governs old conversations.

Privacy: every query is scoped to the signed-in learner; another learner's conversation,
turn or feedback is indistinguishable from a missing one (404).

Deletion (data-retention boundary): deleting a conversation removes it from history at once,
erases the learner's questions and the stored answers, and deletes its feedback. Kept, without
any text: the turn rows' citation issuance records (which passages were shown and when; they
meter the learner's daily excerpt allowance, so deleting cannot reset it) and AI-spend ledger
amounts.
"""

import asyncio
from datetime import datetime, timezone
from uuid import uuid4

from fastapi import Request
from sqlalchemy import DateTime, ForeignKey, String, Text, UniqueConstraint, func, select
from sqlalchemy.orm import Mapped, mapped_column

from services.api.db import Base
from services.api.requests import DB, Key, User, missing
from services.api.responses import ApiError, envelope
from services.api.schemas import (
    ConversationPatch,
    ErrorCode,
    FeedbackCreate,
    Id,
    Scope,
    TurnCancel,
)
from services.api.sources import TutorSessionRow, TutorTurnRow

TITLE_CHARS = 60


class FeedbackRow(Base):
    __tablename__ = "tutor_feedback"
    __table_args__ = (UniqueConstraint("owner_uid", "turn_id"),)
    id: Mapped[str] = mapped_column(String(128), primary_key=True)
    owner_uid: Mapped[str] = mapped_column(String(128))
    turn_id: Mapped[str] = mapped_column(ForeignKey("tutor_turns.id", ondelete="CASCADE"))
    rating: Mapped[str] = mapped_column(String(32))
    comment: Mapped[str | None] = mapped_column(Text)
    created_at: Mapped[datetime] = mapped_column(DateTime(timezone=True))
    updated_at: Mapped[datetime] = mapped_column(DateTime(timezone=True))


def now() -> datetime:
    return datetime.now(timezone.utc)


def stamp(value: datetime | None) -> str:
    return (value or now()).isoformat()


def owned_session(db, uid: str, session_id: str) -> TutorSessionRow:
    """This learner's conversation, not deleted; anything else is missing (404)."""
    s = db.scalar(
        select(TutorSessionRow).where(
            TutorSessionRow.id == session_id,
            TutorSessionRow.owner_uid == uid,
            TutorSessionRow.deleted_at.is_(None),
        )
    )
    if s is None:
        missing()
    return s


def owned_turn(db, uid: str, turn_id: str) -> TutorTurnRow:
    t = db.scalar(
        select(TutorTurnRow)
        .join(TutorSessionRow)
        .where(
            TutorTurnRow.id == turn_id,
            TutorSessionRow.owner_uid == uid,
            TutorSessionRow.deleted_at.is_(None),
        )
    )
    if t is None:
        missing()
    return t


def scope_state(db, s: TutorSessionRow):
    """(revision, scope) if the book is still available to this learner, else None."""
    from services.api.reader import validate_scope

    try:
        return validate_scope(db, Scope.model_validate(s.scope))
    except ApiError:
        return None


def summary(db, s: TutorSessionRow) -> dict:
    turns = select(TutorTurnRow).where(TutorTurnRow.session_id == s.id)
    count = db.scalar(select(func.count()).select_from(turns.subquery()))
    first = db.scalar(
        select(TutorTurnRow.question)
        .where(TutorTurnRow.session_id == s.id)
        .order_by(TutorTurnRow.created_at, TutorTurnRow.id)
        .limit(1)
    )
    title = s.title or _clip(first) or ("নতুন কথোপকথন" if s.scope.get("medium") == "bangla"
                                        else "New conversation")  # fmt: skip
    return dict(
        id=s.id, title=title, mode=s.mode, book_id=s.scope["book_id"],
        revision_id=s.scope["revision_id"], chapter_ids=s.scope.get("chapter_ids") or [],
        grade=s.scope["grade"], medium=s.scope["medium"], created_at=stamp(s.created_at),
        updated_at=stamp(s.updated_at or s.created_at), turn_count=count,
        available=scope_state(db, s) is not None,
    )  # fmt: skip


def _clip(text: str | None) -> str | None:
    if not text:
        return None
    text = " ".join(text.split())
    return text if len(text) <= TITLE_CHARS else text[: TITLE_CHARS - 1].rstrip() + "…"


def page_args(cursor: str, limit: int) -> tuple[int, int]:
    return (int(cursor) if cursor.isdigit() else 0), max(1, min(limit, 50))


def list_sessions(request: Request, user: User, db: DB, cursor: str = "0", limit: int = 20):
    start, limit = page_args(cursor, limit)
    rows = db.scalars(
        select(TutorSessionRow)
        .where(TutorSessionRow.owner_uid == user.uid, TutorSessionRow.deleted_at.is_(None))
        .order_by(
            func.coalesce(TutorSessionRow.updated_at, TutorSessionRow.created_at).desc(),
            TutorSessionRow.id,
        )
        .offset(start)
        .limit(limit + 1)
    ).all()
    items = [summary(db, s) for s in rows[:limit]]
    return envelope(
        request, {"items": items, "next_cursor": str(start + limit) if len(rows) > limit else None}
    )


def get_session(request: Request, user: User, db: DB, session_id: Id):
    s = owned_session(db, user.uid, session_id)
    return envelope(request, summary(db, s) | {"scope": s.scope})


def rename_session(request: Request, user: User, db: DB, session_id: Id, body: ConversationPatch):
    s = owned_session(db, user.uid, session_id)
    s.title = " ".join(body.title.split())[:120]
    db.flush()
    return envelope(request, summary(db, s) | {"scope": s.scope})


def delete_session(request: Request, user: User, db: DB, session_id: Id):
    """Remove from history and erase its text now (see the module note on what is kept)."""
    s = owned_session(db, user.uid, session_id)
    turns = list(db.scalars(select(TutorTurnRow).where(TutorTurnRow.session_id == s.id)))
    for f in db.scalars(select(FeedbackRow).where(FeedbackRow.turn_id.in_([t.id for t in turns]))):
        db.delete(f)
    for t in turns:
        t.question, t.events, t.follow_up_to = None, [], None
    s.title, s.deleted_at = None, now()
    db.flush()
    return envelope(request, {"id": session_id, "deleted": True})


def feedback_payload(f) -> dict:
    return dict(id=f.id, accepted=True, turn_id=f.turn_id, rating=f.rating, comment=f.comment,
                updated_at=stamp(f.updated_at))  # fmt: skip


def list_turns(
    request: Request, user: User, db: DB, session_id: Id, cursor: str = "0", limit: int = 20
):
    """A conversation's turns, oldest first, each answer re-verified and shown under the
    display terms in force now. A book no longer available: 403, nothing shown."""
    from services.api.reader import evidence
    from services.api.tutor import replayable

    s = owned_session(db, user.uid, session_id)
    state = scope_state(db, s)
    if state is None:
        raise ApiError(403, ErrorCode.forbidden, "This book is no longer available to you.")
    r, scope = state
    records = evidence(db, r, scope.chapter_ids, scope.page_id)
    start, limit = page_args(cursor, limit)
    rows = db.scalars(
        select(TutorTurnRow)
        .where(TutorTurnRow.session_id == s.id)
        .order_by(TutorTurnRow.created_at, TutorTurnRow.id)
        .offset(start)
        .limit(limit + 1)
    ).all()
    feedback = {
        f.turn_id: f
        for f in db.scalars(
            select(FeedbackRow).where(
                FeedbackRow.owner_uid == user.uid,
                FeedbackRow.turn_id.in_([t.id for t in rows[:limit]]),
            )
        )
    }
    items = []
    for t in rows[:limit]:
        _, _, shown = replayable(db, t, r, scope, records)
        items.append(dict(
            id=t.id, question=t.question, language=t.language, mode=t.mode or s.mode,
            follow_up_to=t.follow_up_to, created_at=stamp(t.created_at),
            answer=shown.model_dump(mode="json"),
            feedback=feedback_payload(feedback[t.id]) if t.id in feedback else None,
        ))  # fmt: skip
    return envelope(
        request, {"items": items, "next_cursor": str(start + limit) if len(rows) > limit else None}
    )


def create_feedback(
    request: Request, user: User, db: DB, body: FeedbackCreate, idempotency_key: Key
):
    """One rating per learner per answer; sending again replaces it. Feedback is stored for
    review and aggregate quality indicators only: it never changes models, textbook content
    or verification rules."""
    from fastapi.responses import JSONResponse

    owned_turn(db, user.uid, body.turn_id)
    f = db.scalar(
        select(FeedbackRow).where(
            FeedbackRow.owner_uid == user.uid, FeedbackRow.turn_id == body.turn_id
        )
    )
    at = now()
    comment = body.comment.strip() if body.comment and body.comment.strip() else None
    if f is None:
        f = FeedbackRow(id=str(uuid4()), owner_uid=user.uid, turn_id=body.turn_id,
                        rating=body.rating, comment=comment, created_at=at, updated_at=at)  # fmt: skip
        db.add(f)
    else:
        f.rating, f.comment, f.updated_at = body.rating, comment, at
    db.flush()
    return JSONResponse(envelope(request, feedback_payload(f)), 201)


def delete_feedback(request: Request, user: User, db: DB, feedback_id: Id):
    f = db.scalar(
        select(FeedbackRow).where(FeedbackRow.id == feedback_id, FeedbackRow.owner_uid == user.uid)
    )
    if f is None:
        missing()
    db.delete(f)
    db.flush()
    return envelope(request, {"id": feedback_id, "deleted": True})


# --- Cancellation -------------------------------------------------------------------------
# In-flight turns of this process, by (learner, conversation, Idempotency-Key).
# ponytail: per-process registry; several API workers would need a shared one (Redis/DB).
INFLIGHT: dict[tuple[str, str, str], asyncio.Task] = {}


async def cancellable(request: Request, uid: str, session_id: str, key: str, work):
    """Run a turn's answering work so the learner can cancel it, and stop it if the client
    disconnects. Cancelling drops its queued embedding and rerank work (PassBatcher); a model
    pass already running on the GPU finishes and its result is discarded, and a provider call
    is abandoned (its connection closed), not undone. Nothing of a cancelled turn is stored."""
    task = asyncio.ensure_future(work())
    slot = (uid, session_id, key)
    INFLIGHT[slot] = task

    async def watch():
        while not task.done():
            if await request.is_disconnected():
                task.cancel()
                return
            await asyncio.sleep(0.25)

    watcher = asyncio.create_task(watch())
    try:
        return await task
    except asyncio.CancelledError:
        current = asyncio.current_task()
        if current is not None and current.cancelling():
            raise  # this request itself is being cancelled (shutdown)
        raise ApiError(409, ErrorCode.cancelled, "The question was cancelled.") from None
    finally:
        watcher.cancel()
        if not task.done():
            task.cancel()
        if INFLIGHT.get(slot) is task:
            del INFLIGHT[slot]


async def cancel_turn(request: Request, user: User, db: DB, session_id: Id, body: TurnCancel):
    """Cancel this learner's in-flight turn in this conversation (named by the Idempotency-Key
    it was sent with). Idempotent; another learner's turn is never reachable."""
    owned_session(db, user.uid, session_id)
    task = INFLIGHT.get((user.uid, session_id, body.idempotency_key))
    if task is None or task.done():
        return envelope(request, {"state": "not_running"})
    task.cancel()
    return envelope(request, {"state": "cancelled"})


HANDLERS = dict(
    listSessions=list_sessions,
    getSession=get_session,
    renameSession=rename_session,
    deleteSession=delete_session,
    listTurns=list_turns,
    cancelTurn=cancel_turn,
    createFeedback=create_feedback,
    deleteFeedback=delete_feedback,
)
