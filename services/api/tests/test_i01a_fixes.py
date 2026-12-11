"""I-01A low-risk correctness fixes (R-03 defects; consumed holdouts are not re-measured)."""

import asyncio
from types import SimpleNamespace

import pytest

from services.api.multilingual_rag import MultilingualRetriever, defined_term, defines
from services.api.tutor import labelled, searchable


@pytest.mark.parametrize(
    ("question", "term"),
    [("শ্রমণ কাকে বলে?", "শ্রমণ"), ("What is humidity?", "humidity"), ("Define a prism.", "prism"),
     ("Why is the sky blue?", None), ("What does evaporation do?", None)],
)  # fmt: skip
def test_definition_questions_name_their_term(question, term):
    assert defined_term(question) == term


def test_a_defining_sentence_is_told_apart_from_a_mention():
    assert defines("শিক্ষানবিশ জীবন পালনকারীকে শ্রমণ বলা হয় ।", "শ্রমণ")
    assert not defines("৪. সত্যনন্দ শ্রমণ- ক. সুচরিত শীলের অনুশীলন করেন", "শ্রমণ")
    assert defines("The quantity of vapours in the air is called humidity.", "humidity")


class _Scores:
    def __init__(self, by_text):
        self.by_text = by_text

    async def score(self, query, texts):
        return [self.by_text[t] for t in texts]


def test_the_defining_passage_wins_among_passages_that_clear_the_floor():
    mention = "৪. সত্যনন্দ শ্রমণ- ক. সুচরিত শীলের অনুশীলন করেন। শ্রমণদের শীল।"
    definition = "শিক্ষানবিশ জীবন পালনকারীকে শ্রমণ বলা হয়।"
    docs = [SimpleNamespace(doc=SimpleNamespace(id=i, text=t))
            for i, t in (("mention", mention), ("definition", definition))]  # fmt: skip
    r = MultilingualRetriever.__new__(MultilingualRetriever)
    r.reranker = _Scores({mention: 0.9, definition: 0.6})
    r.gate = SimpleNamespace(rerank_floor=0.3, rerank_fallback=0.2, contradiction=0.9)
    r.entailment = None

    async def legacy(*_):
        return ["mention", "definition"], None

    r._legacy_rank = legacy
    ranked, pick, _ = asyncio.run(r.rank("শ্রমণ কাকে বলে?", "শ্রমণ কাকে বলে?", docs, None))
    assert pick == "definition" and ranked[0] == "definition"
    r.reranker = _Scores({mention: 0.9, definition: 0.1})  # below the floor: not promoted
    _, pick, _ = asyncio.run(r.rank("শ্রমণ কাকে বলে?", "শ্রমণ কাকে বলে?", docs, None))
    assert pick == "mention"


@pytest.mark.parametrize(
    ("question", "search"),
    [("অবস্থান্তর মৌল নিয়ে আমার পরীক্ষা নাও।", "অবস্থান্তর মৌল ।"),
     ("Test me on impossible events.", "impossible events."),
     ("obosthantor moul niye amar porikkha nao", "obosthantor moul"),
     ("What is a test tube?", "What is a test tube?")],
)  # fmt: skip
def test_a_request_to_be_tested_is_not_searched(question, search):
    assert searchable(question) == search


def test_a_multi_part_correction_names_the_part_it_corrects():
    from services.api.tests.test_r02_modes import _answer

    answer = _answer().model_copy(update={"notice": "misconception"})
    plan = SimpleNamespace(ambiguous=False, unsupported=(), corrected_parts=("why does X happen",))
    shown = labelled(answer, plan, "en")
    assert shown.limitations[-1] == "The correction is about: why does X happen."
