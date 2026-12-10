# ruff: noqa: F811  (pytest fixtures imported from test_slice)
"""F-04/F-05/F-06: question kinds, the BKT learner model, adaptive selection, the planner,
analytics, notes and flashcards. These are algorithm-correctness tests on fixtures: they show
the code does what it claims, not that any learner learns more."""

from datetime import date, timedelta

import pytest
from sqlalchemy import select

from services.api import revision
from services.api.learning import P_INIT, Task, bkt, label, schedule
from services.api.practice import QuestionRow
from services.api.seed_demo import CHAPTER, REVISION
from services.api.sources import BlockRow, PageRow
from services.ingestion.question_bank import candidate_problems

from services.api.tests.test_slice import SCOPE, client, connection, edit, engine, headers  # noqa: F401


# --- Pure algorithms ----------------------------------------------------------------------


def test_bkt_moves_with_evidence_and_respects_guessing():
    up, down = bkt(P_INIT, True, "mcq", "easy"), bkt(P_INIT, False, "mcq", "easy")
    assert down < P_INIT < up
    # A right answer to a coin-flip true/false question is weaker evidence than a typed one.
    assert bkt(P_INIT, True, "true_false", "easy") < bkt(P_INIT, True, "numeric", "easy")
    # A slip on a hard question costs less than on an easy one.
    assert bkt(0.8, False, "mcq", "hard") > bkt(0.8, False, "mcq", "easy")
    p = P_INIT
    for _ in range(6):
        p = bkt(p, True, "short_answer", "medium")
    assert p > 0.95
    assert label(0.99, 2) == "insufficient_data"  # never a verdict on two answers
    assert label(0.2, 3) == "needs_practice" and label(0.9, 5) == "secure"


def test_fsrs_intervals_follow_the_rating():
    s_good, d_good = revision.next_state(None, None, 0, 3)
    s_easy, _ = revision.next_state(None, None, 0, 4)
    s_hard, _ = revision.next_state(None, None, 0, 2)
    assert s_hard < s_good < s_easy
    assert revision.interval_days(s_good) >= 1
    # A successful review after the interval grows stability; a lapse shrinks it.
    grown, _ = revision.next_state(s_good, d_good, revision.interval_days(s_good), 3)
    lapsed, d_lapsed = revision.next_state(s_good, d_good, revision.interval_days(s_good), 1)
    assert grown > s_good > lapsed and d_lapsed > d_good
    assert revision.retrievability(0, 5) == 1 and revision.retrievability(5, 5) == pytest.approx(
        0.9
    )


def test_the_planner_fits_the_time_available_and_orders_the_work():
    start = date(2026, 1, 5)  # a Monday
    tasks = [
        Task("learn", "c1", "k1", 15, 2.5, "not_read_yet"),
        Task("practice", "c1", "k1", 15, 1.7, "insufficient_data"),
        Task("practice", "c1", "k1", 15, 1.6, "insufficient_data", not_before=2),
        Task("revise", "c1", "k1", 10, 1.2, "spaced_review"),
    ]
    placed, unscheduled = schedule(
        start, start + timedelta(days=14), [45] * 5 + [0, 0], tasks, ["c1"]
    )
    days = {t.kind + str(i): d for i, (d, t) in enumerate(placed)}
    assert unscheduled == 0
    for d, t in placed:
        assert (start + timedelta(d)).weekday() < 5  # weekends have no study time
    by_day: dict[int, int] = {}
    for d, t in placed:
        by_day[d] = by_day.get(d, 0) + t.minutes
    assert all(v <= 45 for v in by_day.values())
    learn = next(d for d, t in placed if t.kind == "learn")
    practice = [d for d, t in placed if t.kind == "practice"]
    assert all(p > learn for p in practice) and practice[1] - practice[0] >= 2
    assert any(t.kind == "mock_exam" for _, t in placed)
    assert days  # deterministic: the same inputs place the same way
    again, _ = schedule(start, start + timedelta(days=14), [45] * 5 + [0, 0], tasks, ["c1"])
    assert [(d, t.kind) for d, t in again] == [(d, t.kind) for d, t in placed]
    # Too little time: the rest is reported, not squeezed in.
    _, short = schedule(start, start + timedelta(days=2), [15] * 7, tasks, ["c1"])
    assert short > 0


def test_generated_questions_are_checked_before_they_can_become_drafts():
    item = {
        "kind": "fill_blank",
        "en": {"prompt": "Clouds form by ____.", "accepted": ["condensation"]},
    }
    assert candidate_problems(item, "en", "This change is condensation.", []) == []
    assert "answer_not_on_page" in candidate_problems(item, "en", "Rain falls.", [])
    assert "duplicate" in candidate_problems(
        item, "en", "This is condensation.", ["Clouds form by ____ ."]
    )


# --- API: kinds, learner model, adaptive selection ------------------------------------------


@pytest.fixture
def bank(connection):
    """Six checked questions over three concepts (true/false, fill-in, MCQ) and one draft."""
    with edit(connection) as db:
        block = db.scalars(
            select(BlockRow).join(PageRow).where(PageRow.chapter_id == CHAPTER).limit(1)
        ).one()
        tf = [{"id": "true", "text": "True"}, {"id": "false", "text": "False"}]
        for qid, concept, kind, extra, status in (
            ("lm-tf-1", "lm-a", "true_false", dict(options=tf, correct_option_id="true"), "developer_checked"),
            ("lm-tf-2", "lm-a", "true_false", dict(options=tf, correct_option_id="false"), "developer_checked"),
            ("lm-fb-1", "lm-b", "fill_blank", dict(answer={"accepted": ["vapour"]}), "developer_checked"),
            ("lm-fb-2", "lm-b", "fill_blank", dict(answer={"accepted": ["condensation"]}), "developer_checked"),
            ("lm-fb-3", "lm-c", "fill_blank", dict(answer={"accepted": ["evaporation"]}), "developer_checked"),
            ("lm-fb-4", "lm-c", "fill_blank", dict(answer={"accepted": ["boiling"]}), "teacher_reviewed"),
            ("lm-draft", "lm-c", "fill_blank", dict(answer={"accepted": ["x"]}), "draft"),
        ):  # fmt: skip
            db.add(
                QuestionRow(
                    id=qid, version=1, revision_id=REVISION, chapter_id=CHAPTER, block_id=block.id,
                    concept_id=concept, difficulty="medium", prompt=f"{qid}?",
                    kind=kind, rationale="From the page.", authorship="self_authored_demo",
                    review_status=status, **{"options": [], "correct_option_id": None, **extra},
                )
            )  # fmt: skip
    return None


def assess(client, user="a", key="1", selection="random", count=20, difficulty="medium"):
    body = {"scope": SCOPE, "item_count": count, "difficulty": difficulty, "selection": selection}
    r = client.post("/v1/assessments", json=body, headers=headers(user, f"lm-assess-{key}"))
    return r


def take(client, data, answers, user="a", key="1"):
    t = client.post(
        "/v1/attempts", json={"assessment_id": data["id"]}, headers=headers(user, f"lm-att-{key}")
    )
    r = client.post(
        f"/v1/attempts/{t.json()['data']['id']}/submit",
        json={"answers": answers},
        headers=headers(user, f"lm-sub-{key}"),
    )
    assert r.status_code == 200, r.text
    return r.json()["data"]


def wrong_answers(questions):
    out = []
    for q in questions:
        if q["kind"] == "true_false":
            out.append(
                {"question_id": q["id"], "option_id": "false" if q["id"] == "lm-tf-1" else "true"}
            )
        else:
            out.append({"question_id": q["id"], "text": "nothing"})
    return out


def test_new_kinds_are_graded_and_drafts_never_reach_learners(client, bank):
    data = assess(client).json()["data"]
    ids = {q["id"] for q in data["questions"]}
    assert "lm-draft" not in ids and {"lm-tf-1", "lm-fb-1"} <= ids
    tf = next(q for q in data["questions"] if q["id"] == "lm-tf-1")
    assert [o["id"] for o in tf["options"]] == ["true", "false"]
    answers = [
        {"question_id": "lm-tf-1", "option_id": "true"},
        {"question_id": "lm-fb-1", "text": " Vapour "},
        {"question_id": "lm-fb-2", "text": "condensaton"},  # fill-in is exact: no typo allowance
    ]
    result = take(client, data, answers)
    got = {i["question_id"]: i["correct"] for i in result["items"]}
    assert got["lm-tf-1"] and got["lm-fb-1"] and not got["lm-fb-2"]


def test_mastery_updates_from_graded_answers_and_stays_private(client, bank):
    data = assess(client, key="m1").json()["data"]
    take(client, data, wrong_answers(data["questions"]), key="m1")
    data = assess(client, key="m2").json()["data"]
    take(client, data, wrong_answers(data["questions"]), key="m2")
    items = {
        i["concept_id"]: i
        for i in client.get("/v1/learning/mastery", headers=headers()).json()["data"]["items"]
    }
    a = items["lm-a"]
    assert a["observed_answers"] == 4 and a["correct_answers"] == 0
    assert a["estimate"] < P_INIT and a["label"] == "needs_practice"
    assert a["policy_version"] == "bkt-uncalibrated-v1"
    other = client.get("/v1/learning/mastery", headers=headers("b")).json()["data"]["items"]
    assert not any(i["concept_id"].startswith("lm-") for i in other)
    recs = client.get("/v1/learning/recommendations", headers=headers()).json()["data"]["items"]
    assert recs[0]["reason_code"] == "weak_concept" and recs[0]["evidence"]["correct"] == 0
    assert any(r["reason_code"] == "recent_mistakes" for r in recs)
    # The learner can now practise exactly what went wrong, with the reasons shown.
    weak = assess(client, key="m3", selection="weak").json()["data"]
    assert weak["selection"] == "weak" and weak["questions"]
    assert all(
        "previous_mistake" in q["reasons"] or "low_mastery" in q["reasons"]
        for q in weak["questions"]
    )
    mistakes = assess(client, key="m4", selection="mistakes").json()["data"]
    assert {q["id"] for q in mistakes["questions"]} <= {q["id"] for q in data["questions"]}
    analytics = client.get("/v1/learning/analytics", headers=headers()).json()["data"]
    assert analytics["answered"] >= 12 and analytics["correct"] == 0
    assert analytics["reading_time_measured"] is False
    assert sum(w["answered"] for w in analytics["weekly"]) == analytics["answered"]


def test_adaptive_selection_prefers_unpractised_concepts_and_spreads_them(client, bank):
    picked = assess(client, key="ad1", selection="adaptive", count=3).json()["data"]["questions"]
    concepts = [q["concept_id"] for q in picked]
    assert all("not_practised" in q["reasons"] for q in picked)
    assert max(concepts.count(c) for c in set(concepts)) <= 2


def test_mistakes_selection_needs_mistakes(client, bank):
    assert assess(client, user="b", key="none", selection="mistakes").status_code == 404


# --- API: planner -------------------------------------------------------------------------


def test_a_plan_is_built_updated_and_private(client, bank):
    exam = (date.today() + timedelta(days=10)).isoformat()
    body = {
        "revision_id": REVISION,
        "chapter_ids": [CHAPTER],
        "exam_date": exam,
        "daily_minutes": 30,
    }
    r = client.post("/v1/learning/study-plan", json=body, headers=headers())
    assert r.status_code == 201, r.text
    plan = r.json()["data"]
    assert plan["activities"] and plan["policy_version"] == "greedy-constrained-v1"
    per_day: dict[str, int] = {}
    for a in plan["activities"]:
        per_day[a["day"]] = per_day.get(a["day"], 0) + a["minutes"]
        assert a["day"] < exam
    assert max(per_day.values()) <= 30
    first = plan["activities"][0]
    assert (
        client.patch(
            f"/v1/learning/study-plan/activities/{first['id']}",
            json={"status": "done"},
            headers=headers("b"),
        ).status_code
        == 404
    )  # another learner's activity does not exist for them
    done = client.patch(
        f"/v1/learning/study-plan/activities/{first['id']}",
        json={"status": "done"},
        headers=headers(),
    ).json()["data"]
    assert next(a for a in done["activities"] if a["id"] == first["id"])["status"] == "done"
    second = next(a for a in done["activities"] if a["status"] == "planned")
    moved_day = (date.fromisoformat(second["day"]) + timedelta(days=1)).isoformat()
    moved = client.patch(
        f"/v1/learning/study-plan/activities/{second['id']}",
        json={"day": moved_day},
        headers=headers(),
    ).json()["data"]
    kept = next(a for a in moved["activities"] if a["id"] == second["id"])
    assert kept["day"] == moved_day and kept["reason_code"] == "rescheduled"
    assert any(a["id"] == first["id"] and a["status"] == "done" for a in moved["activities"])
    too_late = client.patch(
        f"/v1/learning/study-plan/activities/{second['id']}", json={"day": exam}, headers=headers()
    )
    assert too_late.status_code == 422
    assert client.get("/v1/learning/study-plan", headers=headers("b")).status_code == 404
    bad = dict(body, exam_date=(date.today() - timedelta(days=1)).isoformat())
    assert client.post("/v1/learning/study-plan", json=bad, headers=headers()).status_code == 422


# --- API: notes and flashcards -------------------------------------------------------------


def page_with_text(connection):
    with edit(connection) as db:
        page = db.scalars(select(PageRow).where(PageRow.chapter_id == CHAPTER).limit(1)).one()
        return page.id, page.original_text


def test_notes_keep_only_the_books_words_and_stay_private(client, connection):
    page_id, text = page_with_text(connection)
    quote = " ".join(text.split()[:6])
    base = {"revision_id": REVISION, "chapter_id": CHAPTER, "page_id": page_id}
    ok = client.post(
        "/v1/notes",
        json={**base, "id": "note-lm-0001", "quote": quote, "body": "Key idea"},
        headers=headers(),
    )
    assert ok.status_code == 201, ok.text
    assert (
        client.post(
            "/v1/notes",
            json={**base, "id": "note-lm-0002", "quote": "words not on the page"},
            headers=headers(),
        ).status_code
        == 422
    )
    assert (
        client.get("/v1/notes?q=key", headers=headers()).json()["data"]["items"][0]["id"]
        == "note-lm-0001"
    )
    assert client.get("/v1/notes?q=key", headers=headers("b")).json()["data"]["items"] == []
    assert (
        client.patch("/v1/notes/note-lm-0001", json={"body": "x"}, headers=headers("b")).status_code
        == 404
    )
    assert (
        client.patch("/v1/notes/note-lm-0001", json={"body": "Edited"}, headers=headers()).json()[
            "data"
        ]["body"]
        == "Edited"
    )
    assert client.delete("/v1/notes/note-lm-0001", headers=headers("b")).status_code == 404
    assert (
        client.delete("/v1/notes/note-lm-0001", headers=headers()).json()["data"]["deleted"] is True
    )


def test_flashcards_are_scheduled_by_ratings_and_mistakes_become_cards(client, bank):
    deck = client.post(
        "/v1/flashcards/decks", json={"id": "deck-lm-0001", "title": "Water"}, headers=headers()
    )
    assert deck.status_code == 201
    card = client.post(
        "/v1/flashcards/cards",
        json={"id": "card-lm-0001", "deck_id": "deck-lm-0001", "front": "Q", "back": "A"},
        headers=headers(),
    )
    assert card.status_code == 201
    assert (
        client.post(
            "/v1/flashcards/cards",
            json={"id": "card-lm-0002", "deck_id": "deck-lm-0001", "front": "Q", "back": "A"},
            headers=headers("b"),
        ).status_code
        == 404
    )  # cannot add to another learner's deck
    queue = client.get("/v1/flashcards/queue", headers=headers()).json()["data"]
    assert queue["due_count"] >= 1 and queue["policy_version"] == "fsrs-4.5-default"
    good = client.post(
        "/v1/flashcards/cards/card-lm-0001/reviews",
        json={"rating": 3, "duration_ms": 5000},
        headers=headers(),
    ).json()["data"]
    assert (
        good["state"] == "review" and good["reps"] == 1 and good["due"] > queue["cards"][0]["due"]
    )
    again = client.post(
        "/v1/flashcards/cards/card-lm-0001/reviews", json={"rating": 1}, headers=headers()
    ).json()["data"]
    assert again["lapses"] == 1 and again["state"] == "relearning"
    assert (
        client.post(
            "/v1/flashcards/cards/card-lm-0001/reviews", json={"rating": 3}, headers=headers("b")
        ).status_code
        == 404
    )
    data = assess(client, key="fc").json()["data"]
    take(client, data, wrong_answers(data["questions"]), key="fc")
    made = client.post(
        "/v1/flashcards/from-mistakes", json={"revision_id": REVISION}, headers=headers()
    ).json()["data"]
    assert made["created"] >= 1
    again = client.post(
        "/v1/flashcards/from-mistakes", json={"revision_id": REVISION}, headers=headers()
    ).json()["data"]
    assert again["created"] == 0 and again["existing"] == made["created"]
    queue = client.get("/v1/flashcards/queue", headers=headers()).json()["data"]
    flags = [c["weak_concept"] for c in queue["cards"]]
    assert flags == sorted(flags, reverse=True)  # weak-concept cards come first
    theirs = client.get("/v1/flashcards/decks", headers=headers("b")).json()["data"]["items"]
    assert all(d["id"] != "deck-lm-0001" for d in theirs)


def test_photo_vision_is_disabled_unless_activated(client):
    body = {
        "image_base64": "iVBORw0KGgoAAAA=",
        "content_type": "image/png",
        "consent_external_processing": True,
    }
    r = client.post("/v1/photo/vision", json=body, headers=headers())
    assert r.status_code == 503 and r.json()["error"]["code"] == "capability_disabled"


def test_unprocessed_official_nctb_books_are_links_only(client):
    r = client.get("/v1/nctb/official-books?grade=9&medium=english", headers=headers())
    items = r.json()["data"]["items"]
    assert r.status_code == 200 and items
    assert all(
        i["grade"] == "9-10" and i["official_page"].startswith("https://nctb.gov.bd/")
        for i in items
    )
    assert set(items[0]) == {
        "academic_year",
        "grade",
        "version",
        "title",
        "serial",
        "subject_family",
        "official_page",
        "availability",
        "book_id",
        "pdf_url",
        "source_sha256",
    }  # metadata only: no text, page or file of the book
    # No NCTB book is imported here, so every book is a link: nothing to add, no PDF offered.
    assert {i["availability"] for i in items} == {"official_link"}
    assert not any(i["pdf_url"] or i["source_sha256"] for i in items)
