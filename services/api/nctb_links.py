"""Official NCTB textbooks (F-02/13, N-01): the public 2026 catalogue's titles and the official
nctb.gov.bd page for each, with what Adhyay can actually do with the book.

`availability` is `ai_teacher` only when a revision of that exact book file is visible to this
deployment's learners (rights.student_visible: approved, validated, a current display grant);
otherwise `official_link`, and the learner opens the book on the government site. It is read
from the database on every request, so it never claims a book is processed when it is not."""

import json
from functools import cache
from pathlib import Path
from typing import Annotated, Literal

from fastapi import Query, Request
from sqlalchemy import select

from services.api import rights
from services.api.requests import DB, User
from services.api.sources import RevisionRow
from services.api.responses import envelope

DATA = Path(__file__).parent / "data" / "nctb-official-2026.json"


@cache
def catalogue() -> dict:
    return json.loads(DATA.read_text())


def official_books(
    request: Request,
    user: User,
    db: DB,
    grade: Annotated[int, Query(ge=6, le=10)],
    medium: Literal["bangla", "english"],
):
    group = str(grade) if grade <= 8 else "9-10"
    data = catalogue()
    rows = [b for b in data["books"] if b["grade"] == group and b["version"] == medium]
    ids = {f"nctb-2026-{b['token']}" for b in rows}
    usable = {
        r.book_id
        for r in db.scalars(select(RevisionRow).where(RevisionRow.book_id.in_(ids)))
        if rights.student_visible(r)
    }
    items = [
        {k: v for k, v in b.items() if k != "token"}
        | {
            "academic_year": data["academic_year"],
            "availability": (
                "ai_teacher" if f"nctb-2026-{b['token']}" in usable else "official_link"
            ),
        }
        for b in rows
    ]
    return envelope(request, {"items": items, "next_cursor": None})


HANDLERS = dict(listOfficialBooks=official_books)
