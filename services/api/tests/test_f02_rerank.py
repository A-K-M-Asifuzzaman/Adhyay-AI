# ruff: noqa: F811  (pytest fixtures imported from test_slice)
"""F-02 cross-encoder answerability, Banglish pivot and premise checks. The reranker is a
deterministic fixture; no model is loaded."""

import asyncio

import pytest

from services.api.banglish import bangla_pivot
from services.api.cross_encoder import LocalCrossEncoder
from services.api.multilingual_index import EmbeddingSpec, VersionedIndex
from services.api.multilingual_rag import (
    MultilingualRetriever,
    Relevance,
    admissible,
    explicit_premise,
)
from services.api.reader import evidence
from services.api.retrieval import HashEmbedder
from services.api.seed_demo import CHAPTER, REVISION
from services.api.sources import RevisionRow

from test_slice import connection, edit, engine  # noqa: F401

SPEC = EmbeddingSpec("hash-v1", "fixture-1", 64, "fixture")


class FixedReranker:
    """Scores a passage by whether it contains the marker word, and records what it saw."""

    def __init__(self, marker, high=0.95, low=0.01):
        self.marker, self.high, self.low, self.queries = marker, high, low, []

    async def score(self, query, passages):
        self.queries.append(query)
        return [self.high if self.marker in p.lower() else self.low for p in passages]


def retriever(reranker, **gate):
    return MultilingualRetriever(
        VersionedIndex(HashEmbedder(64), SPEC), Relevance(dense_floor=1, **gate), reranker
    )


def run_in_session(connection, work):  # noqa: F811
    async def run():
        with edit(connection) as db:
            await work(evidence(db, db.get(RevisionRow, REVISION), [CHAPTER]))

    asyncio.run(run())


def test_the_cross_encoder_decides_answerability_and_order(connection):  # noqa: F811
    async def work(rows):
        answer = await retriever(FixedReranker("evaporat")).plan("What does evaporation do?", rows)
        assert answer.context.evidence
        assert "evaporat" in answer.context.excerpts[0].quote.lower()
        # A topically related question the passages do not answer is withheld.
        none = await retriever(FixedReranker("zzz")).plan("What does evaporation do?", rows)
        assert not none.context.evidence and "abstain" in none.stages

    run_in_session(connection, work)


def test_the_legacy_choice_needs_a_minimum_cross_encoder_score(connection):  # noqa: F811
    async def work(rows):
        weak = FixedReranker("evaporat", high=0.1)
        kept = await retriever(weak, rerank_fallback=0.05).plan("What does evaporation do?", rows)
        dropped = await retriever(weak, rerank_fallback=0.2).plan("What does evaporation do?", rows)
        assert kept.context.evidence and not dropped.context.evidence

    run_in_session(connection, work)


def test_banglish_is_scored_in_bangla_script_only(connection):  # noqa: F811
    async def work(rows):
        fixed = FixedReranker("zzz")
        await retriever(fixed).plan("bashpibhobon ki?", rows)
        assert fixed.queries and all("ki?" not in q for q in fixed.queries)

    run_in_session(connection, work)


def test_bangla_pivot_uses_the_source_vocabulary_and_keeps_unknown_words():
    vocab = ["জলীয়", "বাষ্প", "থেকে", "পানির", "ফোঁটা", "নাম"]
    assert bangla_pivot("jolio bashpo theke pani ki?", vocab) == "জলীয় বাষ্প থেকে পানির কী?"
    assert bangla_pivot("akash keno nil", vocab) == "akash কেন nil"
    assert bangla_pivot("ki", []) == "কী"


@pytest.mark.parametrize(
    "question, premise",
    [
        (
            "Why does the bulb glow when the switch is open?",
            "the bulb glow when the switch is open",
        ),
        ("How do two north poles attract each other?", "two north poles attract each other"),
        ("বর্তনীর সুইচ খোলা থাকলে বাতি কেন জ্বলে?", "বর্তনীর সুইচ খোলা থাকলে বাতি জ্বলে"),
        ("Why can steam fill the space?", None),  # possibility asked, not asserted
        ("বাষ্প জায়গা ভরে ফেলতে পারে কেন?", None),
        ("What is evaporation?", None),
    ],
)
def test_explicit_premises_in_english_and_bangla(question, premise):
    assert explicit_premise(question) == premise


def test_admissibility_blocks_borrowed_numbers_units_and_contradicted_premises():
    page = "When the switch is closed the bulb lights. When the switch is open no current flows."
    assert admissible("What happens when the switch is closed?", page, "x")
    assert not admissible("What happens to 40 bulbs?", page, "x")
    assert not admissible("How many litres flow?", page, "x")
    assert not admissible(
        "q", "সুইচ খোলা থাকলে পথটি ভেঙে যায় এবং বিদ্যুৎ প্রবাহিত হয় না।", "সুইচ খোলা থাকলে বিদ্যুৎ প্রবাহিত হয় কেন?"
    )


def test_the_cross_encoder_requires_a_pinned_local_snapshot(tmp_path):
    with pytest.raises(ValueError, match="pinned"):
        LocalCrossEncoder(tmp_path)
    pinned = tmp_path / ("a" * 40)
    pinned.mkdir()
    (pinned / "model.safetensors").write_bytes(b"")
    assert LocalCrossEncoder(pinned).spec.revision == "a" * 40


def test_one_learner_cannot_hold_two_tutor_slots():
    from services.api.responses import ApiError
    from services.api.turn_admission import TurnAdmission

    async def run():
        gate = TurnAdmission(active=2, queued=2, wait_seconds=1)
        async with gate.slot("learner-a"):
            with pytest.raises(ApiError, match="previous question"):
                async with gate.slot("learner-a"):
                    pytest.fail("a second concurrent turn for the same learner")
            async with gate.slot("learner-b"):
                assert gate.by_learner == {"learner-a": 1, "learner-b": 1}
        assert gate.by_learner == {} and gate.pending == 0
        async with gate.slot("learner-a"):
            pass

    asyncio.run(run())
