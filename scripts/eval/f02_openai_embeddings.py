"""Approved, bounded OpenAI embedding ablation (F-02): embed once, cache privately, evaluate
from the cache with no further network calls.

    python -m scripts.eval.f02_openai_embeddings --blobs DIR --cache-dir PRIVATE_DIR \\
        [--holdout] [--run --cap AMOUNT --max-requests 8 --key-file PRIVATE_ENV]

Without --run it only counts the exact strings and tokens (nothing is sent). With --run:
ADHYAY_EMBEDDING_APPROVED_CAP_USD must hold the owner's approved ceiling (--cap may not
exceed it); every request is reserved in the persistent PostgreSQL ledger before it is sent;
at most --max-requests requests; no retries. Only authorized self-authored passages whose
third_party_ai grant names openai are sent. Amounts are printed, never written to files.
"""

import argparse
import asyncio
import hashlib
import json
import os
import sys
from datetime import date
from decimal import Decimal
from pathlib import Path

import httpx

from scripts.eval.f02_retrieval import SUITE, authorized_books, questions
from services.api import sources
from services.api.db import make_sessions
from services.api.multilingual_rag import candidate_queries, licensed_documents
from services.api.openai_tutor import Budget, count_tokens, cost
from services.api.retrieval import retrieval_documents, tokens

MODELS = {"text-embedding-3-small": 1536, "text-embedding-3-large": 3072}
HOLDOUT = Path("docs/v2/f02/holdout2.tsv")
PERIOD = date(2026, 12, 6)  # a dedicated, pinned experiment ledger period


def key_of(text: str) -> str:
    return hashlib.sha256(text.encode()).hexdigest()


def strings(library, include_holdout: bool):
    passages = [d.doc.text for _, _, ev in library.values() for d in licensed_documents(ev)]
    rows = [r for r in questions(SUITE) if r["split"] in ("development", "calibration")]
    if include_holdout:
        rows += list(questions(HOLDOUT))
    queries = set()
    for row in rows:
        r, _, records = library[row["book"]]
        target = row["scope"]
        selected = [
            e
            for e in records
            if (
                e.page.printed_page_label == target[1:]
                if target.startswith("p")
                else e.chapter.id.endswith("-" + target)
            )
        ]
        vocab = {
            w for d in retrieval_documents(selected) for w in tokens(d.text) if not w.isascii()
        }
        queries |= candidate_queries(row["question"], vocab)
    return passages, sorted(queries)


def read_key(path: Path) -> str:
    if path.stat().st_mode & 0o077 or Path.cwd() in path.resolve().parents:
        sys.exit("--key-file must be a private (mode 600) file outside the repository")
    for line in path.read_text().splitlines():
        name, _, value = line.partition("=")
        if name.strip() in ("ADHYAY_OPENAI_API_KEY", "OPENAI_API_KEY") and value.strip():
            return value.strip().strip("'\"")
    sys.exit("No OpenAI key in the key file")


class CountingTransport(httpx.AsyncBaseTransport):
    def __init__(self, limit: int):
        self.inner, self.limit, self.sent = httpx.AsyncHTTPTransport(), limit, 0

    async def handle_async_request(self, request):
        if self.sent >= self.limit:
            raise RuntimeError("Request limit reached")
        self.sent += 1
        return await self.inner.handle_async_request(request)


async def embed_all(args, texts_by_model, cap):
    from services.api.retrieval import OpenAIEmbedder

    key = read_key(args.key_file)
    budget = Budget(make_sessions(os.environ["ADHYAY_DATABASE_URL"]), cap, period=PERIOD)
    transport = CountingTransport(args.max_requests)
    async with httpx.AsyncClient(transport=transport, timeout=60) as client:
        for model, texts in texts_by_model.items():
            path = args.cache_dir / f"{model}.json"
            cache = json.loads(path.read_text()) if path.exists() else {}
            missing = [t for t in texts if key_of(t) not in cache]
            for batch in (missing[i : i + 256] for i in range(0, len(missing), 256)):
                vectors = await OpenAIEmbedder(key, model, budget, client).embed(batch)
                for text, vector in zip(batch, vectors, strict=True):
                    if len(vector) != MODELS[model]:
                        raise ValueError("Unexpected embedding size")
                    cache[key_of(text)] = vector
                path.write_text(json.dumps(cache))
                os.chmod(path, 0o600)
            print(f"{model}: {len(missing)} embedded, {len(texts) - len(missing)} cached")
    print(f"requests sent: {transport.sent}; spent (console only): {budget.spent()}")


def main():
    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument("--blobs", type=Path, required=True)
    ap.add_argument("--cache-dir", type=Path, required=True)
    ap.add_argument("--holdout", action="store_true")
    ap.add_argument("--run", action="store_true")
    ap.add_argument("--cap", type=Decimal)
    ap.add_argument("--max-requests", type=int, default=8)
    ap.add_argument("--key-file", type=Path)
    args = ap.parse_args()
    if Path.cwd() in args.cache_dir.resolve().parents:
        sys.exit("--cache-dir must be outside the repository")
    sources.BLOB_DIR = args.blobs
    with make_sessions(os.environ["ADHYAY_DATABASE_URL"])() as db:
        library = authorized_books(db, third_party=True)  # openai grants on both books
        passages, queries = strings(library, args.holdout)
    texts = passages + queries
    total = Decimal(0)
    for model in MODELS:
        n = sum(count_tokens(t, model) for t in texts)
        total += cost(model, n, 0)
        print(f"{model}: {len(passages)} passages, {len(queries)} query strings, {n} tokens")
    requests = len(MODELS) * (1 + -(-len(queries) // 256))
    print(f"requests needed: {requests}; expected (console only): {total}")
    if not args.run:
        return
    from services.ingestion.spending import authorized_cap

    cap = authorized_cap(args.cap, "ADHYAY_EMBEDDING_APPROVED_CAP_USD", os.environ)
    if total > cap or requests > args.max_requests:
        sys.exit("The exact inputs exceed the approved ceiling or request limit")
    args.cache_dir.mkdir(parents=True, exist_ok=True)
    asyncio.run(embed_all(args, {m: texts for m in MODELS}, cap))


if __name__ == "__main__":
    main()
