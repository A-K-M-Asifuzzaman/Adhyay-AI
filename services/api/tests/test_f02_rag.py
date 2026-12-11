"""F-02 offline tests. All models are deterministic fixtures."""

import asyncio
import json

import pytest
from qdrant_client import QdrantClient

from services.api import rights
from services.api.multilingual_index import EmbeddingSpec, SourceDocument, VersionedIndex
from services.api.multilingual_rag import (
    MultilingualRetriever,
    Relevance,
    build_context,
    licensed_documents,
    normalize_query,
    transformed,
)
from services.api.reader import evidence
from services.api.retrieval import Doc, HashEmbedder, rrf
from services.api.responses import ApiError
from services.api.seed_demo import CHAPTER, REVISION
from services.api.sources import RevisionRow
from services.api.turn_admission import TurnAdmission

from test_rights_conditions import current
from test_slice import client, connection, create_session, create_turn, edit, engine, events  # noqa: F401

SPEC = EmbeddingSpec("hash-v1", "fixture-1", 64, "fixture")


def new_retriever():
    return MultilingualRetriever(VersionedIndex(HashEmbedder(64), SPEC), Relevance(dense_floor=1))


def test_nfc_digits_and_banglish_query_rewrite_keep_original_intent():
    assert normalize_query("  পৃষ্ঠা  ১০  অনুশীলন ٢  এবং ۴ ") == "পৃষ্ঠা 10 অনুশীলন 2 এবং 4"
    assert normalize_query("H₂O কি") == "H₂O কি"
    assert transformed("chander alo ki", {"চাঁদের", "আলো"}) == "চাঁদের alo ki"
    assert transformed("akash keno nil", {"নদী"}) == "akash keno nil"


def test_rank_fusion_is_stable_and_rewards_agreement():
    assert rrf([["a", "b"], ["c", "b"]]) == ["b", "a", "c"]


def test_persistent_vectors_are_versioned_and_search_is_metadata_scoped(tmp_path):
    async def run():
        first = SourceDocument(
            Doc("a", "water", "source-a"), {"page_id": "p1", "chapter_id": "ch1"}
        )
        second = SourceDocument(
            Doc("b", "water", "source-b"), {"page_id": "p2", "chapter_id": "ch2"}
        )
        qdrant = QdrantClient(path=str(tmp_path))
        index = VersionedIndex(HashEmbedder(64), SPEC, qdrant)
        await index.ensure([first, second])
        qdrant.close()
        qdrant = QdrantClient(path=str(tmp_path))
        index = VersionedIndex(HashEmbedder(64), SPEC, qdrant)
        assert [key for key, _ in await index.search("water", [second], 4)] == ["b"]
        new_spec = EmbeddingSpec("hash-v1", "fixture-2", 16, "different preprocessing")
        next_index = VersionedIndex(HashEmbedder(16), new_spec, qdrant)
        await next_index.ensure([second])
        assert qdrant.count(index.collection).count == 2
        assert qdrant.count(next_index.collection).count == 1
        with pytest.raises(ValueError, match="shape"):
            await VersionedIndex(HashEmbedder(8), SPEC, qdrant).search("water", [second], 1)
        changed_page = SourceDocument(second.doc, {"page_id": "different", "chapter_id": "ch2"})
        assert await index.search("water", [changed_page], 1) == []
        qdrant.close()

    asyncio.run(run())


def test_out_of_scope_and_context_bounds(connection):  # noqa: F811
    async def run():
        retriever = new_retriever()
        with edit(connection) as db:
            r = db.get(RevisionRow, REVISION)
            records = evidence(db, r, [CHAPTER])
            answer = await retriever.plan("What does evaporation do?", records)
            assert answer.context.evidence and answer.context.excerpts
            c = answer.context.excerpts[0]
            raw = json.loads(answer.context.wire_json)
            assert raw["source_data"][0]["locator"]["source_page_id"] == c.source_page_id
            assert len(answer.context.wire_json.encode()) == answer.context.bytes_used
            assert answer.context.question == "What does evaporation do?"
            duplicate = build_context("original", [answer.context.evidence[0]] * 5)
            assert len(duplicate.excerpts) == 1
            limited = build_context("original", records, max_bytes=130)
            assert limited.bytes_used <= 130 and not limited.excerpts
            assert build_context("ক" * 1000, records, max_bytes=130).bytes_used == 0
            unrelated = await retriever.plan("Why is the sky blue?", records)
            assert not unrelated.context.evidence and unrelated.attempts <= 2
            multi = await retriever.plan(
                "What does evaporation do? How many moons does Mars have?", records
            )
            # R-01: the covered part is answered, the uncovered one named, never invented.
            assert multi.context.evidence and multi.attempts <= 4
            assert multi.unsupported == ("How many moons does Mars have",)
            await retriever.plan("What does evaporation do?", records)
            rights.revoke(db, current(db, r.id, "local_processing").id, "qa", "withdrawn")
            with pytest.raises(ValueError, match="not authorized"):
                licensed_documents(records)

    asyncio.run(run())


def test_follow_up_is_linked_to_prior_authorized_page_and_same_session(client):  # noqa: F811
    client.app.state.retriever = new_retriever()
    session = create_session(client).json()["data"]["id"]
    first = create_turn(client, session)
    assert first.status_code == 202
    prior = first.json()["data"]
    original = events(client, prior["events_path"])[-1]["data"]
    assert original["citations"]
    next_args = dict(question="Explain this", key="f02-followup", follow_up_to=prior["id"])
    follow = create_turn(client, session, **next_args)
    assert follow.status_code == 202
    result = events(client, follow.json()["data"]["events_path"])[-1]["data"]
    assert result["citations"]
    assert {c["source_page_id"] for c in result["citations"]} <= {
        c["source_page_id"] for c in original["citations"]
    }
    assert create_turn(client, session, **next_args).json() == follow.json()
    other = create_session(client, user="b").json()["data"]["id"]
    assert create_turn(client, other, user="b", **next_args).status_code == 404
    separate = create_session(client, key="f02-separate").json()["data"]["id"]
    assert create_turn(client, separate, **next_args).status_code == 404


def test_admission_rejects_overflow_and_recovers_cancellations():
    async def run():
        gate = TurnAdmission(active=1, queued=1, wait_seconds=1)

        async def pending():
            async with gate.slot():
                pytest.fail("Cancelled wait must not reach the tutor")

        async with gate.slot():
            waiting = asyncio.create_task(pending())
            await asyncio.sleep(0)
            with pytest.raises(ApiError, match="busy"):
                async with gate.slot():
                    pytest.fail("Queue overflow")
            waiting.cancel()
            with pytest.raises(asyncio.CancelledError):
                await waiting
        assert gate.pending == 0
        async with gate.slot() as wait:
            assert wait >= 0

    asyncio.run(run())
