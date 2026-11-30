"""Practice follows the permission in force now, like the reader and the AI Teacher: stored
assessments and results are shown only while the book is visible with whole pages, with
today's attribution and excerpt limit; history keeps scores but not chapter titles.
Self-authored practice bank; grant changes are synthetic and rolled back with the test."""

from datetime import timedelta

import pytest
from sqlalchemy.orm import Session

from services.api import rights
from services.api.seed_demo import QUESTIONS, REVISION
from services.api.sources import RevisionRow
from services.api.tests.test_practice import assessment, attempt, started, submit
from services.api.tests.test_slice import client, connection, engine, headers  # noqa: F401

KEY = {q[0]: q[5] for q in QUESTIONS}
FULL = dict(audience="all_learners", full_page_display=True)


def regrant(connection, **terms):  # noqa: F811
    """Revokes the book's display grant and, with [terms], records a new one from now."""
    with Session(connection, join_transaction_mode="create_savepoint") as db, db.begin():
        r = db.get(RevisionRow, REVISION)
        current = rights.grant_of(r, "student_display")
        rights.revoke(db, current.id, "test owner", "practice authorization test")
        if terms:
            rights.record(
                db, book_id=r.book_id, source_sha256=r.source_sha256, use="student_display",
                rights_holder="test rights holder", evidence_reference="synthetic test grant",
                effective_from=terms.pop("effective_from", rights.now() - timedelta(seconds=1)),
                recorded_by="test", **terms,
            )  # fmt: skip


def submitted(client, n=1):  # noqa: F811
    data, tid = started(client, n=n)
    answers = {q["id"]: KEY[q["id"]] for q in data["questions"]}
    r = submit(client, tid, answers, key=f"submit-key-{n:04d}")
    assert r.status_code == 200, r.text
    data["answers"] = answers
    return data, tid


def routes(client, data, tid):  # noqa: F811
    """Every way back to stored practice content."""
    return {
        "result": client.get(f"/v1/attempts/{tid}/result", headers=headers()).status_code,
        "assessment": client.get(f"/v1/assessments/{data['id']}", headers=headers()).status_code,
        # The same key and body: the saved result, replayed from the cache.
        "replayed submit": submit(client, tid, data["answers"], key="submit-key-0001").status_code,
        "replayed create": assessment(client, key="assess-a-0001").status_code,
        "new attempt": client.post(
            "/v1/attempts", json={"assessment_id": data["id"]}, headers=headers("a", "att-x-0001")
        ).status_code,
        "new assessment": assessment(client, key="assess-new-0001").status_code,
    }


def test_a_valid_result_stays_available_with_its_citations(client):  # noqa: F811
    data, tid = submitted(client)
    r = client.get(f"/v1/attempts/{tid}/result", headers=headers())
    assert r.status_code == 200
    assert all(item["citations"] for item in r.json()["data"]["items"])


@pytest.mark.parametrize(
    "change",
    [
        "revoked",
        "expired",
        "audience narrowed",
        "excerpts only now",
        "excerpt limit below the quotes",
    ],
)
def test_stored_practice_follows_the_permission_in_force_now(client, connection, change):  # noqa: F811
    data, tid = submitted(client)
    now = rights.now()
    terms = {
        "revoked": {},
        "expired": FULL | dict(effective_from=now - timedelta(days=2),
                               expires_at=now - timedelta(seconds=1)),
        "audience narrowed": FULL | dict(audience="pilot_testers"),
        "excerpts only now": dict(audience="all_learners", max_excerpt_chars=3000,
                                  max_total_excerpt_chars=30_000, excerpt_allowance_hours=24),
        "excerpt limit below the quotes": FULL | dict(max_excerpt_chars=5),
    }[change]  # fmt: skip
    regrant(connection, **terms)
    got = routes(client, data, tid)
    if change == "excerpt limit below the quotes":
        # Whole pages stay permitted, so the questions may be shown; no stored quote
        # longer than today's limit is, from the result or from its cached replay.
        assert (got["result"], got["replayed submit"]) == (404, 404), got
        return
    assert set(got.values()) == {404}, got
    # The learner's own history keeps the score, not the book's chapter titles.
    items = client.get("/v1/attempts", headers=headers()).json()["data"]["items"]
    assert items and all(i["chapter_titles"] == [] for i in items)
    assert any(i["correct_count"] == i["total_count"] for i in items)


def test_changed_attribution_is_what_a_stored_result_shows(client, connection):  # noqa: F811
    _, tid = submitted(client)
    wording = "Practice material credited to the test rights holder."
    regrant(connection, **FULL, attribution=wording)
    items = client.get(f"/v1/attempts/{tid}/result", headers=headers()).json()["data"]["items"]
    assert {c["attribution"] for i in items for c in i["citations"]} == {wording}


def test_another_learner_never_reaches_a_result(client):  # noqa: F811
    _, tid = submitted(client)
    assert client.get(f"/v1/attempts/{tid}/result", headers=headers("b")).status_code == 404
    assert submit(client, tid, {}, user="b", key="submit-b-0001").status_code == 404


def test_restored_permission_restores_the_stored_result(client, connection):  # noqa: F811
    data, tid = submitted(client)
    regrant(connection)
    assert client.get(f"/v1/attempts/{tid}/result", headers=headers()).status_code == 404
    with Session(connection, join_transaction_mode="create_savepoint") as db, db.begin():
        r = db.get(RevisionRow, REVISION)
        rights.record(
            db, book_id=r.book_id, source_sha256=r.source_sha256, use="student_display",
            rights_holder="test rights holder", evidence_reference="synthetic renewal",
            effective_from=rights.now(), recorded_by="test", **FULL,
        )  # fmt: skip
    assert client.get(f"/v1/attempts/{tid}/result", headers=headers()).status_code == 200
    assert attempt(client, data["id"], key="attempt-again-1")
