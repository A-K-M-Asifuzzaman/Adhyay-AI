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
