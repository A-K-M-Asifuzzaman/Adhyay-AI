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
        ("photosynthesis shohoje bolo", "photosynthesis bolo"),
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
