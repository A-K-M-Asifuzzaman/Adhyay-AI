"""N-01 shared corpus index: resumable hybrid indexing and fail-closed serving filters.
Generated fixture text and a deterministic stand-in embedder; no model, no NCTB content."""

import asyncio
import hashlib
import json
import math
from argparse import Namespace

import pytest
from qdrant_client import QdrantClient

from services.api.multilingual_index import EmbeddingSpec
from services.ingestion import corpus_index as ci

SPEC = EmbeddingSpec("Qwen/Qwen3-Embedding-0.6B", "f" * 40, 8, "last-token-512-edu-v1")


class Fake:
    model, spec = SPEC.model, SPEC

    def __init__(self):
        self.texts = []

    def vec(self, text):
        raw = [b - 127.5 for b in hashlib.sha256(text.encode()).digest()[:8]]
        n = math.sqrt(sum(x * x for x in raw))
        return [x / n for x in raw]

    async def embed(self, texts):
        self.texts += texts
        return [self.vec(t) for t in texts]

    async def embed_queries(self, texts):
        return [self.vec(t) for t in texts]


def chunk(book, i, text, **kw):
    return {"id": f"{book}-p{i}-c0", "text": text, "token": book, "edition": "fixture",
            "grade": "6", "title": book, "pdf_page_index": i, "printed_page": i,
            "verified_eligible": True, "quality_flags": [], "tokens": 9,
            "source_sha256": book[0] * 64, "subject_family": "science"} | kw  # fmt: skip


def args(tmp_path, chunks):
    f = tmp_path / "chunks.jsonl"
    f.write_text("".join(json.dumps(c, ensure_ascii=False) + "\n" for c in chunks))
    return Namespace(chunks=f, qdrant_path=None, limit=None, database_url=None)


CHUNKS = [chunk("alpha", i, f"Water evaporates and condenses, page {i}.") for i in range(150)] + [
    chunk("beta", 0, "Condensation turns water vapour into droplets."),
    chunk("beta", 1, "Water evaporates and condenses, page 3."),  # same text as alpha p3
    chunk("gamma", 0, "পানি বাষ্প হয়ে মেঘ হয়।", grade="7", subject_family="science"),
]


def test_indexes_resumes_dedups_and_verifies(tmp_path):
    client, emb, a = QdrantClient(":memory:"), Fake(), args(tmp_path, CHUNKS)
    first = asyncio.run(ci.index(a, emb, client))
    assert first["added"] == first["points"] == len(CHUNKS)
    assert len(emb.texts) == len(CHUNKS) - 1  # the repeated text was embedded once
    assert first["duplicate_text_reused"] == 1
    again = asyncio.run(ci.index(a, Fake(), client))  # an interrupted or repeated run
    assert again["added"] == 0 and again["skipped_already_indexed"] == len(CHUNKS)
    assert ci.verify(a, SPEC, client)["ok"]


def test_serving_never_returns_a_file_outside_the_permitted_set(tmp_path):
    client, emb = QdrantClient(":memory:"), Fake()
    asyncio.run(ci.index(args(tmp_path, CHUNKS), emb, client))
    q = "Condensation turns water vapour into droplets."
    vector = emb.vec(q)
    assert ci.search(client, vector, q, SPEC, set()) == []  # nothing permitted: no query
    hits = ci.search(client, vector, q, SPEC, {"a" * 64})
    assert hits and {h[2]["token"] for h in hits} == {"alpha"}  # beta has the exact text
    top = ci.search(client, vector, q, SPEC, {"a" * 64, "b" * 64}, limit=1)
    assert top[0][0] == "beta-p0-c0"  # BM25 + dense fusion finds it once permitted
    assert {h[2]["token"] for h in ci.search(client, vector, q, SPEC, {"g" * 64, "a" * 64},
                                             grade="7")} == {"gamma"}  # fmt: skip


def test_identity_vectors_and_official_chunks_are_checked(tmp_path):
    from qdrant_client import models

    client = QdrantClient(":memory:")
    client.create_collection(  # same name, built under another identity
        ci.collection_for(SPEC),
        vectors_config={"dense": models.VectorParams(size=8, distance=models.Distance.COSINE)},
        metadata={"schema": 1, "embedding": {"model": "other"}, "bm25": {"avgdl": 1}},
    )
    with pytest.raises(ValueError, match="identity"):
        ci.open_collection(client, SPEC, 5.0)
    with pytest.raises(ValueError, match="unit-normalised"):
        ci.validate([[1.0] * 8], 1, 8)
    with pytest.raises(ValueError, match="dimension"):
        ci.validate([[1.0]], 1, 8)
    nctb = [chunk("delta", 0, "x", egov_url="https://example.invalid/official")]
    with pytest.raises(SystemExit, match="local-processing right"):
        asyncio.run(ci.index(args(tmp_path, nctb), Fake(), QdrantClient(":memory:")))


def test_the_app_reuses_shared_vectors_and_embeds_only_the_rest(tmp_path):
    from services.api.corpus_retrieval import SharedCorpusIndex
    from services.api.multilingual_index import SourceDocument, VersionedIndex
    from services.api.retrieval import Doc

    client, emb = QdrantClient(":memory:"), Fake()
    asyncio.run(ci.index(args(tmp_path, CHUNKS[:3]), emb, client))
    emb.texts.clear()
    stored = [SourceDocument(Doc(c["id"], c["text"]), {}) for c in CHUNKS[:3]]
    demo = SourceDocument(Doc("demo-p1-b0", "Rain falls from clouds."), {}, shared_corpus=False)
    index = SharedCorpusIndex(client, SPEC, VersionedIndex(emb, SPEC))
    asyncio.run(index.ensure([*stored, demo]))
    assert emb.texts == ["Rain falls from clouds."]  # stored passages are not embedded again
    hits = asyncio.run(index.search("Water evaporates and condenses, page 1.", [*stored, demo], 3))
    assert hits[0][0] == "alpha-p1-c0" and {h[0] for h in hits} <= {
        d.doc.id for d in [*stored, demo]
    }
    # Changed text is another point: it is embedded, never matched to the stale vector.
    edited = SourceDocument(Doc("alpha-p1-c0", "Edited text."), {})
    asyncio.run(index.ensure([edited]))
    assert emb.texts[-1] == "Edited text."

    standalone = SharedCorpusIndex(None, SPEC, VersionedIndex(emb, SPEC))
    asyncio.run(standalone.ensure([demo]))
    assert asyncio.run(standalone.search("Rain falls from clouds.", [demo], 1))[0][0] == demo.doc.id


def test_corpus_retrieval_uses_only_the_permitted_files(tmp_path):
    from services.api.corpus_retrieval import CorpusRetriever, vocabulary

    client, emb = QdrantClient(":memory:"), Fake()
    asyncio.run(ci.index(args(tmp_path, CHUNKS), emb, client))
    text = {c["id"]: c["text"] for c in CHUNKS}
    r = CorpusRetriever(
        client, emb, lambda ids: {i: text[i] for i in ids}, vocabulary(text.values())
    )
    q = "Condensation turns water vapour into droplets"
    assert asyncio.run(r.plan(q, set())).ranked == ()  # nothing permitted: nothing searched
    beta = asyncio.run(r.plan(q, {"b" * 64}))
    assert beta.ranked and all(c.startswith("beta") for c in beta.ranked)
    alpha = asyncio.run(r.plan(q, {"a" * 64}))
    assert alpha.ranked and not any(c.startswith("beta") for c in alpha.ranked)


def test_a_retry_never_rescores_a_passage_for_the_same_question():
    from services.api.corpus_retrieval import _Scores

    class Counting:
        def __init__(self):
            self.seen = []

        async def score(self, query, passages):
            self.seen += [(query, p) for p in passages]
            return [len(p) / 100 for p in passages]

    inner = Counting()
    s = _Scores(inner)
    assert asyncio.run(s.score("q", ["aa", "bbb"])) == [0.02, 0.03]
    assert asyncio.run(s.score("q", ["bbb", "c", "aa"])) == [0.03, 0.01, 0.02]
    assert asyncio.run(s.score("other", ["aa"])) == [0.02]
    assert inner.seen == [("q", "aa"), ("q", "bbb"), ("q", "c"), ("other", "aa")]


def test_verify_tolerates_server_float_rounding():
    from services.ingestion.corpus_index import _same

    assert _same({"c": 0.957, "t": "x"}, {"c": 0.9570000000000001, "t": "x"})
    assert not _same({"c": 0.95, "t": "x"}, {"c": 0.957, "t": "x"})
    assert not _same({"c": 0.957}, {"c": 0.957, "t": "x"})
    assert not _same({"c": None}, {"c": 0.957})


def _mixed(tmp_path, stored=3, plain=2):
    """A shared index holding `stored` passages, plus `plain` ones only the fallback has."""
    from services.api.corpus_retrieval import SharedCorpusIndex
    from services.api.multilingual_index import SourceDocument, VersionedIndex
    from services.api.retrieval import Doc

    client, emb = QdrantClient(":memory:"), Fake()
    asyncio.run(ci.index(args(tmp_path, CHUNKS[:3]), emb, client))
    docs = [SourceDocument(Doc(c["id"], c["text"]), {}) for c in CHUNKS[:stored]] + [
        SourceDocument(
            Doc(f"demo-{i}", f"Rain falls from cloud {i}."), {}, shared_corpus=i % 2 == 0
        )
        for i in range(plain)
    ]
    index = SharedCorpusIndex(client, SPEC, VersionedIndex(emb, SPEC))
    asyncio.run(index.ensure(docs))
    emb.queries = []
    inner = emb.embed_queries

    async def counted(texts):
        emb.queries += texts
        return await inner(texts)

    emb.embed_queries = counted
    return index, emb, docs


@pytest.mark.parametrize(
    "stored,plain", [(3, 2), (3, 0), (0, 2)], ids=["mixed", "all-shared", "all-fallback"]
)
def test_one_question_embedding_and_the_exact_cosine_ranking(tmp_path, stored, plain):
    index, emb, docs = _mixed(tmp_path, stored, plain)
    question = "Water evaporates and condenses, page 1."
    hits = asyncio.run(index.search(question, docs, 4))
    assert emb.queries == [question]  # once, however many indexes are searched
    q = emb.vec(question)
    exact = {d.doc.id: sum(a * b for a, b in zip(q, emb.vec(d.doc.text))) for d in docs}
    want = sorted(exact.items(), key=lambda h: -h[1])[:4]
    assert [h[0] for h in hits] == [w[0] for w in want]
    assert [h[1] for h in hits] == pytest.approx([w[1] for w in want], abs=1e-5)


def test_no_documents_means_no_question_embedding(tmp_path):
    index, emb, _ = _mixed(tmp_path)
    assert asyncio.run(index.search("q", [], 4)) == []
    assert asyncio.run(index.fallback.search("q", [], 4, vector=[0.1] * 8)) == []
    assert emb.queries == []


@pytest.mark.parametrize("vector", [[0.1] * 7, [0.1] * 9, [], [math.nan] + [0.1] * 7])
def test_a_supplied_vector_is_validated(tmp_path, vector):
    index, emb, docs = _mixed(tmp_path)
    with pytest.raises(ValueError, match="Embedding shape or value"):
        asyncio.run(index.fallback.search("q", docs[3:], 4, vector=vector))
    assert emb.queries == []


def test_indexes_with_different_embedding_identities_are_never_combined():
    from dataclasses import replace

    from services.api.corpus_retrieval import SharedCorpusIndex
    from services.api.multilingual_index import VersionedIndex

    for other in (replace(SPEC, revision="e" * 40), replace(SPEC, input_policy="other")):
        with pytest.raises(ValueError, match="same embedding identity"):
            SharedCorpusIndex(None, other, VersionedIndex(Fake(), SPEC))
