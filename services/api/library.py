"""A learner's library: the exact book files this learner holds (content_policy: learner copy).

The app adds an official NCTB book by downloading it from NCTB's own distribution on the device,
hashing it, and sending the SHA-256 here. Only a hash equal to the stored official file's is
accepted: a different edition or a damaged download adds nothing. From then on that learner,
and only that learner, gets the processed book (pages, search, AI Teacher, practice)."""

from datetime import UTC, datetime
from typing import Annotated

from fastapi import Path, Request
from sqlalchemy import DateTime, String, delete, select
from sqlalchemy.orm import Mapped, Session, mapped_column, object_session

from services.api.db import Base
from services.api.requests import DB, User, missing
from services.api.responses import ApiError, envelope
from services.api.schemas import ErrorCode, LibraryAdd


class LibraryRow(Base):
    __tablename__ = "learner_library"

    uid: Mapped[str] = mapped_column(String(128), primary_key=True)
    book_id: Mapped[str] = mapped_column(String(128), primary_key=True)
    source_sha256: Mapped[str] = mapped_column(String(64), primary_key=True)
    added_at: Mapped[datetime] = mapped_column(DateTime(timezone=True))


def learner(db: Session | None) -> str | None:
    """The signed-in learner of this request (set by identity.current_principal), if any."""
    if db is None:
        return None
    request = db.info.get("request")
    state = getattr(request, "state", None)
    return db.info.get("learner") or getattr(state, "uid", None)


def holds(r) -> bool:
    """Does this request's learner hold this revision's exact file? Cached per session."""
    db = object_session(r)
    uid = learner(db)
    if uid is None:
        return False
    cache = db.info.setdefault("library", {})
    if uid not in cache:
        cache[uid] = {
            (b, s)
            for b, s in db.execute(
                select(LibraryRow.book_id, LibraryRow.source_sha256).where(LibraryRow.uid == uid)
            )
        }
    return (r.book_id, r.source_sha256) in cache[uid]


def _official(db: Session, book_id: str | None, sha: str):
    from services.api.sources import RevisionRow

    match = RevisionRow.book_id == book_id if book_id else RevisionRow.source_sha256 == sha
    return db.scalars(
        select(RevisionRow).where(match, RevisionRow.source_kind == "official_pdf")
    ).all()


def add_to_library(request: Request, user: User, db: DB, body: LibraryAdd):
    rows = _official(db, body.book_id, body.source_sha256)
    if not rows:
        if body.book_id is None:  # an imported PDF that is no official book Adhyay has
            raise ApiError(404, ErrorCode.not_found, "No official book matches this file.")
        missing()
    match = next((r for r in rows if r.source_sha256 == body.source_sha256), None)
    if match is None:
        raise ApiError(
            409,
            ErrorCode.conflict,
            "This file is not an official edition Adhyay has. Download it again from NCTB.",
        )
    if db.get(LibraryRow, (user.uid, match.book_id, match.source_sha256)) is None:
        db.add(LibraryRow(uid=user.uid, book_id=match.book_id,
                          source_sha256=match.source_sha256, added_at=datetime.now(UTC)))  # fmt: skip
        db.flush()
    db.info.pop("library", None)
    return envelope(request, {"book_id": match.book_id, "revision_id": match.id,
                              "source_sha256": match.source_sha256, "in_library": True})  # fmt: skip


def remove_from_library(
    request: Request, user: User, db: DB, book_id: Annotated[str, Path(max_length=128)]
):
    db.execute(delete(LibraryRow).where(LibraryRow.uid == user.uid, LibraryRow.book_id == book_id))
    db.info.pop("library", None)
    return envelope(request, {"book_id": book_id, "in_library": False})


HANDLERS = dict(addToLibrary=add_to_library, removeFromLibrary=remove_from_library)
