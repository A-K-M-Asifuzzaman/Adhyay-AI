"""Local Qdrant indexing: persistent, resumable, verifiable (free hash embedder, temp storage)."""

import asyncio
import json
from argparse import Namespace

from services.api.retrieval import HashEmbedder
from services.ingestion.index import index, verify


def chunk(i: int, text: str | None = None) -> dict:
    return {
        "id": f"book-p{i}-c0",
        "text": text or f"Paragraph {i} about evaporation and condensation of water.",
        "token": "book",
        "edition": "2026",
        "grade": "6",
        "title": "Test",
        "pdf_page_index": i,
        "printed_page": i,
        "verified_eligible": True,
        "quality_flags": [],
        "tokens": 12,
    }


def write(path, chunks):
    path.write_text("".join(json.dumps(c) + "\n" for c in chunks))


def test_indexing_resumes_and_verifies(tmp_path):
    chunks_file = tmp_path / "chunks.jsonl"
    write(chunks_file, [chunk(i) for i in range(600)])

    def args(**kw):
        return Namespace(
            chunks=chunks_file, qdrant_path=tmp_path / "q", qdrant_url=None, limit=None, **kw
        )

    emb = HashEmbedder()

    first = asyncio.run(index(Namespace(**{**vars(args()), "limit": 300}), emb))
    assert first["added"] == 300 and first["skipped_already_indexed"] == 0
    resumed = asyncio.run(index(args(), emb))  # an interrupted job picks up where it stopped
    assert resumed["added"] == 300 and resumed["skipped_already_indexed"] == 300
    again = asyncio.run(index(args(), emb))
    assert again["added"] == 0 and again["skipped_already_indexed"] == 600

    ok = verify(args(), emb.model, emb.dim)
    assert ok["ok"] and ok["points"] == 600

    changed = [chunk(i) for i in range(600)]
    changed[7] = chunk(7, "Edited after indexing.")
    write(chunks_file, changed)
    bad = verify(args(), emb.model, emb.dim)
    assert not bad["ok"] and bad["missing"] == 1 and bad["orphans"] == 1
    assert bad["examples"]["missing"] == ["book-p7-c0"]


def args_for(tmp_path, chunks_file, **kw):
    return Namespace(
        chunks=chunks_file, qdrant_path=tmp_path / "q", qdrant_url=None, limit=None, **kw
    )


def test_a_quality_change_rewrites_the_payload_without_re_embedding(tmp_path):
    chunks_file = tmp_path / "chunks.jsonl"
    write(chunks_file, [chunk(i) for i in range(20)])
    emb = HashEmbedder()
    asyncio.run(index(args_for(tmp_path, chunks_file), emb))
    regated = [chunk(i) for i in range(20)]
    regated[3] |= {"verified_eligible": False, "quality_flags": ["numeric_unreviewed"]}
    write(chunks_file, regated)
    assert not verify(args_for(tmp_path, chunks_file), emb.model, emb.dim)["ok"]
    again = asyncio.run(index(args_for(tmp_path, chunks_file), emb))
    assert again["added"] == 0 and again["payload_updated"] == 1
    assert verify(args_for(tmp_path, chunks_file), emb.model, emb.dim)["ok"]


def test_prune_removes_points_of_edited_chunks_and_duplicates_stop_the_run(tmp_path):
    import pytest

    chunks_file = tmp_path / "chunks.jsonl"
    write(chunks_file, [chunk(i) for i in range(10)])
    emb = HashEmbedder()
    asyncio.run(index(args_for(tmp_path, chunks_file), emb))
    write(chunks_file, [chunk(i) for i in range(9)] + [chunk(9, "Edited.")])
    run = asyncio.run(index(args_for(tmp_path, chunks_file, prune=True), emb))
    assert run["added"] == 1 and run["pruned"] == 1
    assert verify(args_for(tmp_path, chunks_file), emb.model, emb.dim)["ok"]
    write(chunks_file, [chunk(1), chunk(1)])
    with pytest.raises(ValueError, match="duplicate chunk id"):
        asyncio.run(index(args_for(tmp_path, chunks_file), emb))


def test_only_authorised_books_reach_an_external_embedder(tmp_path, monkeypatch):
    import pytest

    from services.ingestion import index as indexer

    class External(HashEmbedder):
        external = True
        sent: list[str] = []

        async def embed(self, texts):
            External.sent += texts
            return await super().embed(texts)

    chunks_file = tmp_path / "chunks.jsonl"
    other = [chunk(i) | {"id": f"other-p{i}-c0", "token": "other"} for i in range(5)]
    write(chunks_file, [chunk(i) for i in range(5)] + other)
    with pytest.raises(SystemExit, match="needs --database-url"):
        asyncio.run(index(args_for(tmp_path, chunks_file), External()))
    assert External.sent == []
    asked = []
    monkeypatch.setattr(
        indexer, "authorized_tokens", lambda url, use, files: asked.append(use) or {("book", None)}
    )
    run = asyncio.run(index(args_for(tmp_path, chunks_file, database_url="db"), External()))
    # Checked when the run starts and again before the batch is sent.
    assert set(asked) == {"third_party_ai"} and len(asked) == 2
    assert run["excluded_unauthorized"] == 5
    assert len(External.sent) == 5 and not any("other" in t for t in External.sent)
