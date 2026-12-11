"""R-03 correctness fixes found on the fresh development split (docs/v2/r03)."""

import asyncio
from types import SimpleNamespace

import pytest

from services.api.banglish import bangla_pivot, romanize
from services.api.multilingual_rag import MultilingualRetriever
from services.api.tutor import searchable


@pytest.mark.parametrize(
    ("question", "search"),
    [
        ("Explain global warming in depth.", "Explain global warming ."),
        ("সালোকসংশ্লেষণ সহজভাবে বুঝিয়ে দাও", "সালোকসংশ্লেষণ বুঝিয়ে দাও"),
        ("photosynthesis shohoje bujhiye bolo", "photosynthesis"),
        (
            "khor pani keno saban er sathe shohoje fena toiri kore?",
            "khor pani keno saban er sathe shohoje fena toiri kore?",
        ),
        ("What is global warming?", "What is global warming?"),
    ],
)
def test_how_to_say_it_is_left_out_of_the_search(question, search):
    assert searchable(question) == search


def test_inherent_vowel_after_a_silent_phala_is_spoken():
    assert romanize("ধ্বনি") == "dhoni" and romanize("জ্বলে") == "jole"


def test_a_banglish_word_takes_the_books_more_frequent_sound_alike():
    # ধনী and ধ্বনি both read "dhoni": the scope's more frequent word wins.
    assert bangla_pivot("dhoni kake bole?", ("ধ্বনি", "ধনী")) == "ধ্বনি kake bole?"
    assert bangla_pivot("dhoni kake bole?", ("ধনী", "ধ্বনি")) == "ধনী kake bole?"


class _AlwaysContradicts:
    calls = 0

    async def judge(self, passage, premise):
        _AlwaysContradicts.calls += 1
        return SimpleNamespace(contradiction=1.0)


@pytest.mark.parametrize(
    "question",
    [
        "রুলার দিয়ে কেন বৃত্তের পরিধি মাপা যায় না?",  # negated premise
        "বৃত্তের পরিধি কীভাবে মাপা যায়?",  # possibility premise
    ],
)
def test_negated_and_possibility_premises_are_never_left_to_the_model(question):
    page = (
        "বৃত্ত সরলরেখা নয় বলে রুলারের সাহায্যে বৃত্তের পরিধির দৈর্ঘ্য পরিমাপ করা যায় না। "
        "পরিধি মাপার একটি সহজ উপায় আছে।"
    )
    r = MultilingualRetriever.__new__(MultilingualRetriever)
    r.entailment, r.gate = _AlwaysContradicts(), SimpleNamespace(contradiction=0.5)
    _AlwaysContradicts.calls = 0
    flagged = asyncio.run(r.misconception(page, question))
    assert _AlwaysContradicts.calls == 0 and flagged in (False, True)


def test_guide_me_never_reveals_on_the_first_turn_even_with_one_hint():
    from services.api import modes
    from services.api.tests.test_r02_modes import _answer

    # A passage with no recognisable term yields only the page hint.
    first = modes.study("guide_me", _answer(), "Tell me", "en")
    assert [i.template for i in first.study.items] == ["hint_page"]
    assert first.study.reveal == "on_request"
    more = modes.study("guide_me", _answer(), "another hint", "en", prior=first)
    assert more.study.items[-1].kind == "support" and more.study.reveal == "immediate"


def test_a_question_is_not_judged_as_a_statement():
    from services.api.tutor import statement_contradicted

    class Retriever:
        entailment = _AlwaysContradicts()
        gate = SimpleNamespace(contradiction=0.5)

    e = SimpleNamespace(
        page=SimpleNamespace(original_text="The cochlea is coiled."),
        block=SimpleNamespace(span_start=0, span_end=22),
    )
    _AlwaysContradicts.calls = 0
    assert asyncio.run(statement_contradicted(Retriever(), "What is the cochlea?", [e])) is False
    assert _AlwaysContradicts.calls == 0
    assert asyncio.run(statement_contradicted(Retriever(), "I think the cochlea is flat.", [e]))
