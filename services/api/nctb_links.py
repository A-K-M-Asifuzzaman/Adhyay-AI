"""Official NCTB textbooks, by link only (F-02/13): the public 2026 catalogue's titles and
the official nctb.gov.bd page for each. The learner opens the book on the government site;
Adhyay stores, shows and processes none of its content, so no content grant is involved."""

import json
from functools import cache
from pathlib import Path
from typing import Annotated, Literal

from fastapi import Query, Request

from services.api.requests import User
from services.api.responses import envelope

DATA = Path(__file__).parent / "data" / "nctb-official-2026.json"


@cache
def catalogue() -> dict:
    return json.loads(DATA.read_text())


def official_books(
    request: Request,
    user: User,
    grade: Annotated[int, Query(ge=6, le=10)],
    medium: Literal["bangla", "english"],
):
    group = str(grade) if grade <= 8 else "9-10"
    data = catalogue()
    items = [
        {**b, "academic_year": data["academic_year"]}
        for b in data["books"]
        if b["grade"] == group and b["version"] == medium
    ]
    return envelope(request, {"items": items, "next_cursor": None})


HANDLERS = dict(listOfficialBooks=official_books)
