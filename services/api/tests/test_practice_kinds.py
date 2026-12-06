# ruff: noqa: F811  (pytest fixtures imported from test_slice)
"""F-04: numeric and short-answer questions, timed exams, and the question bank's guard."""

from datetime import timedelta
from fractions import Fraction

import pytest
from sqlalchemy import select

from services.api import practice
from services.api.practice import AttemptRow, QuestionRow, number, typed_correct
from services.api.seed_demo import CHAPTER, REVISION
from services.api.sources import BlockRow, PageRow
from services.ingestion.question_bank import supported

from services.api.tests.test_slice import SCOPE, client, connection, edit, engine, headers  # noqa: F401


@pytest.mark.parametrize(
    "typed, value",
    [("40", 40), ("৪০", 40), ("40 square metres", 40), ("3/5", Fraction(3, 5)), ("২৫%", 25),
     ("1,000", 1000), ("0.75", Fraction(3, 4)), ("abc", None), ("1/0", None)],
)  # fmt: skip
def test_typed_numbers_in_bangla_or_english(typed, value):
    assert number(typed) == value


class Q:
    def __init__(self, kind, answer):
        self.kind, self.answer = kind, answer


def test_numeric_tolerance_and_short_answer_normalization():
    exact = Q("numeric", {"value": "40", "tolerance": "0", "unit": "square metres"})
    assert typed_correct(exact, "৪০") and not typed_correct(exact, "41")
    loose = Q("numeric", {"value": "3.14", "tolerance": "0.01", "unit": None})
    assert typed_correct(loose, "3.15") and not typed_correct(loose, "3.2")
    short = Q("short_answer", {"accepted": ["chlorophyll", "ক্লোরোফিল"]})
    assert typed_correct(short, "  Chlorophyll. ")
    assert typed_correct(short, "chlorophyl")  # one slip in a long word
    assert typed_correct(short, "ক্লোরোফিল")
    assert not typed_correct(short, "oxygen")
    assert not typed_correct(Q("short_answer", {"accepted": ["lava"]}), "java")  # short words exact


def test_the_bank_only_accepts_answers_found_on_their_page():
    item = {"kind": "numeric", "answer": {"value": "4"}, "en": {}, "bn": {}}
    assert supported(item, "en", "The heart has four chambers.")
    assert supported(item, "bn", "হৃৎপিণ্ডের চারটি প্রকোষ্ঠ আছে।")
    assert not supported(item, "en", "The heart pumps blood.")
    mcq = {"kind": "mcq", "bn": {"options": ["লব", "হর", "x", "y"], "correct": 1}}
    assert supported(mcq, "bn", "নিচের সংখ্যা ৪ হলো হর।")
    short = {"kind": "short_answer", "bn": {"accepted": ["আলোর বিচ্ছুরণ"]}}
    assert supported(short, "bn", "এই ছড়িয়ে পড়াকে আলোর বিচ্ছুরণ বলে।")


@pytest.fixture
def typed_questions(connection):
    with edit(connection) as db:
        block = db.scalars(
            select(BlockRow).join(PageRow).where(PageRow.chapter_id == CHAPTER).limit(1)
        ).one()
        for qid, kind, answer in (
            ("kinds-numeric", "numeric", {"value": "2", "tolerance": "0", "unit": "states"}),
            ("kinds-short", "short_answer", {"accepted": ["evaporation"]}),
        ):
            db.add(
                QuestionRow(
                    id=qid, version=1, revision_id=REVISION, chapter_id=CHAPTER,
                    block_id=block.id, concept_id="kinds", difficulty="hard", prompt=f"{kind}?",
                    options=[], correct_option_id=None, kind=kind, answer=answer,
                    rationale="From the page.", authorship="self_authored_demo",
                )
            )  # fmt: skip
    return ["kinds-numeric", "kinds-short"]


def start(client, mode="practice", minutes=None, key="kinds-1"):
    body = {"scope": SCOPE, "item_count": 2, "difficulty": "hard", "mode": mode}
    if minutes:
        body["time_limit_minutes"] = minutes
    a = client.post("/v1/assessments", json=body, headers=headers("a", f"assess-{key}"))
    assert a.status_code == 201, a.text
    t = client.post(
        "/v1/attempts",
        json={"assessment_id": a.json()["data"]["id"]},
        headers=headers("a", f"attempt-{key}"),
    )
    assert t.status_code == 201, t.text
    return a.json()["data"], t.json()["data"]["id"]


def test_typed_questions_are_sent_without_keys_and_graded_on_the_server(client, typed_questions):
    data, attempt = start(client)
    kinds = {q["kind"] for q in data["questions"]}
    assert kinds == {"numeric", "short_answer"} and all(not q["options"] for q in data["questions"])
    assert "evaporation" not in str(data) and '"2"' not in str(data["questions"])
    answers = [
        {"question_id": "kinds-numeric", "value": "২"},
        {"question_id": "kinds-short", "text": "Evaporation"},
    ]
    r = client.post(
        f"/v1/attempts/{attempt}/submit",
        json={"answers": answers},
        headers=headers("a", "submit-kinds-1"),
    )
    assert r.status_code == 200, r.text
    result = r.json()["data"]
    assert result["correct_count"] == 2
    item = next(i for i in result["items"] if i["question_id"] == "kinds-numeric")
    assert item["expected"] == "2 states" and item["given"] == "২" and item["citations"]


def test_an_answer_must_match_the_question_kind(client, typed_questions):
    _, attempt = start(client, key="kinds-2")
    wrong = [{"question_id": "kinds-numeric", "text": "two"}]
    r = client.post(
        f"/v1/attempts/{attempt}/submit",
        json={"answers": wrong},
        headers=headers("a", "submit-kinds-2"),
    )
    assert r.status_code == 422
    both = [{"question_id": "kinds-short", "text": "x", "value": "1"}]
    r = client.post(
        f"/v1/attempts/{attempt}/submit",
        json={"answers": both},
        headers=headers("a", "submit-kinds-3"),
    )
    assert r.status_code == 422


def test_a_timed_exam_refuses_a_late_submission(client, typed_questions, connection):
    data, attempt = start(client, mode="exam", minutes=5, key="kinds-exam")
    assert data["use"] == "timed_exam" and data["time_limit_seconds"] == 300
    with edit(connection) as db:
        row = db.get(AttemptRow, attempt)
        row.created_at = practice.now() - timedelta(minutes=5, seconds=31)
    late = client.post(
        f"/v1/attempts/{attempt}/submit",
        json={"answers": []},
        headers=headers("a", "submit-late-1"),
    )
    assert late.status_code == 409 and "time is over" in late.json()["error"]["message"]
    bad = {"scope": SCOPE, "mode": "exam"}
    assert (
        client.post("/v1/assessments", json=bad, headers=headers("a", "assess-nolimit")).status_code
        == 422
    )


def test_an_exam_submitted_in_time_is_graded(client, typed_questions):
    _, attempt = start(client, mode="exam", minutes=5, key="kinds-exam2")
    r = client.post(
        f"/v1/attempts/{attempt}/submit",
        json={"answers": []},
        headers=headers("a", "submit-exam-2"),
    )
    assert r.status_code == 200 and r.json()["data"]["correct_count"] == 0
