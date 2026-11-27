"""Banglish -> Bangla matching (deterministic, no model)."""

import pytest

from services.api.banglish import Vocabulary, expansions, is_banglish, romanize, skeleton


@pytest.mark.parametrize(
    "bangla,banglish",
    [
        ("সালোকসংশ্লেষণ", "salokshongshleshon"),
        ("বাষ্পীভবন", "bashpibhobon"),
        ("আলম্ব", "alombo"),  # ম্ব: ব is spoken
        ("জ্বলে", "jole"),  # ব-ফলা is silent
        ("ম্যাগমা", "magma"),  # য-ফলা is silent, its vowel kept
        ("ক্ষার", "khar"),  # ক্ষ reads "kh"
        ("এসিড", "acid"),  # c before i reads s
        ("জোয়ার", "jowar"),
        ("ফুসফুস", "fusfus"),  # f/ph
        ("বিদ্যুৎ", "biddut"),  # doubled letters
        ("ভগ্নাংশ", "vognangsho"),  # v/bh
    ],
)
def test_bangla_and_banglish_share_a_skeleton(bangla, banglish):
    assert skeleton(romanize(bangla)) == skeleton(banglish)


def test_both_unicode_forms_of_nukta_letters_romanize_alike():
    import unicodedata

    assert romanize("জোয়ার") == romanize(unicodedata.normalize("NFD", "জোয়ার"))


@pytest.mark.parametrize(
    "question,expected",
    [
        ("salokshongshleshon kivabe hoy?", True),
        ("150 er 20% koto?", True),
        ("magma jinish", True),
        ("What does water do?", False),
        ("Why are LED bulbs better?", False),
        ("সালোকসংশ্লেষণ কীভাবে হয়?", False),
        ("12345", False),
    ],
)
def test_banglish_detection(question, expected):
    assert is_banglish(question) is expected


def test_expansion_uses_only_scope_words_and_never_question_words():
    vocab = Vocabulary(["সবুজ উদ্ভিদ সালোকসংশ্লেষণ প্রক্রিয়ায় খাদ্য তৈরি করে।"])
    got = expansions("salokshongshleshon kivabe hoy?", vocab)
    assert got == {"salokshongshleshon": ["সালোকসংশ্লেষণ"]}
    assert expansions("What does water do?", vocab) == {}
    assert expansions("bhumikompo kibhabe hoy", vocab) == {}  # not in this scope: nothing invented


def test_hybrid_retrieval_answers_banglish_from_bangla_passages_and_leaves_english_alone():
    import asyncio

    from services.api.retrieval import Doc, HashEmbedder, VectorIndex, hybrid_rank

    docs = [
        Doc("photo", "সবুজ উদ্ভিদ সালোকসংশ্লেষণ প্রক্রিয়ায় পাতায় খাদ্য তৈরি করে।"),
        Doc("tide", "চাঁদের টানে সমুদ্রে জোয়ার ও ভাটা হয়।"),
        Doc("soil", "দোআঁশ মাটি ফসলের জন্য ভালো।"),
    ]
    index = VectorIndex(HashEmbedder())
    banglish = asyncio.run(hybrid_rank("jowar vata kibhabe hoy", docs, index))
    plain = asyncio.run(hybrid_rank("jowar vata kibhabe hoy", docs, index, banglish=False))
    assert banglish.ids[0] == "tide" and banglish.coverage == 1.0
    assert plain.ids[:1] != ["tide"] or plain.coverage == 0.0  # without it, no lexical match
    english = [Doc("e1", "The Moon pulls the sea and makes tides."), Doc("e2", "Soil holds water.")]
    assert asyncio.run(hybrid_rank("What makes tides?", english, index)).ids[0] == "e1"
