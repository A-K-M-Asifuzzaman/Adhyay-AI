"""Conditional-permission rehearsal: one narrowly scoped permission, end to end, on self-authored
books read by real OCR, with OpenAI mocked (no network) and the real spend ledger.

What a pilot permission from a rights holder could look like: pilot testers only, an excerpt
limit, required attribution, OpenAI as the only processor, and an end date. Every grant here
names the project team as rights holder of its own test text; none represents NCTB."""

import json
from datetime import timedelta
from decimal import Decimal

import pytest
from live_helpers import generous_ledger
from qdrant_client import QdrantClient
from sqlalchemy import select

from services.api import rights
from services.api.grounding import DeterministicTutor
from services.api.openai_tutor import OpenAITutor
from services.api.retrieval import HashEmbedder, HybridRetriever, OpenAIEmbedder, VectorIndex
from services.api.sources import ChapterRow, PageRow, RevisionRow, digest
from services.ingestion import review
from services.ingestion.importer import import_book

from test_pilot_rehearsal import REVIEWER, OpenAI, ask, rehearsal_book, rehearsal_grant
from test_pilot_rehearsal import pytestmark  # noqa: F401  (needs Tesseract)
from test_rag import budget  # noqa: F401
from test_real_books import blob_dir, client_for, session  # noqa: F401
from test_slice import connection, engine, events, headers  # noqa: F401


class Ids:
    """Plain identifiers, usable after the session that loaded the revision has closed."""

    def __init__(self, id, book_id, source_sha256):
        self.id, self.book_id, self.source_sha256 = id, book_id, source_sha256


CREDIT = "Rehearsal text © Adhyay project team, used under a test permission."


def imported(db, tmp_path, lang, token_suffix=""):
    meta, pdf, pages, ocr = rehearsal_book(tmp_path, lang)
    meta = meta | {"token": meta["token"] + token_suffix}
    book = f"nctb-2026-{meta['token']}"
    rehearsal_grant(db, book, digest(pdf), "local_processing")
    result = import_book(db, meta=meta, pdf=pdf, pages=pages, ocr=ocr)
    r = db.get(RevisionRow, result["revision_id"])
    chapter = db.scalar(
        select(ChapterRow.id).where(ChapterRow.revision_id == r.id).order_by(ChapterRow.ordinal)
    )
    return result | {"medium": r.medium, "chapter_id": chapter}, r


def accept_all(db, rev, people=(REVIEWER, "second rehearsal reviewer (automated test)")):
    flagged = review.flagged_pages(db, rev)
    for p in db.scalars(select(PageRow).where(PageRow.revision_id == rev)):
        for who in people[: 2 if p.pdf_page_index in flagged else 1]:
            review.record_page(db, rev, p.pdf_page_index, p.text_sha256, who, "accept")


def test_a_scoped_permission_from_grant_to_expiry(connection, blob_dir, budget, tmp_path):  # noqa: F811
    now = rights.now()
    with session(connection) as db, db.begin():
        book, rev = imported(db, tmp_path, "en")
        r = Ids(rev.id, rev.book_id, rev.source_sha256)
        accept_all(db, r.id)
        review.authorize(db, r.id, REVIEWER, "self-authored",
                         technical_status="technically_validated", approved=True)  # fmt: skip
        ends = now + timedelta(days=30)
        display = rehearsal_grant(
            db, r.book_id, r.source_sha256, "student_display", audience="pilot_testers",
            max_excerpt_chars=2000, attribution=CREDIT,
            max_total_excerpt_chars=20_000, excerpt_allowance_hours=24, expires_at=ends,
        ).id  # fmt: skip
        ai = rehearsal_grant(db, r.book_id, r.source_sha256, "third_party_ai",
                             processors=["openai"], expires_at=ends).id  # fmt: skip
        # A second book of the same kind, reviewed only in part: never shown.
        other, o = imported(db, tmp_path, "en", token_suffix="b")
        page0 = db.scalar(select(PageRow).where(PageRow.revision_id == o.id))
        review.record_page(db, o.id, 0, page0.text_sha256, REVIEWER, "accept")
        with pytest.raises(review.ReviewError, match="3 pages unreviewed"):
            review.authorize(db, o.id, REVIEWER, "e", technical_status="technically_validated")
        rehearsal_grant(db, o.book_id, o.source_sha256, "student_display", audience="pilot_testers",
                        max_excerpt_chars=2000, max_total_excerpt_chars=20_000, excerpt_allowance_hours=24)  # fmt: skip

    openai = OpenAI()
    budget.cap = Decimal("1")
    paid = HybridRetriever(VectorIndex(
        OpenAIEmbedder("sk-test", "text-embedding-3-small", budget, openai.client()),
        QdrantClient(location=":memory:"),
    ))  # fmt: skip
    with client_for(connection, blob_dir) as c:
        c.app.state.retriever = paid
        c.app.state.tutor_provider = OpenAITutor("sk-test", "gpt-5.4-mini", budget, openai.client())
        c.app.state.ai_ledger = generous_ledger(c.app.state.sessions)  # Phase E-02

        # 1. Outside the permitted audience: a public deployment sees nothing; nothing is sent.
        assert ask(c, book, "What is evaporation?", "en", "1")[0] == 404
        assert openai.requests == []

        # 2. Inside it: answered, limited, credited, cited to the right page.
        c.app.state.audience = "pilot_testers"
        status, answer = ask(c, book, "What is evaporation?", "en", "2")
        assert status == 202 and answer["answer_status"] == "grounded", answer
        assert sum(len(x["quote"]) for x in answer["citations"]) <= 2000
        assert CREDIT in answer["limitations"]
        assert {x["printed_page_label"] for x in answer["citations"]} == {"1"}
        assert all(x["attribution"] == CREDIT for x in answer["citations"])
        with session(connection) as db:
            cited = db.scalar(
                select(PageRow).where(PageRow.id == answer["citations"][0]["source_page_id"])
            )
            assert answer["citations"][0]["quote"] in cited.original_text  # the original page
        # Whole pages are not part of this permission.
        page = f"/v1/catalog/pages/{cited.id}?revision_id={r.id}"
        assert c.get(page, headers=headers()).status_code == 404

        # 3. A tighter excerpt limit: nothing is quoted, the learner is sent to the page.
        with session(connection) as db, db.begin():
            rights.revoke(db, display, REVIEWER, "tighter limit")
            display = rehearsal_grant(
                db, r.book_id, r.source_sha256, "student_display", audience="pilot_testers",
                max_excerpt_chars=40, attribution=CREDIT,
            max_total_excerpt_chars=20_000, excerpt_allowance_hours=24, expires_at=ends,
                effective_from=rights.now() - timedelta(seconds=1),
            ).id  # fmt: skip
        status, answer = ask(c, book, "What is evaporation?", "en", "3")
        assert answer["answer_status"] == "partial" and answer["citations"] == []
        assert "page 1" in answer["text"] and any(
            "limited to 40" in x for x in answer["limitations"]
        )

        # 4. The book that was not fully reviewed stays hidden, even with a display grant.
        assert ask(c, other, "What is evaporation?", "en", "4")[0] == 404

        # 5. Third-party processing is its own right: revoked, the OpenAI set-up is refused
        # before anything is sent, while local search and quoting still work.
        with session(connection) as db, db.begin():
            rights.revoke(db, ai, REVIEWER, "third-party processing withdrawn")
        sent = len(openai.requests)
        assert ask(c, book, "What is condensation?", "en", "5")[0] == 403
        assert len(openai.requests) == sent
        c.app.state.retriever = HybridRetriever(VectorIndex(HashEmbedder()))
        c.app.state.tutor_provider = DeterministicTutor()
        status, local = ask(c, book, "What is evaporation?", "en", "6")
        assert status == 202 and local["answer_status"] in ("grounded", "partial")
        assert len(openai.requests) == sent

        # 6. Expiry: the display grant ends; answers, including stored ones, are gone.
        s = c.post("/v1/tutor/sessions", json={"scope": scope_of(book), "mode": "explain"},
                   headers=headers("a", "rights-rehearsal-s-07"))  # fmt: skip
        t = c.post(f"/v1/tutor/sessions/{s.json()['data']['id']}/turns",
                   json={"question": "What is evaporation?", "language": "en"},
                   headers=headers("a", "rights-rehearsal-t-07"))  # fmt: skip
        path = t.json()["data"]["events_path"]
        assert c.get(path, headers=headers()).status_code == 200
        with session(connection) as db, db.begin():
            rights.revoke(db, display, REVIEWER, "rehearsal: simulate the end date")
            rehearsal_grant(
                db, r.book_id, r.source_sha256, "student_display", audience="pilot_testers",
                effective_from=rights.now() - timedelta(days=2),
                expires_at=rights.now() - timedelta(seconds=1), max_excerpt_chars=2000, max_total_excerpt_chars=20_000, excerpt_allowance_hours=24,
            )  # fmt: skip
        assert ask(c, book, "What is evaporation?", "en", "8")[0] == 404
        assert c.get(path, headers=headers()).status_code == 404  # the cache cannot bypass it

        # 7. Recovery: a renewed grant from now on restores the narrowly scoped use.
        with session(connection) as db, db.begin():
            rehearsal_grant(db, r.book_id, r.source_sha256, "student_display",
                            audience="pilot_testers", attribution=CREDIT,
                            effective_from=rights.now(), max_excerpt_chars=2000, max_total_excerpt_chars=20_000, excerpt_allowance_hours=24)  # fmt: skip
        status, answer = ask(c, book, "What is evaporation?", "en", "9")
        assert status == 202 and CREDIT in answer["limitations"]
        assert c.get(path, headers=headers()).status_code == 200

    # The audit trail holds every grant and revocation, in order.
    with session(connection) as db:
        trail = [
            (g.use, g.revoked_at is not None)
            for g in rights.grants(db, r.book_id, r.source_sha256, "student_display")
        ]
    assert trail == [("student_display", True), ("student_display", True),
                     ("student_display", False), ("student_display", False)]  # fmt: skip
    assert json.dumps(trail)


def scope_of(book):
    return dict(
        grade=6, medium=book["medium"], track="general_secondary", edition_id="nctb-2026",
        book_id=book["book_id"], revision_id=book["revision_id"], chapter_ids=[book["chapter_id"]],
    )  # fmt: skip
