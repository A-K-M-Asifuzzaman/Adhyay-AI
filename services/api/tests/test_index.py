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
