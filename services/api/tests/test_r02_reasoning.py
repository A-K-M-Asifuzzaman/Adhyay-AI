"""R-02 reasoning fixes found on the real-textbook development split (docs/v2/r02)."""

import pytest

from services.api.claim_check import Verdict, assess, prepare
from services.api.multilingual_rag import topical
from services.api.query_parts import generic_only


@pytest.mark.parametrize(
    "follow_up",
    ["Explain that again in simple words.", "আরও সহজভাবে বুঝিয়ে বলো।", "aro shohoje bujhiye bolo"],
)
def test_requests_for_a_simpler_retelling_name_no_topic(follow_up):
    assert generic_only(topical(follow_up))


@pytest.mark.parametrize("question", ["What is humidity?", "খর পানি কাকে বলে?", "khor pani ki?"])
def test_real_questions_still_name_a_topic(question):
    assert not generic_only(topical(question))


def test_short_bangla_and_banglish_counts_are_numbers():
    assert prepare("দুটি কোষ, duti kosh, দুইটি") == "2টি কোষ, 2ti kosh, 2টি"
    assert prepare("দুধ ও দুর্গ") == "দুধ ও দুর্গ"  # not counts


def test_a_wrong_count_contradicts_the_page():
    page = "এ ধরনের কোষ বিভাজনে একটি কোষ থেকে চারটি কোষের সৃষ্টি হয়।"
    assert assess("একটি কোষ থেকে দুটি কোষ সৃষ্টি হয়", [page]).verdict == Verdict.CONTRADICTED
    assert assess("একটি কোষ থেকে চারটি কোষ সৃষ্টি হয়", [page]).verdict == Verdict.SUPPORTED


@pytest.mark.parametrize(
    ("question", "parts"),
    [
        ("বৃত্তের ব্যাসার্ধ কাকে বলে এবং রম্বস কাকে বলে?", 2),
        ("sushom prism ki ar doibo porikkha kake bole?", 2),
        ("দ্রবণ কাকে বলে?", 1),
        ("মিসকিন কাদের বলে?", 1),
    ],
)
def test_textbook_definition_questions_split_like_any_other(question, parts):
    """NCTB asks "X কাকে বলে?" (found on the R-02 holdout; not re-measured there)."""
    from services.api.query_parts import split_parts

    assert len(split_parts(question)) == parts
