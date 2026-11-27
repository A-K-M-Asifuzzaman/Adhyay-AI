"""Regression checks for local Banglish recovery, using synthetic passages."""

import asyncio

from services.api.banglish import recovery_support
from services.api.retrieval import (
    Doc,
    HashEmbedder,
    HybridRetriever,
    VectorIndex,
    conflicting_quantities,
    hybrid_rank,
)


def test_recovery_comparison_requires_two_distinct_topics_in_one_statement():
    q = "copper ar rubber er tafat ki"
    assert recovery_support(q, "তামা বিদ্যুৎ পরিবহন করে, কিন্তু রাবার অপরিবাহী।") is False
    q = "tama ar rabar er tafat ki"
    assert recovery_support(q, "তামা বিদ্যুৎ পরিবহন করে, কিন্তু রাবার অপরিবাহী।")
    assert not recovery_support(q, "তামা ধাতু। রাবার নমনীয়।")
    assert not recovery_support("tama ar copper er tafat ki", "তামা ধাতু।")


def test_mixed_query_preserves_the_stated_actor():
    text = "চাঁদের মহাকর্ষ পৃথিবীর সমুদ্রের পানিকে টানে।"
    assert recovery_support("চাঁদের gravity সমুদ্রকে টানে কি", text)
    assert not recovery_support("পৃথিবীর gravity সমুদ্রকে টানে কি", text)


def test_recovery_returns_matching_original_ids_without_an_extra_embedding_call():
    class CountingEmbedder(HashEmbedder):
        calls = 0

        async def embed(self, texts):
            self.calls += 1
            return await super().embed(texts)

    async def run():
        docs = [
            Doc("supported", "তামা বিদ্যুৎ পরিবহন করে, কিন্তু রাবার অপরিবাহী।"),
            Doc("unrelated", "ব্যাটারি বৈদ্যুতিক শক্তি জোগায়।"),
        ]
        embedder = CountingEmbedder()
        index = VectorIndex(embedder)
        await index.ensure(docs)
        embedder.calls = 0
        ranked = await hybrid_rank("tama ar rabar er tafat ki", docs, index, k=1)
        assert ranked.recovered and ranked.ids == ["supported"]
        assert HybridRetriever(index).supported(ranked)
        assert embedder.calls == 1

    asyncio.run(run())


def test_conflicting_quantities_are_refused_without_conflating_units_or_context():
    assert conflicting_quantities(["দৈর্ঘ্য ১২ মিটার।", "দৈর্ঘ্য ১৮ মিটার।"])
    assert not conflicting_quantities(["দৈর্ঘ্য ১২ মিটার।", "দৈর্ঘ্য 12 মিটার।"])
    assert not conflicting_quantities(["দৈর্ঘ্য ১২ মিটার।", "প্রস্থ ১৮ মিটার।"])
    assert not conflicting_quantities(["দৈর্ঘ্য ১২ মিটার।", "দৈর্ঘ্য ১২ ফুট।"])


def test_bangla_instrument_question_cannot_join_unrelated_passages():
    async def run():
        index = VectorIndex(HashEmbedder())
        disconnected = [
            Doc("instrument", "কাঁচি দিয়ে কাগজ কাটা যায়।"),
            Doc("outcome", "দূরবীক্ষণ যন্ত্রে নক্ষত্র দেখা যায়।"),
        ]
        question = "কাঁচি দিয়ে নক্ষত্র দেখা যায় কি"
        ranked = await hybrid_rank(question, disconnected, index)
        assert not HybridRetriever(index).supported(ranked)
        supported = await hybrid_rank("কাঁচি দিয়ে কাগজ কাটা যায় কি", disconnected, index)
        assert HybridRetriever(index).supported(supported) and supported.admitted == ("instrument",)

    asyncio.run(run())
