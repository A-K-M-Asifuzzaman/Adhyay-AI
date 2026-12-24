"""Citation issuance and the excerpt allowance, revision availability, progress titles, the
revision lookup and attribution controls. Self-made test book and test grants only."""

from datetime import UTC, datetime, timedelta

import pytest
from sqlalchemy import text


from services.api import rights
from services.api.reader import candidates, revision
from services.api.rights import RightsError, valid_attribution
from services.api.sources import RevisionRow

from test_real_books import (  # noqa: F401
    TEST_CREDIT,
    blob_dir,
    client_for,
    grant,
    imported,
    session,
)
from test_rights_conditions import answer_of, ask, current, published
from test_slice import connection, engine, events, headers  # noqa: F401

EXCERPTS = dict(
    audience="all_learners", attribution=TEST_CREDIT, max_excerpt_chars=3000,
    max_total_excerpt_chars=50_000, excerpt_allowance_hours=24,
)  # fmt: skip


def excerpts_only(connection, blob_dir, **terms):  # noqa: F811
    return imported(connection, blob_dir, uses={"student_display": EXCERPTS | terms})


def cite(c, rev, cid, user="a"):
    return c.get(f"/v1/catalog/citations/{cid}?revision_id={rev}", headers=headers(user))


def test_predictable_citation_ids_cannot_be_walked(connection, blob_dir):  # noqa: F811
    result = excerpts_only(connection, blob_dir)
    rev = result["revision_id"]
    with client_for(connection, blob_dir) as c:
        guesses = [f"{rev}-p{n}-c{k}" for n in range(30) for k in range(3)]
        assert {cite(c, rev, g).status_code for g in guesses} == {404}


def test_a_citation_opens_only_for_the_learner_it_was_issued_to(connection, blob_dir):  # noqa: F811
    result = excerpts_only(connection, blob_dir)
    rev = result["revision_id"]
    with client_for(connection, blob_dir) as c:
        _, path = ask(c, result, "iss1")
        issued = [x["id"] for x in answer_of(c, path)[1]["citations"]]
        assert issued
        for cid in issued:
            assert cite(c, rev, cid).status_code == 200
            assert cite(c, rev, cid).status_code == 200  # repeating it discloses nothing new
            assert cite(c, rev, cid, user="b").status_code == 404  # another learner
        # Another block on the same page, never issued: refused however short.
        neighbour = issued[0].rsplit("-c", 1)[0] + "-c5"
        assert cite(c, rev, neighbour).status_code == 404


def test_answers_cannot_gather_more_than_the_allowance(connection, blob_dir):  # noqa: F811
    allowance = 6000
    result = excerpts_only(connection, blob_dir, max_total_excerpt_chars=allowance)
    with client_for(connection, blob_dir) as c:
        given, answers = {}, []
        for n in range(2, 20):
            _, path = ask(c, result, f"allow{n}", question=f"page {n}")
            answer = answer_of(c, path)[1]
            answers.append(answer)
            given |= {x["id"]: len(x["quote"]) for x in answer["citations"]}
        assert 0 < sum(given.values()) <= allowance
        last = answers[-1]
        assert last["citations"] == [] and last["answer_status"] == "partial"
        assert any("issued with this answer" in x for x in last["limitations"])
        # Asking again about a page already given costs nothing and still shows it.
        _, path = ask(c, result, "allow-again", question="page 2")
        again = answer_of(c, path)[1]
        assert again["citations"] and {x["id"] for x in again["citations"]} <= set(given)


def test_a_stored_answer_replays_no_more_than_was_issued(connection, blob_dir):  # noqa: F811
    result = excerpts_only(
        connection, blob_dir, max_excerpt_chars=2000, max_total_excerpt_chars=2000
    )
    with client_for(connection, blob_dir) as c:
        _, first = ask(c, result, "rep1", question="page 3")
        _, second = ask(c, result, "rep2", question="page 4")
        given = answer_of(c, first)[1]["citations"]
        left = 2000 - sum(len(x["quote"]) for x in given)
        issued = {x["id"] for x in answer_of(c, second)[1]["citations"]}
        assert sum(len(x["quote"]) for x in answer_of(c, second)[1]["citations"]) <= left
        # Widening the per-answer limit later does not widen what was issued.
        with session(connection) as db, db.begin():
            rights.revoke(db, current(db, result["revision_id"], "student_display").id, "t", "w")
            grant(db, "student_display", effective_from=rights.now() - timedelta(seconds=1),
                  **(EXCERPTS | {"max_excerpt_chars": 50_000}))  # fmt: skip
        assert {x["id"] for x in answer_of(c, second)[1]["citations"]} == issued


def test_an_issued_citation_is_refused_once_permission_ends(connection, blob_dir):  # noqa: F811
    result = excerpts_only(connection, blob_dir)
    rev = result["revision_id"]
    with client_for(connection, blob_dir) as c:
        _, path = ask(c, result, "rev1")
        cid = answer_of(c, path)[1]["citations"][0]["id"]
        assert cite(c, rev, cid).status_code == 200
        with session(connection) as db, db.begin():
            rights.revoke(db, current(db, rev, "student_display").id, "test owner", "ended")
        assert cite(c, rev, cid).status_code == 404
        assert c.get(path, headers=headers()).status_code == 404  # the cached answer too


@pytest.mark.parametrize(
    "uses,expect",
    [
        ("both", (True, True)),
        ("display", (True, False)),
        ("revoked", (False, False)),
    ],
)
def test_revision_availability_is_authoritative_per_revision(connection, blob_dir, uses, expect):  # noqa: F811
    both = dict(audience="all_learners", offline_packs=True, pdf_download=True)
    result = published(connection, blob_dir, redistribution=None if uses == "display" else both)
    rev = result["revision_id"]
    if uses == "revoked":
        with session(connection) as db, db.begin():
            rights.revoke(db, current(db, rev, "student_display").id, "test owner", "ended")
    with client_for(connection, blob_dir) as c:
        got = c.get(f"/v1/catalog/revisions/{rev}/availability", headers=headers()).json()
        assert (got["data"]["available"], got["data"]["offline_copy"]) == expect
        # An unknown revision reads exactly like a hidden one: no existence oracle.
        unknown = c.get("/v1/catalog/revisions/no-such-rev/availability", headers=headers())
        assert unknown.json()["data"] | {"revision_id": rev} == {
            "revision_id": rev,
            "available": False,
            "offline_copy": False,
        }


def test_progress_shows_no_titles_from_books_no_longer_visible(connection, blob_dir):  # noqa: F811
    result = published(connection, blob_dir)
    rev = result["revision_id"]
    with client_for(connection, blob_dir) as c:
        body = {"id": "progress-title-1", "kind": "chapter_opened", "book_id": result["book_id"],
                "revision_id": rev, "chapter_id": f"{rev}-ch1"}  # fmt: skip
        assert c.post("/v1/learning/events", json=body, headers=headers()).status_code == 201
        report = c.get("/v1/learning/progress", headers=headers()).json()["data"]
        assert "Chapter 1 Matter" in str(report)
        with session(connection) as db, db.begin():
            rights.revoke(db, current(db, rev, "student_display").id, "test owner", "ended")
        report = c.get("/v1/learning/progress", headers=headers()).json()["data"]
        assert "Chapter 1 Matter" not in str(report) and rev not in str(report)


def test_the_revision_lookup_checks_every_candidate_in_order(connection, blob_dir):  # noqa: F811
    """The authorized revision is placed beyond the first three rows an unordered scan
    returns, where the lookup before D-R2.1 (`limit(3)`, unordered) never looked."""
    result = published(connection, blob_dir)
    with session(connection) as db, db.begin():
        r = db.get(RevisionRow, result["revision_id"])
        # Approved revisions of the same book without any grant.
        for n in range(4):
            db.add(RevisionRow(
                id=f"{r.book_id}-0000000{n}", book_id=r.book_id, edition_id=r.edition_id,
                grade_id=r.grade_id, subject_id=r.subject_id, subject_title=r.subject_title,
                title=r.title, medium=r.medium, source_sha256=f"{n}" * 64, pdf_page_count=1,
                pdf_store="blob", source_kind="official_pdf", text_source="ocr", approved=True,
                origin_url=r.origin_url,
                technical_status="technically_validated",
            ))  # fmt: skip
        db.flush()
        # Changing an indexed column (and back) writes a new row version and new index
        # entries. That version can land in space a vacuum freed before the rows inserted
        # above, so repeat: this transaction cannot reuse its own dead versions, and the
        # authorized revision ends up last for a sequential scan and for the book_id index.
        for _ in range(50):
            for book in (r.book_id + "~", r.book_id):
                db.execute(
                    text("UPDATE source_revisions SET book_id = :b WHERE id = :id"),
                    {"b": book, "id": r.id},
                )
            db.expire_all()
            first_three = db.scalars(
                candidates().where(RevisionRow.book_id == r.book_id).limit(3)
            ).all()
            if r.id not in {x.id for x in first_three}:
                break
        assert r.id not in {x.id for x in first_three}, "fixture: authorized row must be 4th+"
        assert revision(db, r.book_id, None).id == r.id


@pytest.mark.parametrize(
    "text,ok",
    [
        ("NCTB-এর অনুমতিক্রমে ব্যবহৃত", True),
        ("Used with permission of the test holder.", True),
        ("Credit \u202ahidden\u202c part", False),  # LRE ... PDF
        ("Credit \u202ereversed", False),  # RLO
        ("Credit \u2066isolated\u2069", False),  # LRI ... PDI
        ("Credit \u2067x", False),  # RLI
    ],
)
def test_attribution_rejects_bidirectional_controls(connection, text, ok):  # noqa: F811
    assert valid_attribution(text) is ok
    with session(connection) as db, db.begin():
        if ok:
            grant(db, "student_display", attribution=text, audience="all_learners",
                  full_page_display=True, effective_from=datetime(2030, 1, 1, tzinfo=UTC))  # fmt: skip
        else:
            with pytest.raises(RightsError, match="attribution"):
                grant(db, "student_display", attribution=text, audience="all_learners")


@pytest.mark.parametrize(
    "text,ok",
    [
        ("بإذن الناشر\u200f (2026)", True),  # Arabic with RLM before Latin digits
        ("Used with permission\u200e of the holder", True),  # LRM inside wording
        ("NCTB-এর অনুমতিক্রমে ব্যবহৃত", True),
        ("ক্\u200dষ conjunct with ZWJ, ক্\u200cষ with ZWNJ", True),
        ("\u200e", False),  # a lone LRM: an empty-looking credit
        ("\u200f\u200e ", False),  # marks and a space only
        ("\u200b", False),  # zero-width space only
        ("\ufeff\u2060", False),  # BOM and word joiner only
        ("\u202ecredit", False),  # an override is still refused
    ],
)
def test_directional_marks_are_allowed_but_a_credit_must_be_visible(text, ok):
    assert valid_attribution(text) is ok
