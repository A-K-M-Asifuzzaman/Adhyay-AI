"""N-01 shared corpus index: one Qdrant collection for every learner, holding dense Qwen3
vectors and sparse BM25 terms per chunk, fused by RRF, filtered at query time to the exact
book files the request may use *now*.

    python -m services.ingestion.corpus_index --chunks FILE --qdrant-path DIR --model-path QWEN
        [--database-url URL] [--device mps] [--limit N] [--verify]

Indexing (rights): chunks carrying an official NCTB link are indexed only with --database-url,
and only for files with a current `local_processing` grant (index.select_chunks). Generated
fixture chunks need no grant. Nothing leaves the machine: the embedder is the pinned local
snapshot and anything external is refused.

Serving (rights): `search` takes the set of SHA-256s currently permitted and filters on it
inside Qdrant; an empty set returns nothing without querying. A book revoked after indexing is
therefore unreachable at once, whatever is stored, and `review.py revoke --qdrant-path` can
delete its points.

Resumable: a point's ID is chunk ID plus text hash (as in index.py), so a re-run skips stored
points; each batch is upserted with wait=True, so the store itself is the checkpoint and an
interrupted run loses at most one batch. Identical texts are embedded once per run. The
collection records the embedding identity (model, snapshot revision, dimensions, input policy)
and the BM25 parameters; a different identity is refused rather than mixed.
"""

import argparse
import asyncio
import collections
import json
import math
import sys
import time
import zlib
from dataclasses import asdict
from pathlib import Path

from services.api.retrieval import Doc, point_id, tokens, with_stems
from services.ingestion.index import payload as base_payload
from services.ingestion.index import select_chunks, text_hash

BATCH = 64
K1, B = 1.5, 0.75
EXTRA = ("subject_family", "versions", "chapter", "section", "ocr_confidence", "source_kind")
RETRIES = 3


def collection_for(spec) -> str:
    return "n01-corpus-" + spec.collection.removeprefix("f02-")


def terms(text: str) -> collections.Counter:
    return collections.Counter(with_stems(tokens(text)))


def term_id(term: str) -> int:
    return zlib.crc32(term.encode())


def doc_sparse(text: str, avgdl: float):
    """BM25 term weights (k1, b); Qdrant multiplies in the IDF (Modifier.IDF)."""
    from qdrant_client import models

    tf = terms(text)
    dl = sum(tf.values())
    weights: dict[int, float] = {}
    for term, n in tf.items():
        w = n * (K1 + 1) / (n + K1 * (1 - B + B * dl / avgdl))
        weights[term_id(term)] = weights.get(term_id(term), 0.0) + w  # crc collisions add
    return models.SparseVector(indices=list(weights), values=list(weights.values()))


def query_sparse(text: str):
    from qdrant_client import models

    ids = sorted({term_id(t) for t in terms(text)})
    return models.SparseVector(indices=ids, values=[1.0] * len(ids))


def payload(c: dict, authorization: str) -> dict:
    return base_payload(c) | {k: c.get(k) for k in EXTRA} | {"authorization": authorization}


def open_collection(client, spec, avgdl: float) -> float:
    """Create the collection, or check an existing one has the same embedding identity.
    Returns the BM25 average length the collection was built with (kept for incremental runs)."""
    from qdrant_client import models

    name = collection_for(spec)
    meta = {"schema": 1, "embedding": asdict(spec)}
    if not client.collection_exists(name):
        client.create_collection(
            name,
            vectors_config={
                "dense": models.VectorParams(size=spec.dimensions, distance=models.Distance.COSINE)
            },
            sparse_vectors_config={"bm25": models.SparseVectorParams(modifier=models.Modifier.IDF)},
            metadata=meta | {"bm25": {"k1": K1, "b": B, "avgdl": avgdl}},
        )
        for field, kind in (
            ("source_sha256", "keyword"),
            ("grade", "keyword"),
            ("subject_family", "keyword"),
            ("token", "keyword"),
        ):
            client.create_payload_index(name, field, kind)  # fmt: skip
    info = client.get_collection(name).config
    stored = info.metadata or {}
    dense = info.params.vectors.get("dense") if isinstance(info.params.vectors, dict) else None
    if (
        {k: stored.get(k) for k in meta} != meta
        or dense is None
        or dense.size != spec.dimensions
        or dense.distance != models.Distance.COSINE
    ):
        raise ValueError(f"{name}: stored index has another embedding identity; rebuild it")
    return float(stored["bm25"]["avgdl"])


def validate(vectors, count: int, dim: int) -> None:
    if len(vectors) != count:
        raise ValueError(f"embedder returned {len(vectors)} vectors for {count} texts")
    for v in vectors:
        if len(v) != dim or not all(math.isfinite(x) for x in v):
            raise ValueError("vector has the wrong dimension or a non-finite value")
        if abs(math.sqrt(sum(x * x for x in v)) - 1) > 1e-3:
            raise ValueError("vector is not unit-normalised")


async def embed_with_retry(embedder, texts, dim: int):
    for attempt in range(RETRIES):
        try:
            vectors = await embedder.embed(texts)
            validate(vectors, len(texts), dim)
            return vectors
        except (RuntimeError, OSError):  # device or I/O hiccup; a bad vector is not retried
            if attempt == RETRIES - 1:
                raise
            await asyncio.sleep(2**attempt)


async def index(a, embedder, client=None) -> dict:
    from qdrant_client import QdrantClient, models

    if getattr(embedder, "external", False):
        raise SystemExit("the corpus index uses the local embedder only")
    spec = embedder.spec
    chunks, unauthorized = select_chunks(a, "local")
    authorization = "local_processing_grant" if getattr(a, "database_url", None) else "fixture"
    own = client is None
    client = client or QdrantClient(path=str(a.qdrant_path))
    lengths = [sum(terms(c["text"]).values()) for c in chunks] or [1]
    avgdl = open_collection(client, spec, sum(lengths) / len(lengths))
    name = collection_for(spec)
    seen = collections.Counter(text_hash(c["text"]) for c in chunks)
    repeated: dict[str, list[float]] = {}  # vectors of texts that occur more than once
    added = skipped = reused = relabelled = 0
    started = time.monotonic()
    for i in range(0, len(chunks), BATCH):
        batch = chunks[i : i + BATCH]
        ids = [point_id(Doc(c["id"], c["text"])) for c in batch]
        have = {str(p.id): p.payload for p in client.retrieve(name, ids, with_payload=True)}
        todo = []
        for pid, c in zip(ids, batch):
            if pid not in have:
                todo.append((pid, c))
            elif have[pid] != payload(c, authorization):
                client.overwrite_payload(name, payload(c, authorization), points=[pid])
                relabelled += 1
        skipped += len(batch) - len(todo)
        fresh = list({text_hash(c["text"]): c["text"] for _, c in todo
                      if text_hash(c["text"]) not in repeated}.items())  # fmt: skip
        if fresh:
            vectors = await embed_with_retry(embedder, [t for _, t in fresh], spec.dimensions)
            got = dict(zip((h for h, _ in fresh), vectors))
        else:
            got = {}
        points = []
        for pid, c in todo:
            h = text_hash(c["text"])
            v = repeated.get(h) or got[h]
            reused += h in repeated
            if seen[h] > 1:
                repeated[h] = v
            points.append(models.PointStruct(
                id=pid, payload=payload(c, authorization),
                vector={"dense": v, "bm25": doc_sparse(c["text"], avgdl)},
            ))  # fmt: skip
        if points:
            client.upsert(name, points, wait=True)
            added += len(points)
        done = i + len(batch)
        if done % (BATCH * 16) < BATCH or done == len(chunks):
            rate = added / max(time.monotonic() - started, 1e-9)
            eta = (len(chunks) - done) / rate / 60 if rate else 0
            print(f"{done}/{len(chunks)} added={added} skipped={skipped} "
                  f"{rate:.1f}/s eta={eta:.0f}min", file=sys.stderr, flush=True)  # fmt: skip
    result = {
        "collection": name, "chunks": len(chunks), "excluded_unauthorized": unauthorized,
        "added": added, "skipped_already_indexed": skipped, "duplicate_text_reused": reused,
        "payload_updated": relabelled, "points": client.count(name, exact=True).count,
        "seconds": round(time.monotonic() - started, 1), "embedding": asdict(spec),
        "bm25_avgdl": round(avgdl, 2),
    }  # fmt: skip
    if own:
        client.close()
    return result


def search(client, embedder_vector, question: str, spec, allowed: set[str], *, grade=None,
           subject=None, limit: int = 10, depth: int = 50) -> list[tuple[str, float, dict]]:  # fmt: skip
    """Hybrid search over the files in `allowed` (SHA-256s permitted for this request now).
    `embedder_vector` is the question's dense vector. Fails closed: no permitted file, no
    query; and every hit is re-checked against `allowed` before it is returned."""
    from qdrant_client import models

    if not allowed:
        return []
    must = [models.FieldCondition(key="source_sha256", match=models.MatchAny(any=sorted(allowed)))]
    if grade is not None:
        must.append(models.FieldCondition(key="grade", match=models.MatchValue(value=grade)))
    if subject is not None:
        must.append(
            models.FieldCondition(key="subject_family", match=models.MatchValue(value=subject))
        )
    flt = models.Filter(must=must)
    hits = client.query_points(
        collection_for(spec),
        prefetch=[
            models.Prefetch(query=embedder_vector, using="dense", filter=flt, limit=depth),
            models.Prefetch(query=query_sparse(question), using="bm25", filter=flt, limit=depth),
        ],
        query=models.FusionQuery(fusion=models.Fusion.RRF),
        limit=limit,
        with_payload=True,
    ).points
    return [
        (h.payload["chunk_id"], h.score, h.payload)
        for h in hits
        if h.payload.get("source_sha256") in allowed
    ]


def verify(a, spec, client=None) -> dict:
    """Every selected chunk present once with its current payload and a valid vector."""
    from qdrant_client import QdrantClient

    chunks, _ = select_chunks(a, "local")
    authorization = "local_processing_grant" if getattr(a, "database_url", None) else "fixture"
    expected = {point_id(Doc(c["id"], c["text"])): c for c in chunks}
    own = client is None
    client = client or QdrantClient(path=str(a.qdrant_path))
    name = collection_for(spec)
    seen, stale, orphans, bad, offset = set(), 0, 0, 0, None
    while True:
        pts, offset = client.scroll(name, limit=1024, offset=offset, with_payload=True,
                                    with_vectors=["dense"])  # fmt: skip
        for p in pts:
            c = expected.get(str(p.id))
            if c is None:
                orphans += 1
                continue
            seen.add(str(p.id))
            stale += p.payload != payload(c, authorization)
            v = p.vector["dense"]
            bad += len(v) != spec.dimensions or abs(math.sqrt(sum(x * x for x in v)) - 1) > 1e-3
        if offset is None:
            break
    if own:
        client.close()
    missing = len(expected.keys() - seen)
    return {"collection": name, "chunks": len(chunks), "missing": missing, "stale": stale,
            "orphans": orphans, "bad_vectors": bad,
            "ok": not (missing or stale or orphans or bad)}  # fmt: skip


def main(argv=None) -> None:
    from services.api.multilingual_index import LocalQwenEmbedder

    p = argparse.ArgumentParser(prog="services.ingestion.corpus_index")
    p.add_argument("--chunks", type=Path, required=True)
    p.add_argument("--qdrant-path", type=Path, required=True)
    p.add_argument("--model-path", type=Path, required=True)
    p.add_argument("--device", default="cpu", choices=("cpu", "mps"))
    p.add_argument("--database-url", help="index only books whose rights allow local processing")
    p.add_argument("--limit", type=int)
    p.add_argument("--verify", action="store_true")
    a = p.parse_args(argv)
    embedder = LocalQwenEmbedder(a.model_path, a.device)
    result = verify(a, embedder.spec) if a.verify else asyncio.run(index(a, embedder))
    print(json.dumps(result, indent=1))
    if a.verify and not result["ok"]:
        raise SystemExit(1)


if __name__ == "__main__":
    main()
