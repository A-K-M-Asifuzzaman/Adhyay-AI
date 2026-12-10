# ruff: noqa: F811  (pytest fixtures imported from test_slice are used as parameters)
"""R-03: conversation history, restoration, rename, delete, answer feedback, per-turn modes
and server-side cancellation, with every cross-learner path checked."""

import asyncio
from types import SimpleNamespace

import pytest
from sqlalchemy import select, text

from services.api import conversations
from services.api.conversations import FeedbackRow, cancellable
from services.api.responses import ApiError
from services.api.seed_demo import REVISION
from services.api.sources import IssuedCitationRow, TutorTurnRow
from services.api.tests.test_slice import (  # noqa: F401  (fixtures)
    client,
    connection,
    create_session,
    create_turn,
    engine,
    events,
    headers,
)

FIRST = "What does evaporation do?"
SECOND = "What is condensation?"


def conversation(client, user="a", n=2, key="conv-session-key-1", mode="explain"):
    sid = create_session(client, key=key, user=user, mode=mode).json()["data"]["id"]
    turns = []
    for i, q in enumerate([FIRST, SECOND][:n]):
        r = create_turn(client, sid, question=q, key=f"conv-turn-key-{key}-{i}", user=user)
        assert r.status_code == 202, r.text
        turns.append(r.json()["data"]["id"])
    return sid, turns


def get(client, path, user="a"):
    return client.get(path, headers=headers(user))


def test_history_lists_restores_and_pages_this_learners_conversations(client):
    sid, (t1, t2) = conversation(client)
    page = get(client, "/v1/tutor/sessions").json()["data"]
    (item,) = page["items"]
    assert item["id"] == sid and item["title"] == FIRST and item["turn_count"] == 2
    assert item["available"] and item["mode"] == "explain" and page["next_cursor"] is None
    detail = get(client, f"/v1/tutor/sessions/{sid}").json()["data"]
    assert detail["scope"]["revision_id"] == REVISION and detail["chapter_ids"]
    first = get(client, f"/v1/tutor/sessions/{sid}/turns?limit=1").json()["data"]
    assert [t["id"] for t in first["items"]] == [t1] and first["next_cursor"] == "1"
    (turn,) = first["items"]
    assert turn["question"] == FIRST and turn["language"] == "en" and turn["mode"] == "explain"
    assert turn["answer"]["answer_status"] == "grounded"
    assert turn["answer"]["citations"][0]["verification_status"] == "verified_excerpt"
    rest = get(client, f"/v1/tutor/sessions/{sid}/turns?cursor=1&limit=1").json()["data"]
    assert [t["id"] for t in rest["items"]] == [t2] and rest["next_cursor"] is None


def test_a_restored_conversation_continues(client):
    sid, (t1,) = conversation(client, n=1)
    r = create_turn(client, sid, question="Explain it more simply.", key="conv-continue-01",
                    follow_up_to=t1)  # fmt: skip
    assert r.status_code == 202
    turns = get(client, f"/v1/tutor/sessions/{sid}/turns").json()["data"]["items"]
    assert [t["follow_up_to"] for t in turns] == [None, t1]


def test_rename_is_kept_and_bounded(client):
    sid, _ = conversation(client, n=1)
    r = client.patch(f"/v1/tutor/sessions/{sid}", json={"title": "  Water   cycle  "},
                     headers=headers())  # fmt: skip
    assert r.status_code == 200 and r.json()["data"]["title"] == "Water cycle"
    assert get(client, "/v1/tutor/sessions").json()["data"]["items"][0]["title"] == "Water cycle"
    too_long = client.patch(f"/v1/tutor/sessions/{sid}", json={"title": "x" * 121},
                            headers=headers())  # fmt: skip
    assert too_long.status_code == 422


def test_another_learner_reaches_nothing(client):
    sid, (t1, _) = conversation(client)
    assert get(client, "/v1/tutor/sessions", user="b").json()["data"]["items"] == []
    for path in (f"/v1/tutor/sessions/{sid}", f"/v1/tutor/sessions/{sid}/turns",
                 f"/v1/tutor/turns/{t1}/events"):  # fmt: skip
        assert get(client, path, user="b").status_code == 404
    b = headers("b")
    assert (
        client.patch(f"/v1/tutor/sessions/{sid}", json={"title": "x"}, headers=b).status_code == 404
    )
    assert client.delete(f"/v1/tutor/sessions/{sid}", headers=b).status_code == 404
    assert client.post("/v1/feedback", json={"turn_id": t1, "rating": "helpful"},
                       headers=b).status_code == 404  # fmt: skip
    cancel = client.post(f"/v1/tutor/sessions/{sid}/cancel",
                         json={"idempotency_key": "conv-turn-key-x-0"}, headers=b)  # fmt: skip
    assert cancel.status_code == 404
    assert get(client, "/v1/tutor/sessions").json()["data"]["items"][0]["id"] == sid  # intact


def test_feedback_is_one_per_answer_editable_removable_and_private(client):
    sid, (t1, _) = conversation(client)
    first = client.post("/v1/feedback", json={"turn_id": t1, "rating": "helpful"},
                        headers=headers())  # fmt: skip
    assert first.status_code == 201
    fid = first.json()["data"]["id"]
    second = client.post("/v1/feedback", json={"turn_id": t1, "rating": "too_difficult",
                         "comment": "  Too many long words. "}, headers=headers())  # fmt: skip
    data = second.json()["data"]
    assert data["id"] == fid and data["rating"] == "too_difficult"
    assert data["comment"] == "Too many long words."
    turns = get(client, f"/v1/tutor/sessions/{sid}/turns").json()["data"]["items"]
    assert turns[0]["feedback"]["rating"] == "too_difficult" and turns[1]["feedback"] is None
    assert client.delete(f"/v1/feedback/{fid}", headers=headers("b")).status_code == 404
    assert client.delete(f"/v1/feedback/{fid}", headers=headers()).status_code == 200
    turns = get(client, f"/v1/tutor/sessions/{sid}/turns").json()["data"]["items"]
    assert turns[0]["feedback"] is None
    missing = client.post("/v1/feedback", json={"turn_id": "no-such-turn", "rating": "helpful"},
                          headers=headers())  # fmt: skip
    assert missing.status_code == 404
    bad = client.post("/v1/feedback", json={"turn_id": t1, "rating": "brilliant"},
                      headers=headers())  # fmt: skip
    assert bad.status_code == 422


def test_deletion_erases_text_keeps_the_allowance_meter_and_cannot_be_undone(client, connection):
    sid, (t1, t2) = conversation(client)
    client.post("/v1/feedback", json={"turn_id": t1, "rating": "unhelpful", "comment": "x"},
                headers=headers())  # fmt: skip
    issued = connection.scalar(
        select(text("count(*)")).select_from(IssuedCitationRow).where(
            IssuedCitationRow.turn_id.in_([t1, t2]))
    )  # fmt: skip
    assert client.delete(f"/v1/tutor/sessions/{sid}", headers=headers()).status_code == 200
    assert get(client, "/v1/tutor/sessions").json()["data"]["items"] == []
    for path in (f"/v1/tutor/sessions/{sid}", f"/v1/tutor/sessions/{sid}/turns",
                 f"/v1/tutor/turns/{t1}/events"):  # fmt: skip
        assert get(client, path).status_code == 404
    rows = connection.execute(
        select(TutorTurnRow.question, TutorTurnRow.events).where(TutorTurnRow.session_id == sid)
    ).all()
    assert rows and all(q is None and e == [] for q, e in rows)
    assert connection.scalar(select(text("count(*)")).select_from(FeedbackRow)) == 0
    kept = connection.scalar(
        select(text("count(*)")).select_from(IssuedCitationRow).where(
            IssuedCitationRow.turn_id.in_([t1, t2]))
    )  # fmt: skip
    assert kept == issued > 0  # the daily excerpt meter cannot be reset by deleting
    again = client.post("/v1/tutor/sessions", json={"scope": _scope(), "mode": "explain"},
                        headers=headers(key="conv-session-key-1"))  # fmt: skip
    assert again.status_code == 404  # the deleted conversation is not replayed
    assert client.delete(f"/v1/tutor/sessions/{sid}", headers=headers()).status_code == 404


def test_a_revoked_book_hides_old_answers(client, connection):
    sid, _ = conversation(client, n=1)
    connection.execute(
        text("UPDATE source_grants SET revoked_at = now(), revoked_by = 'test', "
             "revocation_reason = 'R-03 test' WHERE source_sha256 = "
             "(SELECT source_sha256 FROM source_revisions WHERE id = :r)"), {"r": REVISION}
    )  # fmt: skip
    item = get(client, "/v1/tutor/sessions").json()["data"]["items"][0]
    assert item["id"] == sid and item["available"] is False
    assert get(client, f"/v1/tutor/sessions/{sid}/turns").status_code == 403


def test_one_conversation_can_use_several_modes(client):
    sid, (t1,) = conversation(client, n=1)
    r = create_turn(client, sid, question=FIRST, key="conv-mode-key-01", mode="summarize")
    assert r.status_code == 202 and r.json()["data"]["mode"] == "summarize"
    answer = events(client, r.json()["data"]["events_path"])[-1]["data"]
    assert answer["study"]["mode"] == "summarize"
    turns = get(client, f"/v1/tutor/sessions/{sid}/turns").json()["data"]["items"]
    assert [t["mode"] for t in turns] == ["explain", "summarize"]
    legacy = create_turn(client, sid, question=FIRST, key="conv-mode-key-02", mode="hint")
    assert legacy.status_code == 422


def test_cancelling_nothing_is_idempotent(client):
    sid, _ = conversation(client, n=1)
    for _ in range(2):
        r = client.post(f"/v1/tutor/sessions/{sid}/cancel",
                        json={"idempotency_key": "never-sent-0001"}, headers=headers())  # fmt: skip
        assert r.status_code == 200 and r.json()["data"]["state"] == "not_running"


def _request(disconnect_after=None):
    calls = [0]

    async def is_disconnected():
        calls[0] += 1
        return disconnect_after is not None and calls[0] > disconnect_after

    return SimpleNamespace(is_disconnected=is_disconnected)


def test_a_learner_can_cancel_their_running_turn_and_nothing_else():
    async def main():
        started, stopped = asyncio.Event(), []

        async def work():
            started.set()
            try:
                await asyncio.sleep(30)
            except asyncio.CancelledError:
                stopped.append(True)
                raise

        run = asyncio.create_task(cancellable(_request(), "uid-a", "s1", "key-00001", work))
        await started.wait()
        assert ("uid-b", "s1", "key-00001") not in conversations.INFLIGHT  # keyed by learner
        conversations.INFLIGHT[("uid-a", "s1", "key-00001")].cancel()
        with pytest.raises(ApiError) as e:
            await run
        return e.value, stopped

    error, stopped = asyncio.run(main())
    assert error.status == 409 and error.code == "cancelled" and stopped == [True]
    assert ("uid-a", "s1", "key-00001") not in conversations.INFLIGHT


def test_a_disconnected_client_stops_its_turn():
    async def main():
        async def work():
            await asyncio.sleep(30)

        with pytest.raises(ApiError) as e:
            await cancellable(_request(disconnect_after=1), "uid-a", "s2", "key-00002", work)
        return e.value

    assert asyncio.run(main()).code == "cancelled"


def test_finished_work_returns_normally():
    async def work():
        return "answer"

    assert asyncio.run(cancellable(_request(), "uid-a", "s3", "key-00003", work)) == "answer"


def _scope():
    from services.api.tests.test_slice import SCOPE

    return SCOPE


def test_cancel_endpoint_stops_a_running_turn_and_stores_nothing(engine):
    """End to end: a turn is running; the learner's cancel request stops it (409 cancelled),
    nothing is stored, another learner's cancel cannot reach it, and the same key then works."""
    from uuid import uuid4

    import httpx
    from fastapi.testclient import TestClient
    from sqlalchemy import delete, func
    from sqlalchemy.orm import Session

    from services.api.app import create_app
    from services.api.grounding import DeterministicTutor
    from services.api.identity import Principal
    from services.api.settings import Settings
    from services.api.sources import TutorSessionRow
    from services.api.tests.test_slice import URL

    gate = {"slow": True}

    class Slow(DeterministicTutor):
        async def generate(self, *args):
            if gate["slow"]:
                await asyncio.sleep(30)
            return await super().generate(*args)

    uids = {"a": f"r03-a-{uuid4()}", "b": f"r03-b-{uuid4()}"}
    app = create_app(
        Settings(env="test", database_url=URL, demo_enabled=True),
        lambda token: Principal(uids["b"] if token.endswith("b") else uids["a"]),
        Slow(),
    )
    try:
        with TestClient(app) as c:
            sid = create_session(c, key="r03-cancel-session").json()["data"]["id"]

            async def run():
                async with httpx.AsyncClient(
                    transport=httpx.ASGITransport(app=app), base_url="http://test"
                ) as ac:
                    turn = asyncio.create_task(ac.post(
                        f"/v1/tutor/sessions/{sid}/turns",
                        json={"question": FIRST, "language": "en"},
                        headers=headers(key="r03-cancel-turn-01"),
                    ))  # fmt: skip
                    await asyncio.sleep(0.5)
                    other = await ac.post(f"/v1/tutor/sessions/{sid}/cancel",
                                          json={"idempotency_key": "r03-cancel-turn-01"},
                                          headers=headers("b"))  # fmt: skip
                    mine = await ac.post(f"/v1/tutor/sessions/{sid}/cancel",
                                         json={"idempotency_key": "r03-cancel-turn-01"},
                                         headers=headers())  # fmt: skip
                    again = await ac.post(f"/v1/tutor/sessions/{sid}/cancel",
                                          json={"idempotency_key": "r03-cancel-turn-01"},
                                          headers=headers())  # fmt: skip
                    return await turn, other, mine, again

            turn, other, mine, again = asyncio.run(run())
            assert other.status_code == 404  # not this learner's conversation
            assert mine.json()["data"]["state"] == "cancelled"
            assert again.json()["data"]["state"] == "not_running"  # idempotent
            assert turn.status_code == 409 and turn.json()["error"]["code"] == "cancelled"
            with Session(engine) as db:
                stored = db.scalar(select(func.count()).select_from(TutorTurnRow)
                                   .where(TutorTurnRow.session_id == sid))  # fmt: skip
            assert stored == 0
            gate["slow"] = False  # the same key can be sent again and now completes
            retry = create_turn(c, sid, question=FIRST, key="r03-cancel-turn-01")
            assert retry.status_code == 202
    finally:
        with engine.begin() as db:
            ids = select(TutorSessionRow.id).where(
                TutorSessionRow.owner_uid.in_(list(uids.values()))
            )
            for table in ("issued_citations", "tutor_feedback"):
                db.execute(text(f"DELETE FROM {table} WHERE turn_id IN (SELECT id FROM tutor_turns "
                                "WHERE session_id IN (SELECT id FROM tutor_sessions WHERE "
                                "owner_uid = ANY(:u)))"), {"u": list(uids.values())})  # fmt: skip
            db.execute(delete(TutorTurnRow).where(TutorTurnRow.session_id.in_(ids)))
            db.execute(
                delete(TutorSessionRow).where(TutorSessionRow.owner_uid.in_(list(uids.values())))
            )


TWO = "Describe the two changes of state."


def follow(client, sid, prior, question, key, **extra):
    r = create_turn(client, sid, question=question, key=key, follow_up_to=prior, **extra)
    assert r.status_code == 202, r.text
    data = r.json()["data"]
    return data, events(client, data["events_path"])[-1]["data"]


def test_follow_ups_answer_from_the_previous_answers_evidence(client):
    sid = create_session(client, key="r03-follow-session").json()["data"]["id"]
    first = create_turn(client, sid, question=TWO, key="r03-follow-00").json()["data"]["id"]
    quotes = [
        c["quote"]
        for c in events(client, f"/v1/tutor/turns/{first}/events")[-1]["data"]["citations"]
    ]
    assert len(quotes) == 2
    _, second = follow(client, sid, first, "Explain the second point", "r03-follow-01")
    assert [c["quote"] for c in second["citations"]] == [quotes[1]]
    _, both = follow(client, sid, first, "Compare them", "r03-follow-02")
    assert [c["quote"] for c in both["citations"]] == quotes
    accepted, test = follow(client, sid, first, "Test me on this topic", "r03-follow-03")
    assert accepted["mode"] == "test_me" and test["study"]["items"][0]["kind"] == "question"
    accepted, simple = follow(client, sid, first, "Explain that more simply", "r03-follow-04")
    assert accepted["mode"] == "explain_simply" and simple["study"]["mode"] == "explain_simply"
    turns = get(client, f"/v1/tutor/sessions/{sid}/turns").json()["data"]["items"]
    assert [t["mode"] for t in turns] == [
        "explain",
        "explain",
        "explain",
        "test_me",
        "explain_simply",
    ]


def test_a_new_topic_is_not_treated_as_a_follow_up():
    from services.api.followups import intent

    assert intent("Explain the second point") == ("point", 2)
    assert intent("আরেকটি সংকেত দাও") == ("hint", None)
    assert intent("uttor ta dekhao") == ("reveal", None)
    assert intent("Compare evaporation and condensation") is None  # names topics: search
    assert intent("What is the example of photosynthesis?") is None
