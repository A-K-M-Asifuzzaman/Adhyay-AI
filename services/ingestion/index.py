"""Index chunks into a persistent local Qdrant: resumable, with integrity checks.

    python -m services.ingestion.index --chunks FILE --qdrant-path DIR [--embedder hash] [--limit N]
    python -m services.ingestion.index --chunks FILE --qdrant-path DIR --verify
    python -m services.ingestion.index --chunks FILE --estimate --embedder openai

Qdrant runs embedded with on-disk storage (--qdrant-path); --qdrant-url targets a server
instead. Point IDs come from chunk ID + text hash, so a re-run skips everything already
stored and an interrupted run resumes where it stopped; a changed chunk gets a new point.
`--verify` checks that every chunk is present exactly once with its current text hash and
the right vector size, and that no orphan points remain.

Paid embedding (--embedder openai) needs --ledger-url and --cap-usd and goes through the same
fail-closed spend ledger as the app. Phase B (full-corpus paid indexing) is not approved.
"""

import argparse
import asyncio
import hashlib
import json
import time
from decimal import Decimal
from pathlib import Path

from services.api.openai_tutor import cost
from services.api.retrieval import Doc, HashEmbedder, point_id

BATCH = 256


def load_chunks(path: Path, limit: int | None = None) -> list[dict]:
    out = []
    with path.open() as f:
        for line in f:
            out.append(json.loads(line))
            if limit and len(out) >= limit:
                break
    return out


def text_hash(text: str) -> str:
    return hashlib.sha256(text.encode()).hexdigest()


def client_for(a):
    from qdrant_client import QdrantClient

    return QdrantClient(url=a.qdrant_url) if a.qdrant_url else QdrantClient(path=str(a.qdrant_path))


def collection_name(chunks_file: Path, model: str) -> str:
    return f"{chunks_file.stem}-{model}".lower().replace(".", "-")


def payload(c: dict) -> dict:
    return {
        "chunk_id": c["id"],
        "text_sha256": text_hash(c["text"]),
        "token": c["token"],
        "edition": c["edition"],
        "grade": c["grade"],
        "title": c["title"],
        "pdf_page_index": c["pdf_page_index"],
        "printed_page": c["printed_page"],
        "verified_eligible": c["verified_eligible"],
        "quality_flags": c["quality_flags"],
    }


async def index(a, embedder) -> dict:
    from qdrant_client import models

    chunks = load_chunks(a.chunks, a.limit)
    client = client_for(a)
    name = collection_name(a.chunks, embedder.model)
    added = skipped = 0
    started = time.monotonic()
    for i in range(0, len(chunks), BATCH):
        batch = chunks[i : i + BATCH]
        ids = [point_id(Doc(c["id"], c["text"])) for c in batch]
        have = set()
        if client.collection_exists(name):
            have = {str(p.id) for p in client.retrieve(name, ids, with_payload=False)}
        todo = [(pid, c) for pid, c in zip(ids, batch) if pid not in have]
        skipped += len(batch) - len(todo)
        if not todo:
            continue
        vectors = await embedder.embed([c["text"] for _, c in todo])
        if not client.collection_exists(name):
            client.create_collection(
                name,
                vectors_config=models.VectorParams(
                    size=len(vectors[0]), distance=models.Distance.COSINE
                ),
            )
        client.upsert(
            name,
            [
                models.PointStruct(id=pid, vector=v, payload=payload(c))
                for (pid, c), v in zip(todo, vectors)
            ],
        )
        added += len(todo)
    client.close()
    return {
        "collection": name,
        "chunks": len(chunks),
        "added": added,
        "skipped_already_indexed": skipped,
        "seconds": round(time.monotonic() - started, 1),
    }


def verify(a, model: str, dim: int) -> dict:
    chunks = load_chunks(a.chunks, a.limit)
    expected = {point_id(Doc(c["id"], c["text"])): c for c in chunks}
    client = client_for(a)
    name = collection_name(a.chunks, model)
    if not client.collection_exists(name):
        client.close()
        return {"collection": name, "ok": False, "error": "collection missing"}
    seen, stale, orphans, dims_bad, offset = set(), [], [], 0, None
    while True:
        points, offset = client.scroll(
            name, limit=1024, offset=offset, with_payload=True, with_vectors=True
        )
        for p in points:
            pid = str(p.id)
            c = expected.get(pid)
            if c is None:
                orphans.append(p.payload.get("chunk_id"))
                continue
            if (
                p.payload.get("text_sha256") != text_hash(c["text"])
                or p.payload.get("chunk_id") != c["id"]
            ):
                stale.append(c["id"])
            if len(p.vector) != dim:
                dims_bad += 1
            seen.add(pid)
        if offset is None:
            break
    count = client.count(name, exact=True).count
    client.close()
    missing = [expected[pid]["id"] for pid in expected.keys() - seen]
    result = {
        "collection": name,
        "chunks": len(chunks),
        "points": count,
        "missing": len(missing),
        "stale": len(stale),
        "orphans": len(orphans),
        "wrong_dimension": dims_bad,
        "examples": {"missing": missing[:3], "stale": stale[:3], "orphans": orphans[:3]},
    }
    result["ok"] = not (missing or stale or orphans or dims_bad) and count == len(chunks)
    return result


def estimate(a) -> dict:
    chunks = load_chunks(a.chunks, a.limit)
    tokens = sum(c["tokens"] for c in chunks)
    return {
        "chunks": len(chunks),
        "tokens_cl100k": tokens,
        **{
            f"cost_usd_{m}": str(cost(m, tokens, 0))
            for m in ("text-embedding-3-small", "text-embedding-3-large")
        },
    }


def main(argv=None) -> None:
    p = argparse.ArgumentParser(prog="services.ingestion.index")
    p.add_argument("--chunks", type=Path, required=True)
    p.add_argument("--qdrant-path", type=Path)
    p.add_argument("--qdrant-url")
    p.add_argument("--embedder", choices=["hash", "openai"], default="hash")
    p.add_argument("--model", default="text-embedding-3-small")
    p.add_argument("--limit", type=int)
    p.add_argument("--verify", action="store_true")
    p.add_argument("--estimate", action="store_true")
    p.add_argument("--ledger-url")
    p.add_argument("--cap-usd", type=Decimal)
    a = p.parse_args(argv)
    if a.estimate:
        print(json.dumps(estimate(a), indent=1))
        return
    if not (a.qdrant_path or a.qdrant_url):
        raise SystemExit("need --qdrant-path or --qdrant-url")
    if a.embedder == "hash":
        embedder, dim = HashEmbedder(), HashEmbedder().dim
    else:
        if not a.ledger_url or not a.cap_usd or a.cap_usd <= 0:
            raise SystemExit("paid indexing needs --ledger-url and a positive --cap-usd")
        from services.api.db import make_sessions
        from services.api.openai_tutor import Budget
        from services.api.retrieval import OpenAIEmbedder
        from services.ingestion.phase_a import load_key

        key = load_key(Path(__file__).parents[2] / ".env")
        embedder = OpenAIEmbedder(key, a.model, Budget(make_sessions(a.ledger_url), a.cap_usd))
        dim = {"text-embedding-3-small": 1536, "text-embedding-3-large": 3072}[a.model]
    if a.verify:
        result = verify(a, embedder.model, dim)
    else:
        result = asyncio.run(index(a, embedder))
    print(json.dumps(result, indent=1))
    if a.verify and not result["ok"]:
        raise SystemExit(1)


if __name__ == "__main__":
    main()
