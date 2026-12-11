# ruff: noqa: F811  (pytest fixtures imported from test_slice are used as parameters)
"""R-02 learning modes through the API: each mode's study block, Test Me grading across turns,
maths steps, and server-side verification of every study item (services/api/modes.py)."""

import pytest

from services.api import modes
from services.api.schemas import Answer
from services.api.tests.test_slice import (  # noqa: F401  (fixtures)
    client,
    connection,
    create_session,
    create_turn,
    engine,
    events,
)

QUOTE = "Evaporation changes liquid water into water vapour."


def turn(
    client, mode, question="What does evaporation do?", key="turn-key-r02-0001", sid=None, **extra
):
    sid = (
        sid
        or create_session(client, key=f"session-key-{mode}"[:60], mode=mode).json()["data"]["id"]
    )
    r = create_turn(client, sid, question=question, key=key, **extra)
    assert r.status_code == 202, r.text
    data = r.json()["data"]
    complete = events(client, data["events_path"])[-1]
    assert complete["event"] == "complete"
    return sid, data["id"], Answer.model_validate(complete["data"])


def test_explain_mode_answers_are_unchanged(client):
    _, _, answer = turn(client, "explain")
    assert answer.study is None and answer.text == QUOTE


def test_explain_simply_gives_the_defining_sentence(client):
    _, _, answer = turn(client, "explain_simply")
    assert answer.study.mode == "explain_simply" and answer.study.reveal == "immediate"
    assert [(i.kind, i.text) for i in answer.study.items] == [("definition", QUOTE)]


def test_guide_me_gives_hints_progressively_and_the_answer_only_when_asked(client):
    sid, first, answer = turn(client, "guide_me")
    assert answer.study.reveal == "on_request"
    assert [i.template for i in answer.study.items] == ["hint_page", "hint_term"]
    assert answer.study.items[-1].text == "Hint: what does the book say about “Evaporation”?"
    assert all(i.kind == "hint" and i.citation_ids for i in answer.study.items)
    _, second, more = turn(client, "guide_me", "Can I have another hint?",
                           key="turn-key-r02-0004", sid=sid, follow_up_to=first)  # fmt: skip
    assert more.study.reveal == "on_request" and more.study.items[-1].text == (
        "Hint: complete the sentence: ____ changes liquid water into water vapour."
    )
    _, _, shown = turn(client, "guide_me", "Show me the answer",
                       key="turn-key-r02-0005", sid=sid, follow_up_to=second)  # fmt: skip
    assert shown.study.reveal == "immediate"
    assert (shown.study.items[-1].kind, shown.study.items[-1].text) == ("support", QUOTE)


def test_test_me_asks_then_grades_the_reply_against_the_book(client):
    sid, first, answer = turn(client, "test_me")
    (question,) = answer.study.items
    assert question.text == "Fill in the blank: ____ changes liquid water into water vapour."
    assert answer.study.reveal == "after_attempt"
    _, _, right = turn(
        client, "test_me", "evaporatoin", key="turn-key-r02-0002", sid=sid, follow_up_to=first
    )
    assert [i.text for i in right.study.items] == ["Correct! The book says “Evaporation”.", QUOTE]
    _, _, wrong = turn(
        client, "test_me", "condensation", key="turn-key-r02-0003", sid=sid, follow_up_to=first
    )
    assert wrong.study.items[0].template == "incorrect"
    assert wrong.study.items[0].text == "Not quite. The book's answer is “Evaporation”."


def test_step_by_step_uses_the_maths_engine_even_without_a_textbook_page(client):
    _, _, answer = turn(client, "step_by_step", "2x + 3 = 11")
    assert answer.answer_status in ("not_found", "unsupported") and not answer.citations
    kinds = [i.kind for i in answer.study.items]
    assert kinds[-1] == "math_answer" and kinds.count("math_step") >= 2
    assert answer.study.items[-1].text.startswith("Answer: ") and "4" in answer.study.items[-1].text


def test_correct_understanding_labels_a_contradicted_idea():
    answer = _answer()
    corrected = modes.study(
        "correct_understanding", answer, "I think evaporation changes water vapour into liquid water",
        "en", misconception=True,
    )  # fmt: skip
    verdict, sentence = corrected.study.items
    assert verdict.text == "The book disagrees with this idea. It says:"
    assert (sentence.kind, sentence.text) == ("correction", QUOTE)
    agreed = modes.study("correct_understanding", answer, QUOTE, "en")
    assert agreed.study.items[0].template == "agree"


@pytest.mark.parametrize(
    "change",
    [
        {"text": "Evaporation makes clouds."},  # not a sentence of the cited excerpt
        {"text": "Hint: what does the book say about “photosynthesis”?"},  # slot not cited
        {"citation_ids": ["not-cited"]},
    ],
)
def test_tampered_study_items_are_rejected(change):
    answer = modes.study("guide_me", _answer(), "What does evaporation do?", "en", ("evaporation",))
    items = [answer.study.items[-2].model_copy(update=change)]
    bad = answer.model_copy(update={"study": answer.study.model_copy(update={"items": items})})
    with pytest.raises(ValueError):
        modes.verify_study(bad)


def test_maths_steps_must_match_the_engine():
    good = modes.study("step_by_step", _answer(), "2x + 3 = 11", "en")
    modes.verify_study(good)
    items = list(good.study.items)
    items[-1] = items[-1].model_copy(update={"text": "Answer: x = 5"})
    with pytest.raises(ValueError):
        modes.verify_study(
            good.model_copy(update={"study": good.study.model_copy(update={"items": items})})
        )


def _answer() -> Answer:
    from services.api.schemas import Citation

    c = Citation(
        id="cite-1", source_chunk_id="b1", source_page_id="p1", book_id="book", edition_id="ed",
        revision_id="r1", source_kind="synthetic_fixture", source_sha256="0" * 64,
        page_text_sha256="0" * 64, pdf_page_index=0, printed_page_label="1", span_start=0,
        span_end=len(QUOTE), quote=QUOTE, verification_status="verified_excerpt",
        pdf_asset_path="/x.pdf", offset_unit="unicode_code_points",
        highlight_mode="text_span_beside_pdf",
    )  # fmt: skip
    return Answer(
        answer_status="grounded", text=QUOTE, citations=[c], limitations=[],
        claims=[{"text": QUOTE, "citation_ids": ["cite-1"], "support_status": "excerpt_only"}],
    )  # fmt: skip
