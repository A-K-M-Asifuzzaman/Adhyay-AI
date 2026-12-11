"""Phase B2 Practice Arena and learning progress against real PostgreSQL."""

# Imported pytest fixtures are intentionally named by test function parameters.
# ruff: noqa: F811

import asyncio
import json
import logging
from uuid import uuid4

import httpx
import pytest
from fastapi.testclient import TestClient
from sqlalchemy import func, select
from sqlalchemy.exc import IntegrityError
from sqlalchemy.orm import Session

from services.api.app import create_app
from services.api.identity import Principal
from services.api.practice import (
    AnswerRow,
    AssessmentRow,
    AttemptRow,
    QuestionRow,
)
from services.api.progress import LearningEventRow
from services.api.seed_demo import BOOK, CHAPTER, QUESTIONS, REVISION
from services.api.settings import Settings
from services.api.tests.test_slice import (  # noqa: F401
    SCOPE,
    URL,
    client,
    connection,
    edit,
    engine,
    headers,
)

KEY = {q[0]: q[5] for q in QUESTIONS}


def assessment(client, user="a", key="assess-key-0001", count=6, **changes):
    body = {"scope": SCOPE, "item_count": count, "difficulty": "easy", **changes}
    return client.post("/v1/assessments", json=body, headers=headers(user, key))


def attempt(client, aid, user="a", key="attempt-key-0001"):
    r = client.post("/v1/attempts", json={"assessment_id": aid}, headers=headers(user, key))
    assert r.status_code == 201, r.text
    return r.json()["data"]["id"]


def submit(client, tid, answers, user="a", key="submit-key-0001"):
    body = {"answers": [{"question_id": q, "option_id": o} for q, o in answers.items()]}
    return client.post(f"/v1/attempts/{tid}/submit", json=body, headers=headers(user, key))


def started(client, user="a", n=1):
    data = assessment(client, user, key=f"assess-{user}-{n:04d}").json()["data"]
    return data, attempt(client, data["id"], user, key=f"attempt-{user}-{n:04d}")


def event(client, kind="chapter_opened", user="a", eid=None, **changes):
    body = {
        "id": eid or f"event-{uuid4()}",
        "kind": kind,
        "book_id": BOOK,
        "revision_id": REVISION,
        "chapter_id": CHAPTER,
        **changes,
    }
    return client.post("/v1/learning/events", json=body, headers=headers(user))


def test_assessment_never_sends_the_answer_key(client):
    r = assessment(client)
    assert r.status_code == 201, r.text
    data = r.json()["data"]
    assert r.json()["status"] == "mock"
    assert {q["id"] for q in data["questions"]} == set(KEY)
    raw = json.dumps(r.json())
    for secret in ("correct", "rationale", "answer"):
        assert secret not in raw
    for q in data["questions"]:
        assert q["provenance_status"] == "mock" and len(q["options"]) == 4
    # Fetching the assessment again exposes nothing more.
    again = client.get(f"/v1/assessments/{data['id']}", headers=headers()).json()["data"]
    assert again == data
    assert "correct" not in json.dumps(again)


def test_bank_is_self_authored_demonstration_content(connection):
    with edit(connection) as db:
        rows = db.scalars(select(QuestionRow)).all()
        assert rows and {q.authorship for q in rows} == {"self_authored_demo"}
        db.add(
            QuestionRow(
                **{
                    **{k: getattr(rows[0], k) for k in QuestionRow.__table__.columns.keys()},
                    "id": "claims-to-be-nctb",
                    "authorship": "nctb_official",
                }
            )
        )
        with pytest.raises(IntegrityError):
            db.flush()


def test_server_grades_with_citations_and_unanswered_counts_wrong(client):
    data, tid = started(client)
    ids = [q["id"] for q in data["questions"]]
    answers = {
        ids[0]: KEY[ids[0]],
        ids[1]: next(o["id"] for o in data["questions"][1]["options"] if o["id"] != KEY[ids[1]]),
    }
    r = submit(client, tid, answers)
    assert r.status_code == 200, r.text
    result = r.json()["data"]
    assert (result["correct_count"], result["total_count"]) == (1, 6)
    items = {i["question_id"]: i for i in result["items"]}
    assert items[ids[0]]["correct"] and not items[ids[1]]["correct"]
    assert all(items[q]["selected_option_id"] is None and not items[q]["correct"] for q in ids[2:])
    for item in result["items"]:
        assert item["correct_option_id"] == KEY[item["question_id"]]
        (citation,) = item["citations"]
        assert citation["revision_id"] == REVISION and citation["book_id"] == BOOK
        assert citation["quote"]
    assert client.get(f"/v1/attempts/{tid}/result", headers=headers()).json()["data"] == result
    assert (
        client.get(f"/v1/attempts/{tid}", headers=headers()).json()["data"]["state"] == "submitted"
    )


def test_attempt_states_are_enforced(client):
    data, tid = started(client)
    assert client.get(f"/v1/attempts/{tid}/result", headers=headers()).status_code == 409
    q = data["questions"][0]["id"]
    assert submit(client, tid, {q: "not-an-option"}).status_code == 422
    assert submit(client, tid, {"foreign-question": "a"}, key="submit-key-0002").status_code == 422
    assert (
        client.get(f"/v1/attempts/{tid}", headers=headers()).json()["data"]["state"]
        == "in_progress"
    )
    assert submit(client, tid, {q: KEY[q]}, key="submit-key-0003").status_code == 200
    late = submit(client, tid, {q: KEY[q]}, key="submit-key-0004")
    assert late.status_code == 409 and late.json()["error"]["code"] == "conflict"


def test_submission_is_idempotent_and_saved_once(client, connection):
    data, tid = started(client)
    q = data["questions"][0]["id"]
    first = submit(client, tid, {q: KEY[q]})
    replay = submit(client, tid, {q: KEY[q]})
    assert first.status_code == replay.status_code == 200
    assert first.json() == replay.json()
    assert submit(client, tid, {q: "x-other"}).status_code == 409  # same key, changed body
    with edit(connection) as db:
        assert (
            db.scalar(
                select(func.count()).select_from(AnswerRow).where(AnswerRow.attempt_id == tid)
            )
            == 6
        )
        row = db.get(AttemptRow, tid)
        assert row.correct_count == 1
        row.result = None
        with pytest.raises(IntegrityError):  # a submitted attempt must carry its grade
            db.flush()


def test_creation_is_idempotent(client):
    one = assessment(client, key="same-key-0001")
    two = assessment(client, key="same-key-0001")
    assert one.json() == two.json()
    assert assessment(client, key="same-key-0001", count=2).status_code == 409
    aid = one.json()["data"]["id"]
    assert attempt(client, aid, key="same-attempt-1") == attempt(client, aid, key="same-attempt-1")


def test_learners_cannot_see_or_touch_each_others_practice(client):
    data, tid = started(client, "a")
    q = data["questions"][0]["id"]
    submit(client, tid, {q: KEY[q]})
    for path in (
        f"/v1/assessments/{data['id']}",
        f"/v1/attempts/{tid}",
        f"/v1/attempts/{tid}/result",
    ):
        assert client.get(path, headers=headers("b")).status_code == 404
    r = client.post(
        "/v1/attempts", json={"assessment_id": data["id"]}, headers=headers("b", "b-attempt-0001")
    )
    assert r.status_code == 404
    assert submit(client, tid, {q: KEY[q]}, user="b", key="b-submit-0001").status_code == 404
    assert client.get("/v1/attempts", headers=headers("b")).json()["data"]["items"] == []
    progress = client.get("/v1/learning/progress", headers=headers("b")).json()["data"]
    assert progress["recent_scores"] == [] and progress["weak_chapters"] == []


def test_retry_and_history_newest_first(client):
    data, first = started(client)
    q = data["questions"][0]["id"]
    submit(client, first, {})
    second = attempt(client, data["id"], key="attempt-retry-01")
    assert second != first
    submit(client, second, {q: KEY[q]}, key="submit-retry-01")
    items = client.get("/v1/attempts", headers=headers()).json()["data"]["items"]
    assert [i["id"] for i in items] == [second, first]
    assert [i["correct_count"] for i in items] == [1, 0]
    assert items[0]["chapter_titles"] == ["DEMONSTRATION CONTENT - Changes of state"]
    page = client.get("/v1/attempts?limit=1", headers=headers()).json()["data"]
    assert [i["id"] for i in page["items"]] == [second] and page["next_cursor"] == "1"


def test_unknown_scope_or_difficulty_has_no_questions(client):
    assert assessment(client, scope={**SCOPE, "chapter_ids": ["foreign"]}).status_code == 404
    r = assessment(client, key="assess-hard-0001", difficulty="hard")
    assert r.status_code == 404 and r.json()["error"]["code"] == "not_found"


def test_mastery_starts_empty_and_there_is_no_plan_until_one_is_made(client):
    # F-05 enabled these: estimates exist only for concepts with graded answers, and no plan
    # exists until the learner makes one.
    r = client.get("/v1/learning/mastery", headers=headers("b"))
    assert r.status_code == 200
    assert all(i["observed_answers"] >= 1 for i in r.json()["data"]["items"])
    assert client.get("/v1/learning/study-plan", headers=headers("b")).status_code == 404


def test_learning_events_are_deduplicated(client, connection):
    eid = f"event-{uuid4()}"
    one = event(client, eid=eid)
    two = event(client, eid=eid)
    assert one.status_code == two.status_code == 201
    assert one.json()["data"] == two.json()["data"]
    assert event(client, "chapter_completed", eid=eid).status_code == 409
    assert event(client, chapter_id="foreign-chapter").status_code == 404
    assert event(client, book_id="other-book").status_code == 404
    with edit(connection) as db:
        assert (
            db.scalar(
                select(func.count())
                .select_from(LearningEventRow)
                .where(LearningEventRow.event_id == eid)
            )
            == 1
        )


def test_progress_reports_reading_scores_and_weak_chapters(client):
    empty = client.get("/v1/learning/progress", headers=headers()).json()["data"]
    assert empty["continue_reading"] is None and empty["history"] == []
    event(client)
    event(client, "chapter_completed")
    event(client, "chapter_completed")
    data, tid = started(client)
    q = next(x["id"] for x in data["questions"] if x["id"] == "demo-q-condensation-result")
    submit(client, tid, {q: KEY[q]})  # 1 of 6: weak
    p = client.get("/v1/learning/progress", headers=headers()).json()["data"]
    assert p["continue_reading"]["chapter_id"] == CHAPTER
    assert [c["chapter_id"] for c in p["completed_chapters"]] == [CHAPTER]
    assert len(p["history"]) == 3
    assert p["recent_scores"][0]["correct_count"] == 1
    (weak,) = p["weak_chapters"]
    assert (weak["correct_count"], weak["total_count"], weak["attempt_id"]) == (1, 6, tid)
    # Missed questions point back to the sections that answer them.
    assert [(s["section_id"], s["missed_count"]) for s in p["suggestions"]] == [
        ("demo-r1-section-0", 4),
        ("demo-r1-section-1", 1),
    ]
    # A later, stronger attempt is the evidence that counts; the chapter is no longer weak.
    later = attempt(client, data["id"], key="attempt-later-01")
    submit(client, later, KEY, key="submit-later-01")
    p = client.get("/v1/learning/progress", headers=headers()).json()["data"]
    assert p["weak_chapters"] == [] and p["suggestions"] == []
    assert p["policy_version"] == "latest-attempt-below-60pct-v1"
    assert "mastery" not in json.dumps(p)


def test_practice_logs_never_contain_question_or_answer_text(client, caplog):
    caplog.set_level(logging.INFO, logger="adhyay.api")
    data, tid = started(client)
    q = data["questions"][0]
    submit(client, tid, {q["id"]: KEY[q["id"]]})
    logged = " ".join(r.getMessage() + json.dumps(r.__dict__, default=str) for r in caplog.records)
    assert q["prompt"] not in logged and "Bearer" not in logged


def test_concurrent_submits_grade_exactly_once(engine):
    uid = f"practice-{uuid4()}"
    app = create_app(
        Settings(env="test", database_url=URL, demo_enabled=True), lambda _: Principal(uid)
    )
    try:
        with TestClient(app) as c:
            data, tid = started(c)
            q = data["questions"][0]["id"]

            async def race():
                async with httpx.AsyncClient(
                    transport=httpx.ASGITransport(app=app), base_url="http://test"
                ) as ac:

                    def post(key):
                        body = {"answers": [{"question_id": q, "option_id": KEY[q]}]}
                        return ac.post(
                            f"/v1/attempts/{tid}/submit", json=body, headers=headers(key=key)
                        )

                    return await asyncio.gather(post("race-key-0001"), post("race-key-0002"))

            codes = sorted(r.status_code for r in asyncio.run(race()))
            assert codes == [200, 409]
            with Session(engine) as db:
                assert (
                    db.scalar(
                        select(func.count())
                        .select_from(AnswerRow)
                        .where(AnswerRow.attempt_id == tid)
                    )
                    == 6
                )
    finally:
        with engine.begin() as db:
            attempts = select(AttemptRow.id).where(AttemptRow.owner_uid == uid)
            db.execute(AnswerRow.__table__.delete().where(AnswerRow.attempt_id.in_(attempts)))
            from services.api.learning import KnowledgeEventRow, KnowledgeStateRow

            for model in (KnowledgeEventRow, KnowledgeStateRow):
                db.execute(model.__table__.delete().where(model.owner_uid == uid))
            db.execute(AttemptRow.__table__.delete().where(AttemptRow.owner_uid == uid))
            db.execute(AssessmentRow.__table__.delete().where(AssessmentRow.owner_uid == uid))
