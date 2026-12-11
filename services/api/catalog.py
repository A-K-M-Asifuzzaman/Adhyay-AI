"""Curriculum catalogue. S1 persists only the NCTB secondary grade range (Classes 6–10)."""

from typing import Annotated

from fastapi import Depends, Query, Request
from sqlalchemy import CheckConstraint, SmallInteger, String, select
from sqlalchemy.orm import Mapped, Session, mapped_column

from services.api.db import Base, get_db
from services.api.identity import Principal, current_principal
from services.api.responses import envelope


class GradeRow(Base):
    __tablename__ = "grades"
    __table_args__ = (
        CheckConstraint("numeric_grade BETWEEN 6 AND 10", name="numeric_grade_range"),
    )

    # Wire IDs stay opaque strings ("grade-6") to remain compatible with the v1 fixtures.
    id: Mapped[str] = mapped_column(String(32), primary_key=True)
    numeric_grade: Mapped[int] = mapped_column(SmallInteger, unique=True)


Cursor = Annotated[str, Query(pattern=r"^[0-9]{1,6}$")]
Limit = Annotated[int, Query(ge=1, le=100)]


def list_grades(
    request: Request,
    _: Annotated[Principal, Depends(current_principal)],
    db: Annotated[Session, Depends(get_db)],
    cursor: Cursor = "0",
    limit: Limit = 20,
):
    # ponytail: offset cursor over a five-row table; switch to keyset cursors for large lists.
    offset = int(cursor)
    rows = db.scalars(
        select(GradeRow).order_by(GradeRow.numeric_grade).offset(offset).limit(limit + 1)
    ).all()
    more = len(rows) > limit
    return envelope(
        request,
        {
            "items": [{"id": r.id, "grade": r.numeric_grade} for r in rows[:limit]],
            "next_cursor": str(offset + limit) if more else None,
        },
    )
