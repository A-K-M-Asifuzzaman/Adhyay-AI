"""Index chunks into a persistent local Qdrant: resumable, with integrity checks.

    python -m services.ingestion.index --chunks FILE --qdrant-path DIR [--embedder hash] [--limit N]
    python -m services.ingestion.index --chunks FILE --qdrant-path DIR --verify
    python -m services.ingestion.index --chunks FILE --estimate --embedder openai

Qdrant runs embedded with on-disk storage (--qdrant-path); --qdrant-url targets a server
instead. Point IDs come from chunk ID + text hash, so a re-run skips everything already
stored and an interrupted run resumes where it stopped; a changed chunk gets a new point.
A chunk whose text is unchanged but whose quality flags or provenance changed keeps its
vector and gets its payload rewritten, so a quality-gate change never needs re-embedding.
`--prune` deletes points no chunk in the file produces any more. `--verify` checks that every
chunk is present exactly once with its current text hash, payload and vector size, and that no
orphan points remain. Duplicate chunk IDs stop the run.

`--database-url` limits indexing to books whose revision allows the use: local processing for
the local hash embedder, third-party AI processing for OpenAI. NCTB chunks (they carry their
official link) are never indexed without it. Paid embedding (--embedder
openai) always needs it, plus --ledger-url and --cap-usd, and goes through the same
fail-closed spend ledger as the app. Full-corpus paid indexing is not approved.
"""

import argparse
import asyncio
import hashlib
import json
import os
import time
from decimal import Decimal
from pathlib import Path

from services.api.openai_tutor import cost
from services.api.retrieval import Doc, HashEmbedder, point_id

BATCH = 256


def load_chunks(path: Path, limit: int | None = None) -> list[dict]:
    out, seen = [], set()
    with path.open() as f:
        for line in f:
            c = json.loads(line)
            if c["id"] in seen:
                raise ValueError(f"duplicate chunk id {c['id']}")
            seen.add(c["id"])
            out.append(c)
            if limit and len(out) >= limit:
                break
    return out


def authorized_tokens(database_url: str, use: str, files: set[tuple[str, str]]) -> set[tuple]:
    """The (token, source SHA-256) pairs with a basis for `use` ('local' or 'third_party_ai',
    the latter for OpenAI): a current grant, or for local processing a file imported for the
    learners who hold it (content_policy: learner copy). Read fresh on every call."""
    from sqlalchemy import select

    from services.api import catalog, content_policy, rights  # noqa: F401  (registers tables)
    from services.api.db import make_sessions
    from services.api.sources import RevisionRow
    from services.ingestion.nctb import book_id

    name = "local_processing" if use == "local" else use
    learner_copy = content_policy.basis("official_pdf", name) == content_policy.LEARNER_COPY

    def library(db, token, sha):
        return learner_copy and db.scalar(
            select(RevisionRow.id).where(
                RevisionRow.book_id == book_id(token),
                RevisionRow.source_sha256 == sha,
                RevisionRow.technical_status == "technically_validated",
            )
        )

    with make_sessions(database_url)() as db:
        return {
            (token, sha)
            for token, sha in files
            if sha
            and (
                rights.grant_for(db, book_id(token), sha, name, processor="openai") is not None
                or library(db, token, sha)
            )
        }


def select_chunks(a, use: str) -> tuple[list[dict], int]:
    """The file's chunks, less those of books not authorised for this use."""
    chunks = load_chunks(a.chunks, a.limit)
    url = getattr(a, "database_url", None)
    if url is None:
        if use == "third_party_ai":
            raise SystemExit("sending text to an external embedder needs --database-url")
        if any("egov_url" in c for c in chunks):  # official NCTB chunks
            raise SystemExit("indexing NCTB chunks needs --database-url (local-processing right)")
        return chunks, 0
    allowed = authorized_tokens(url, use, {(c["token"], c.get("source_sha256")) for c in chunks})
    kept = [c for c in chunks if (c["token"], c.get("source_sha256")) in allowed]
    return kept, len(chunks) - len(kept)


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
        "source_sha256": c.get("source_sha256"),
        "page_text_sha256": c.get("page_text_sha256"),
        "ocr_lang": c.get("ocr_lang"),
        "ocr_post": c.get("ocr_post"),
    }


async def index(a, embedder) -> dict:
    from qdrant_client import models

    use = "third_party_ai" if getattr(embedder, "external", False) else "local"
    chunks, unauthorized = select_chunks(a, use)
    client = client_for(a)
    name = collection_name(a.chunks, embedder.model)
    added = skipped = relabelled = withdrawn = 0
    started = time.monotonic()
    for i in range(0, len(chunks), BATCH):
        batch = chunks[i : i + BATCH]
        ids = [point_id(Doc(c["id"], c["text"])) for c in batch]
        have = {}
        if client.collection_exists(name):
            have = {str(p.id): p.payload for p in client.retrieve(name, ids, with_payload=True)}
        todo = [(pid, c) for pid, c in zip(ids, batch) if pid not in have]
        for pid, c in zip(ids, batch):
            if pid in have and have[pid] != payload(c):
                client.overwrite_payload(name, payload(c), points=[pid])
                relabelled += 1
        skipped += len(batch) - len(todo)
        if todo and use == "third_party_ai":
            # Re-checked before every paid batch: a grant revoked or expired mid-run stops
            # its book's text from being sent, whatever the run started with.
            still = authorized_tokens(
                a.database_url, use, {(c["token"], c.get("source_sha256")) for _, c in todo}
            )
            kept = [(pid, c) for pid, c in todo if (c["token"], c.get("source_sha256")) in still]
            withdrawn += len(todo) - len(kept)
            todo = kept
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
    pruned = prune(client, name, {point_id(Doc(c["id"], c["text"])) for c in chunks}) if (
        getattr(a, "prune", False)
    ) else 0  # fmt: skip
    client.close()
    return {
        "collection": name,
        "chunks": len(chunks),
        "excluded_unauthorized": unauthorized,
        "withdrawn_during_run": withdrawn,
        "added": added,
        "skipped_already_indexed": skipped,
        "payload_updated": relabelled,
        "pruned": pruned,
        "seconds": round(time.monotonic() - started, 1),
    }


def prune(client, name: str, keep: set[str]) -> int:
    """Delete points that no current chunk produces (edited or removed chunks)."""
    if not client.collection_exists(name):
        return 0
    gone, offset = [], None
    while True:
        points, offset = client.scroll(name, limit=1024, offset=offset, with_payload=False)
        gone += [p.id for p in points if str(p.id) not in keep]
        if offset is None:
            break
    if gone:
        client.delete(name, points_selector=gone)
    return len(gone)


def verify(a, model: str, dim: int, use: str = "local") -> dict:
    chunks, _ = select_chunks(a, use)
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
            if p.payload != payload(c):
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
    p.add_argument("--database-url", help="index only books whose rights allow this use")
    p.add_argument("--prune", action="store_true", help="delete points no chunk produces")
    a = p.parse_args(argv)
    if a.estimate:
        print(json.dumps(estimate(a), indent=1))
        return
    if not (a.qdrant_path or a.qdrant_url):
        raise SystemExit("need --qdrant-path or --qdrant-url")
    if a.embedder == "hash":
        embedder, dim = HashEmbedder(), HashEmbedder().dim
    else:
        if not a.ledger_url:
            raise SystemExit("paid indexing needs --ledger-url and a positive --cap-usd")
        from services.ingestion.spending import authorized_cap

        # Explicit owner activation, as for every other paid tool: no ceiling, no paid call.
        a.cap_usd = authorized_cap(a.cap_usd, "ADHYAY_INDEX_APPROVED_CAP_USD", os.environ)
        if not a.database_url:
            raise SystemExit("sending text to an external embedder needs --database-url")
        from services.api.db import make_sessions
        from services.api.openai_tutor import Budget
        from services.api.retrieval import OpenAIEmbedder
        from services.ingestion.phase_a import load_key

        key = load_key(Path(__file__).parents[2] / ".env")
        embedder = OpenAIEmbedder(key, a.model, Budget(make_sessions(a.ledger_url), a.cap_usd))
        dim = {"text-embedding-3-small": 1536, "text-embedding-3-large": 3072}[a.model]
    if a.verify:
        use = "third_party_ai" if getattr(embedder, "external", False) else "local"
        result = verify(a, embedder.model, dim, use)
    else:
        result = asyncio.run(index(a, embedder))
    print(json.dumps(result, indent=1))
    if a.verify and not result["ok"]:
        raise SystemExit(1)


if __name__ == "__main__":
    main()
