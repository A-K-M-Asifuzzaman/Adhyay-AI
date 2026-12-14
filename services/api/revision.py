"""F-06 revision: personal notes linked to textbook pages, flashcard decks and spaced
repetition with FSRS-4.5 (default parameters, desired retention 0.9). Everything here is the
learner's own data: every query is filtered by owner, and another learner's record is
indistinguishable from a missing one. No content is generated: cards are written by the
learner or copied from the self-authored question bank after a mistake."""

import hashlib
import math
import unicodedata
from datetime import datetime, timedelta

from fastapi import Request
from fastapi.responses import JSONResponse
from sqlalchemy import DateTime, Float, ForeignKey, Integer, String, Text, func, or_, select
from sqlalchemy.orm import Mapped, mapped_column

from services.api.db import Base
from services.api.practice import AnswerRow, AttemptRow, QuestionRow, now, practice_shown, stamp
from services.api.requests import DB, User, missing, owner_lock
from services.api.responses import ApiError, envelope
from services.api.rights import display_terms, student_visible
from services.api.schemas import (
    CardCreate,
    CardPatch,
    DeckCreate,
    ErrorCode,
    Id,
    MistakeCardsRequest,
    NoteCreate,
    NotePatch,
    ReviewCreate,
)
from services.api.sources import BlockRow, ChapterRow, PageRow, RevisionRow

MAX_NOTES = 2000
MAX_CARDS = 5000

# --- FSRS-4.5 -----------------------------------------------------------------------------
# Default weights from the open-source FSRS-4.5 release. They are population defaults, not
# fitted to Adhyay learners; optimisation needs real review logs (kept in flashcard_reviews).
W = (0.4872, 1.4003, 3.7145, 13.8206, 5.1618, 1.2298, 0.8975, 0.031, 1.6474, 0.1367, 1.0461,
     2.1072, 0.0793, 0.3246, 1.587, 0.2272, 2.8755)  # fmt: skip
DECAY, FACTOR, RETENTION = -0.5, 19 / 81, 0.9
RELEARN = timedelta(minutes=10)


def retrievability(elapsed_days: float, stability: float) -> float:
    return (1 + FACTOR * elapsed_days / stability) ** DECAY


def interval_days(stability: float) -> int:
    days = stability / FACTOR * (RETENTION ** (1 / DECAY) - 1)
    return max(1, min(36500, round(days)))


def _clamp(d: float) -> float:
    return min(10.0, max(1.0, d))


def initial_difficulty(rating: int) -> float:
    return _clamp(W[4] - (rating - 3) * W[5])


def next_state(stability, difficulty, elapsed_days: float, rating: int):
    """(stability, difficulty) after a review; None/None for a card never reviewed."""
    if stability is None:
        return W[rating - 1], initial_difficulty(rating)
    r = retrievability(elapsed_days, stability)
    d = _clamp(W[7] * initial_difficulty(3) + (1 - W[7]) * (difficulty - W[6] * (rating - 3)))
    if rating == 1:
        s = (
            W[11]
            * difficulty ** -W[12]
            * ((stability + 1) ** W[13] - 1)
            * math.exp(W[14] * (1 - r))
        )
        return min(s, stability), d
    bonus = (W[15] if rating == 2 else 1) * (W[16] if rating == 4 else 1)
    growth = (
        math.exp(W[8]) * (11 - difficulty) * stability ** -W[9] * (math.exp(W[10] * (1 - r)) - 1)
    )
    return stability * (1 + growth * bonus), d


class NoteRow(Base):
    __tablename__ = "notes"
    id: Mapped[str] = mapped_column(String(128), primary_key=True)
    owner_uid: Mapped[str] = mapped_column(String(128), index=True)
    revision_id: Mapped[str] = mapped_column(ForeignKey("source_revisions.id"))
    chapter_id: Mapped[str] = mapped_column(String(128))
    page_id: Mapped[str | None] = mapped_column(ForeignKey("source_pages.id"))
    quote: Mapped[str | None] = mapped_column(Text)
    body: Mapped[str] = mapped_column(Text)
    created_at: Mapped[datetime] = mapped_column(DateTime(timezone=True))
    updated_at: Mapped[datetime] = mapped_column(DateTime(timezone=True))


class DeckRow(Base):
    __tablename__ = "flashcard_decks"
    id: Mapped[str] = mapped_column(String(128), primary_key=True)
    owner_uid: Mapped[str] = mapped_column(String(128), index=True)
    title: Mapped[str] = mapped_column(String(120))
    revision_id: Mapped[str | None] = mapped_column(ForeignKey("source_revisions.id"))
    chapter_id: Mapped[str | None] = mapped_column(String(128))
    created_at: Mapped[datetime] = mapped_column(DateTime(timezone=True))


class CardRow(Base):
    __tablename__ = "flashcards"
    id: Mapped[str] = mapped_column(String(128), primary_key=True)
    deck_id: Mapped[str] = mapped_column(ForeignKey("flashcard_decks.id"), index=True)
    owner_uid: Mapped[str] = mapped_column(String(128), index=True)
    front: Mapped[str] = mapped_column(Text)
    back: Mapped[str] = mapped_column(Text)
    concept_id: Mapped[str | None] = mapped_column(String(128))
    page_id: Mapped[str | None] = mapped_column(ForeignKey("source_pages.id"))
    source: Mapped[str] = mapped_column(String(16))
    state: Mapped[str] = mapped_column(String(16))
    stability: Mapped[float | None] = mapped_column(Float)
    difficulty: Mapped[float | None] = mapped_column(Float)
    reps: Mapped[int] = mapped_column(Integer)
    lapses: Mapped[int] = mapped_column(Integer)
    due: Mapped[datetime] = mapped_column(DateTime(timezone=True), index=True)
    last_review: Mapped[datetime | None] = mapped_column(DateTime(timezone=True))
    created_at: Mapped[datetime] = mapped_column(DateTime(timezone=True))


class ReviewRow(Base):
    __tablename__ = "flashcard_reviews"
    id: Mapped[int] = mapped_column(Integer, primary_key=True, autoincrement=True)
    card_id: Mapped[str] = mapped_column(ForeignKey("flashcards.id"), index=True)
    owner_uid: Mapped[str] = mapped_column(String(128), index=True)
    rating: Mapped[int] = mapped_column(Integer)
    reviewed_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), index=True)
    elapsed_days: Mapped[float] = mapped_column(Float)
    scheduled_days: Mapped[float] = mapped_column(Float)
    stability: Mapped[float] = mapped_column(Float)
    difficulty: Mapped[float] = mapped_column(Float)
    duration_ms: Mapped[int] = mapped_column(Integer)


def mine(db, model, uid: str, object_id: str):
    row = db.get(model, object_id)
    if row is None or row.owner_uid != uid:
        missing()
    return row


def visible(db, revision_id: str | None) -> bool:
    if revision_id is None:
        return True
    r = db.get(RevisionRow, revision_id)
    return r is not None and student_visible(r)


# --- Notes --------------------------------------------------------------------------------


def note_payload(db, n: NoteRow) -> dict:
    chapter = db.get(ChapterRow, n.chapter_id)
    page = db.get(PageRow, n.page_id) if n.page_id else None
    return {
        "id": n.id, "revision_id": n.revision_id, "chapter_id": n.chapter_id,
        "chapter_title": chapter.title if chapter else "", "page_id": n.page_id,
        "printed_page_label": page.printed_page_label if page else None,
        "quote": n.quote, "body": n.body,
        "created_at": stamp(n.created_at), "updated_at": stamp(n.updated_at),
    }  # fmt: skip


def create_note(request: Request, user: User, db: DB, body: NoteCreate):
    owner_lock(db, user.uid)
    previous = db.get(NoteRow, body.id)
    if previous is not None:
        if previous.owner_uid != user.uid:
            raise ApiError(409, ErrorCode.conflict, "Choose another note id.")
        return JSONResponse(envelope(request, note_payload(db, previous)), 201)
    r = db.get(RevisionRow, body.revision_id)
    if r is None or not student_visible(r):
        missing()
    page = None
    if body.page_id:
        page = db.get(PageRow, body.page_id)
        if page is None or page.revision_id != r.id:
            missing()
    chapter_id = body.chapter_id or (page.chapter_id if page else None)
    chapter = db.get(ChapterRow, chapter_id) if chapter_id else None
    if chapter is None or chapter.revision_id != r.id or (page and page.chapter_id != chapter.id):
        missing()
    if body.quote is not None:
        # A saved highlight must be the book's own words, within this book's excerpt allowance.
        limit = display_terms(r).max_excerpt_chars
        text = " ".join(unicodedata.normalize("NFC", page.original_text if page else "").split())
        quote = " ".join(unicodedata.normalize("NFC", body.quote).split())
        if page is None or quote not in text or (limit is not None and len(quote) > limit):
            raise ApiError(422, ErrorCode.validation_error, "Highlight text from this page only.")
    if not body.quote and not body.body.strip():
        raise ApiError(422, ErrorCode.validation_error, "Write a note or keep a highlight.")
    count = db.scalar(
        select(func.count()).select_from(NoteRow).where(NoteRow.owner_uid == user.uid)
    )
    if count >= MAX_NOTES:
        raise ApiError(429, ErrorCode.quota_exceeded, "Note limit reached.")
    at = now()
    n = NoteRow(
        id=body.id, owner_uid=user.uid, revision_id=r.id, chapter_id=chapter.id,
        page_id=page.id if page else None, quote=body.quote, body=body.body, created_at=at,
        updated_at=at,
    )  # fmt: skip
    db.add(n)
    db.flush()
    return JSONResponse(envelope(request, note_payload(db, n)), 201)


def list_notes(
    request: Request,
    user: User,
    db: DB,
    q: str | None = None,
    chapter_id: str | None = None,
    cursor: str = "0",
    limit: int = 50,
):
    query = select(NoteRow).where(NoteRow.owner_uid == user.uid)
    if chapter_id:
        query = query.where(NoteRow.chapter_id == chapter_id)
    if q:
        term = f"%{q.strip()[:100].replace('%', '').replace('_', '')}%"
        query = query.where(or_(NoteRow.body.ilike(term), NoteRow.quote.ilike(term)))
    start = int(cursor) if cursor.isdigit() else 0
    limit = max(1, min(limit, 100))
    rows = db.scalars(
        query.order_by(NoteRow.updated_at.desc(), NoteRow.id).offset(start).limit(limit + 1)
    ).all()
    items = [note_payload(db, n) for n in rows[:limit] if visible(db, n.revision_id)]
    nxt = str(start + limit) if len(rows) > limit else None
    return envelope(request, {"items": items, "next_cursor": nxt})


def update_note(request: Request, user: User, db: DB, note_id: Id, body: NotePatch):
    n = mine(db, NoteRow, user.uid, note_id)
    if not body.body.strip() and not n.quote:
        raise ApiError(422, ErrorCode.validation_error, "Write a note or keep a highlight.")
    n.body, n.updated_at = body.body, now()
    db.flush()
    return envelope(request, note_payload(db, n))


def delete_note(request: Request, user: User, db: DB, note_id: Id):
    db.delete(mine(db, NoteRow, user.uid, note_id))
    db.flush()
    return envelope(request, {"id": note_id, "deleted": True})


# --- Flashcards ---------------------------------------------------------------------------


def deck_payload(db, d: DeckRow) -> dict:
    count, due = db.execute(
        select(func.count(), func.count().filter(CardRow.due <= now())).where(
            CardRow.deck_id == d.id
        )
    ).one()
    return {"id": d.id, "title": d.title, "revision_id": d.revision_id,
            "chapter_id": d.chapter_id, "card_count": count, "due_count": due}  # fmt: skip


def card_payload(c: CardRow, weak: set[str] = frozenset()) -> dict:
    return {
        "id": c.id, "deck_id": c.deck_id, "front": c.front, "back": c.back,
        "concept_id": c.concept_id, "page_id": c.page_id, "source": c.source, "state": c.state,
        "due": stamp(c.due), "stability": c.stability, "difficulty": c.difficulty,
        "reps": c.reps, "lapses": c.lapses, "weak_concept": c.concept_id in weak,
    }  # fmt: skip


def create_deck(request: Request, user: User, db: DB, body: DeckCreate):
    owner_lock(db, user.uid)
    previous = db.get(DeckRow, body.id)
    if previous is not None:
        if previous.owner_uid != user.uid:
            raise ApiError(409, ErrorCode.conflict, "Choose another deck id.")
        return JSONResponse(envelope(request, deck_payload(db, previous)), 201)
    if body.revision_id and not visible(db, body.revision_id):
        missing()
    d = DeckRow(id=body.id, owner_uid=user.uid, title=body.title, revision_id=body.revision_id,
                chapter_id=body.chapter_id, created_at=now())  # fmt: skip
    db.add(d)
    db.flush()
    return JSONResponse(envelope(request, deck_payload(db, d)), 201)


def list_decks(request: Request, user: User, db: DB, cursor: str = "0", limit: int = 50):
    rows = db.scalars(
        select(DeckRow)
        .where(DeckRow.owner_uid == user.uid)
        .order_by(DeckRow.created_at, DeckRow.id)
    ).all()
    items = [deck_payload(db, d) for d in rows if visible(db, d.revision_id)]
    return envelope(request, {"items": items, "next_cursor": None})


def new_card(db, uid, deck_id, card_id, front, back, concept, page, source) -> CardRow:
    at = now()
    c = CardRow(
        id=card_id, deck_id=deck_id, owner_uid=uid, front=front, back=back, concept_id=concept,
        page_id=page, source=source, state="new", stability=None, difficulty=None, reps=0,
        lapses=0, due=at, last_review=None, created_at=at,
    )  # fmt: skip
    db.add(c)
    return c


def create_card(request: Request, user: User, db: DB, body: CardCreate):
    owner_lock(db, user.uid)
    previous = db.get(CardRow, body.id)
    if previous is not None:
        if previous.owner_uid != user.uid:
            raise ApiError(409, ErrorCode.conflict, "Choose another card id.")
        return JSONResponse(envelope(request, card_payload(previous)), 201)
    deck = mine(db, DeckRow, user.uid, body.deck_id)
    if body.page_id:
        page = db.get(PageRow, body.page_id)
        if page is None or not visible(db, page.revision_id):
            missing()
    count = db.scalar(
        select(func.count()).select_from(CardRow).where(CardRow.owner_uid == user.uid)
    )
    if count >= MAX_CARDS:
        raise ApiError(429, ErrorCode.quota_exceeded, "Card limit reached.")
    c = new_card(db, user.uid, deck.id, body.id, body.front, body.back, body.concept_id,
                 body.page_id, "learner")  # fmt: skip
    db.flush()
    return JSONResponse(envelope(request, card_payload(c)), 201)


def update_card(request: Request, user: User, db: DB, card_id: Id, body: CardPatch):
    c = mine(db, CardRow, user.uid, card_id)
    if body.front is not None:
        c.front = body.front
    if body.back is not None:
        c.back = body.back
    db.flush()
    return envelope(request, card_payload(c))


def delete_card(request: Request, user: User, db: DB, card_id: Id):
    c = mine(db, CardRow, user.uid, card_id)
    for r in db.scalars(select(ReviewRow).where(ReviewRow.card_id == c.id)):
        db.delete(r)
    db.delete(c)
    db.flush()
    return envelope(request, {"id": card_id, "deleted": True})


def weak_concepts(db, uid: str) -> set[str]:
    from services.api.learning import label, states

    return {
        c
        for (_, c), s in states(db, uid).items()
        if label(s.p_mastery, s.answers) == "needs_practice"
    }


def due_count(db, uid: str) -> int:
    return db.scalar(
        select(func.count())
        .select_from(CardRow)
        .where(CardRow.owner_uid == uid, CardRow.due <= now())
    )


def review_minutes(db, uid: str) -> int:
    ms = db.scalar(
        select(func.coalesce(func.sum(func.least(ReviewRow.duration_ms, 300000)), 0)).where(
            ReviewRow.owner_uid == uid
        )
    )
    return round(ms / 60000)


def get_queue(request: Request, user: User, db: DB, limit: int = 50):
    """Due cards for today: weak-concept cards first (from the learner model), then oldest due."""
    weak = weak_concepts(db, user.uid)
    due = db.scalars(
        select(CardRow).where(CardRow.owner_uid == user.uid, CardRow.due <= now())
    ).all()
    due = [c for c in due if visible(db, db.get(DeckRow, c.deck_id).revision_id)]
    due.sort(key=lambda c: (c.concept_id not in weak, c.due, c.id))
    start = now().replace(hour=0, minute=0, second=0, microsecond=0)
    reviewed = db.scalar(
        select(func.count())
        .select_from(ReviewRow)
        .where(ReviewRow.owner_uid == user.uid, ReviewRow.reviewed_at >= start)
    )
    return envelope(
        request,
        {
            "cards": [card_payload(c, weak) for c in due[: max(1, min(limit, 100))]],
            "due_count": len(due),
            "new_count": sum(c.state == "new" for c in due),
            "reviewed_today": reviewed,
            "policy_version": "fsrs-4.5-default",
        },
    )


def review_card(request: Request, user: User, db: DB, card_id: Id, body: ReviewCreate):
    owner_lock(db, user.uid)
    c = mine(db, CardRow, user.uid, card_id)
    at = now()
    elapsed = 0.0 if c.last_review is None else (at - c.last_review).total_seconds() / 86400
    c.stability, c.difficulty = next_state(c.stability, c.difficulty, elapsed, body.rating)
    if body.rating == 1:
        c.lapses += int(c.state == "review")
        c.state = "relearning" if c.state == "review" else "learning"
        c.due, scheduled = at + RELEARN, RELEARN.total_seconds() / 86400
    else:
        days = interval_days(c.stability)
        c.state, c.due, scheduled = "review", at + timedelta(days=days), days
    c.reps += 1
    c.last_review = at
    db.add(
        ReviewRow(card_id=c.id, owner_uid=user.uid, rating=body.rating, reviewed_at=at,
                  elapsed_days=elapsed, scheduled_days=scheduled, stability=c.stability,
                  difficulty=c.difficulty, duration_ms=body.duration_ms)
    )  # fmt: skip
    db.flush()
    return envelope(request, card_payload(c, weak_concepts(db, user.uid)))


def cards_from_mistakes(request: Request, user: User, db: DB, body: MistakeCardsRequest):
    """Copy the questions this learner last answered wrong into a "Mistakes" deck: the stored
    bank question (self-authored, or AI-generated and machine-checked), its answer and its
    explanation. Nothing is generated here."""
    owner_lock(db, user.uid)
    r = db.get(RevisionRow, body.revision_id)
    if not practice_shown(r):
        missing()
    rows = db.execute(
        select(AnswerRow.question_id, AnswerRow.correct)
        .join(AttemptRow, AttemptRow.id == AnswerRow.attempt_id)
        .join(QuestionRow, QuestionRow.id == AnswerRow.question_id)
        .where(AttemptRow.owner_uid == user.uid, QuestionRow.revision_id == r.id)
        .order_by(AttemptRow.submitted_at)
    ).all()
    last = dict(rows)
    wrong = [qid for qid, ok in last.items() if not ok]
    deck_id = "mistakes-" + hashlib.sha256(f"{user.uid}:{r.id}".encode()).hexdigest()[:24]
    deck = db.get(DeckRow, deck_id)
    if deck is not None and deck.owner_uid != user.uid:
        raise ApiError(409, ErrorCode.conflict, "Deck id collision; retry.")
    if deck is None:
        deck = DeckRow(id=deck_id, owner_uid=user.uid, title="Mistakes", revision_id=r.id,
                       chapter_id=None, created_at=now())  # fmt: skip
        db.add(deck)
        db.flush()
    created = existing = 0
    for qid in wrong:
        card_id = f"{deck_id}-{qid}"[:128]
        if db.get(CardRow, card_id) is not None:
            existing += 1
            continue
        q = db.get(QuestionRow, qid)
        page_id = db.get(BlockRow, q.block_id).page_id
        if q.kind in ("mcq", "true_false"):
            answer = next(o["text"] for o in q.options if o["id"] == q.correct_option_id)
        elif q.kind == "numeric":
            unit = q.answer.get("unit")
            answer = f"{q.answer['value']} {unit}".strip() if unit else q.answer["value"]
        else:
            answer = q.answer["accepted"][0]
        new_card(db, user.uid, deck.id, card_id, q.prompt, f"{answer}\n\n{q.rationale}",
                 q.concept_id, page_id, "mistake")  # fmt: skip
        created += 1
    db.flush()
    return envelope(request, {"deck_id": deck.id, "created": created, "existing": existing})


HANDLERS = dict(
    listNotes=list_notes,
    createNote=create_note,
    updateNote=update_note,
    deleteNote=delete_note,
    listDecks=list_decks,
    createDeck=create_deck,
    createCard=create_card,
    updateCard=update_card,
    deleteCard=delete_card,
    getReviewQueue=get_queue,
    reviewCard=review_card,
    cardsFromMistakes=cards_from_mistakes,
)
