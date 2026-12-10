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
    rule_contradicts,
)
from services.api.reader import evidence
from services.api.retrieval import HashEmbedder
from services.api.seed_demo import CHAPTER, REVISION
from services.api.sources import RevisionRow

from test_slice import client, connection, create_session, create_turn, edit, engine, events  # noqa: F401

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
        # R-01: "why can X ..." presupposes "X can ..."; only a rule-level "cannot" blocks it.
        ("Why can steam fill the space?", "steam can fill the space"),
        ("বাষ্প জায়গা ভরে ফেলতে পারে কেন?", None),
        ("What is evaporation?", None),
    ],
)
def test_explicit_premises_in_english_and_bangla(question, premise):
    assert explicit_premise(question) == premise


def test_admissibility_blocks_borrowed_numbers_and_units_and_rules_flag_premises():
    page = "When the switch is closed the bulb lights. When the switch is open no current flows."
    assert admissible("What happens when the switch is closed?", page)
    assert not admissible("What happens to 40 bulbs?", page)
    assert not admissible("How many litres flow?", page)
    bn = "সুইচ খোলা থাকলে পথটি ভেঙে যায় এবং বিদ্যুৎ প্রবাহিত হয় না।"
    assert rule_contradicts(bn, "সুইচ খোলা থাকলে বিদ্যুৎ প্রবাহিত হয় কেন?")
    assert not rule_contradicts(bn, "সুইচ খোলা থাকলে কী হয়?")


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


class FixedEntailment:
    def __init__(self, contradiction):
        self.contradiction, self.calls = contradiction, []

    async def judge(self, passage, statement):
        from services.api.entailment import Judgement

        self.calls.append(statement)
        return Judgement(1 - self.contradiction, 0.0, self.contradiction)


def test_a_contradicted_premise_becomes_an_evidence_grounded_correction(connection):  # noqa: F811
    async def work(rows):
        nli = FixedEntailment(0.9)
        found = await MultilingualRetriever(
            VersionedIndex(HashEmbedder(64), SPEC),
            Relevance(dense_floor=1),
            FixedReranker("evaporat"),
            nli,
        ).plan("Why does evaporation turn water vapour into ice?", rows)
        assert found.misconception and found.context.evidence and "misconception" in found.stages
        assert nli.calls == ["evaporation turn water vapour into ice"]
        true_premise = await MultilingualRetriever(
            VersionedIndex(HashEmbedder(64), SPEC),
            Relevance(dense_floor=1),
            FixedReranker("evaporat"),
            FixedEntailment(0.1),
        ).plan("Why does evaporation happen?", rows)
        assert true_premise.context.evidence and not true_premise.misconception

    run_in_session(connection, work)


def test_the_tutor_answers_a_false_premise_with_the_correcting_page(client):  # noqa: F811
    client.app.state.retriever = MultilingualRetriever(
        VersionedIndex(HashEmbedder(64), SPEC),
        Relevance(dense_floor=1),
        FixedReranker("evaporat"),
        FixedEntailment(0.95),
    )
    session = create_session(client).json()["data"]["id"]
    turn = create_turn(
        client,
        session,
        question="Why does evaporation turn water vapour into ice?",
        key="f02-premise-01",
    )
    assert turn.status_code == 202, turn.text
    answer = events(client, turn.json()["data"]["events_path"])[-1]["data"]
    assert answer["notice"] == "misconception"
    assert answer["citations"] and answer["claims"]
    assert all(c["support_status"] == "excerpt_only" for c in answer["claims"])


def test_only_a_stated_clause_is_a_premise():
    from services.api.multilingual_rag import PARTS, explicit_premise

    assert explicit_premise("Why does clay soil drain water so quickly?") == (
        "clay soil drain water so quickly"
    )
    # Still asking something, or saying nothing checkable: no premise to correct.
    assert explicit_premise("আকাশের উঁচুতে জলীয় বাষ্পের কী হয় এবং কেন?") is None
    assert explicit_premise("What happens to water vapour high in the sky, and why?") is None
    assert explicit_premise("how does it help") is None
    # ", and why?" closes the clause; ", and how does it help?" is a second question.
    assert len(PARTS.split("Which soil holds water for a long time, and why")) == 1
    assert len(PARTS.split("Which machine changes force, and how does it help")) == 2


def test_waiting_requests_are_scored_together_and_each_gets_its_own_scores(tmp_path):
    """N-01B: requests arriving while the model is busy share the next pass (up to the cap);
    every caller still gets exactly its own passages' scores, in order."""
    import asyncio
    import threading

    from services.api.cross_encoder import LocalCrossEncoder

    snap = tmp_path / ("a" * 40)
    snap.mkdir()
    (snap / "model.safetensors").write_bytes(b"x")
    enc = LocalCrossEncoder(snap)
    passes, gate = [], threading.Event()

    def run_pairs(queries, passages):
        passes.append(len(passages))
        if len(passes) == 1:
            gate.wait(5)  # hold the first pass so the others queue behind it
        return [float(len(q) * 100 + len(p)) for q, p in zip(queries, passages)]

    enc._run_pairs = run_pairs

    async def main():
        first = asyncio.create_task(enc.score("q", ["a"]))
        await asyncio.sleep(0.05)
        rest = [
            asyncio.create_task(enc.score("q" * n, [f"b{i}" for i in range(6)]))
            for n in (2, 3, 4, 5, 6)
        ]
        doomed = asyncio.create_task(enc.score("x", ["ccc"]))
        await asyncio.sleep(0.05)
        doomed.cancel()
        gate.set()
        return await first, await asyncio.gather(*rest), doomed

    first, rest, doomed = asyncio.run(main())
    assert first == [101.0]
    assert [r[0] for r in rest] == [202.0, 302.0, 402.0, 502.0, 602.0] and all(
        len(r) == 6 for r in rest
    )
    # 1 alone, then the 5 waiting requests (30 pairs, under the cap of 48) together; the
    # caller cancelled while queued (an abandoned request) is dropped and never scored.
    assert passes == [1, 30]
    assert doomed.cancelled()


def test_a_failed_pass_fails_only_its_callers(tmp_path):
    import asyncio

    from services.api.cross_encoder import LocalCrossEncoder

    snap = tmp_path / ("b" * 40)
    snap.mkdir()
    (snap / "model.safetensors").write_bytes(b"x")
    enc = LocalCrossEncoder(snap)
    calls = []

    def run_pairs(queries, passages):
        calls.append(1)
        if len(calls) == 1:
            raise RuntimeError("device error")
        return [0.5] * len(passages)

    enc._run_pairs = run_pairs

    async def main():
        try:
            await enc.score("q", ["a"])
        except RuntimeError:
            pass
        else:
            raise AssertionError("the failure was not reported")
        return await enc.score("q", ["a", "b"])

    assert asyncio.run(main()) == [0.5, 0.5]


def test_identical_pairs_are_scored_once_and_shared(tmp_path):
    """R-02: a class asking the same question at once shares one score per (question,
    passage) pair, in flight and afterwards; a failed pass is never kept."""
    import asyncio

    from services.api.cross_encoder import LocalCrossEncoder

    snap = tmp_path / ("b" * 40)
    snap.mkdir()
    (snap / "model.safetensors").write_bytes(b"x")
    enc = LocalCrossEncoder(snap)
    scored, fail = [], [False]

    def run_pairs(queries, passages):
        if fail[0]:
            raise RuntimeError("model failed")
        scored.extend(zip(queries, passages))
        return [float(len(p)) for p in passages]

    enc._run_pairs = run_pairs

    async def main():
        same = await asyncio.gather(*(enc.score("why", ["aa", "bbb"]) for _ in range(20)))
        again = await enc.score("why", ["bbb", "aa", "cccc"])
        fail[0] = True
        try:
            await enc.score("other", ["dd"])
        except RuntimeError:
            pass
        fail[0] = False
        retried = await enc.score("other", ["dd"])
        return same, again, retried

    same, again, retried = asyncio.run(main())
    assert all(s == [2.0, 3.0] for s in same) and again == [3.0, 2.0, 4.0] and retried == [2.0]
    assert scored == [("why", "aa"), ("why", "bbb"), ("why", "cccc"), ("other", "dd")]


@pytest.mark.parametrize("cap", [0, 1, 2])
def test_score_reuse_at_capacity_never_loses_a_requests_own_pairs(tmp_path, cap):
    """A full cache evicts its oldest pairs, which may be this request's own cached pairs:
    the request still gets every score (and with cap 0 nothing is reused)."""
    import asyncio

    from services.api.cross_encoder import LocalCrossEncoder

    snap = tmp_path / ("c" * 40)
    snap.mkdir()
    (snap / "model.safetensors").write_bytes(b"x")
    enc = LocalCrossEncoder(snap)
    enc.cache_pairs = cap
    enc._run_pairs = lambda queries, passages: [float(len(p)) for p in passages]

    async def main():
        first = await enc.score("q", ["aa", "bbb"])
        second = await enc.score("q", ["aa", "cccc", "bbb"])
        return first, second

    assert asyncio.run(main()) == ([2.0, 3.0], [2.0, 4.0, 3.0])
    assert len(enc._known) <= cap
