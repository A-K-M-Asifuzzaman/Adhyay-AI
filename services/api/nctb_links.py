"""Official NCTB textbooks: the public 2026 catalogue (198 listings, Classes 6-10) with the
official page and what this learner can do with each book now (content_policy):

- `available`: usable in Adhyay by this learner now (rights.student_visible: the learner
  holds the file, or a recorded grant covers its audience);
- `add_to_library`: Adhyay has processed this exact file; the app downloads it from `pdf_url`
  (NCTB's own distribution), checks `source_sha256`, and adds it;
- `official_link`: not processed here; it opens on nctb.gov.bd.

Read from the database on every request, so it never claims a book is processed when it is not."""

import json
from functools import cache
from pathlib import Path
from typing import Annotated, Literal

from fastapi import Query, Request
from sqlalchemy import select

from services.api import rights
from services.api.content_policy import official_pdf_url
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
    processed = {
        r.book_id: r
        for r in db.scalars(select(RevisionRow).where(RevisionRow.book_id.in_(ids)))
        if r.approved and r.technical_status == "technically_validated"
    }

    def item(b):
        book_id = f"nctb-2026-{b['token']}"
        r = processed.get(book_id)
        state = (
            "official_link" if r is None
            else "available" if rights.student_visible(r)
            else "add_to_library"
        )  # fmt: skip
        return {k: v for k, v in b.items() if k != "token"} | {
            "academic_year": data["academic_year"],
            "availability": state,
            "book_id": book_id,
            "pdf_url": official_pdf_url(book_id) if r is not None else None,
            "source_sha256": r.source_sha256 if r is not None else None,
        }

    items = [item(b) for b in rows]
    return envelope(request, {"items": items, "next_cursor": None})


HANDLERS = dict(listOfficialBooks=official_books)
