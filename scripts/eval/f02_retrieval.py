"""Measure F-02 with the two seeded, authorized self-authored books and zero network calls."""

import argparse
import asyncio
import csv
import hashlib
import json
import math
import os
import resource
import statistics
import sys
from collections import defaultdict
from pathlib import Path
from time import perf_counter

from sqlalchemy import select

from services.api import rights, sources
from services.api.db import make_sessions
from services.api.grounding import extractive_answer, verify_answer
from services.api.reader import evidence, scope_for
from services.api.retrieval import (
    BM25,
    STOP,
    HashEmbedder,
    HybridRetriever,
    VectorIndex,
    hybrid_rank,
    retrieval_documents,
    tokens,
)
from services.api.sources import ChapterRow, RevisionRow

SUITE = Path("docs/v2/f02/questions.tsv")
BOOKS = {"en": "demo-selfauthored-en", "bn": "demo-selfauthored-bn"}
LANGUAGES = ("en", "bn", "banglish")


class CachedVectors:
    """OpenAI vectors from the approved run's private cache. Never calls the network: a
    missing text is an error, so the evaluation cannot spend."""

    def __init__(self, cache_dir: Path, model: str):
        self.model = model
        self.vectors = json.loads((cache_dir / f"{model}.json").read_text())
        self.dim = len(next(iter(self.vectors.values())))

    async def embed(self, texts):
        return [self.vectors[hashlib.sha256(t.encode()).hexdigest()] for t in texts]


def questions(path: Path):
    with path.open() as stream:
        for i, group in enumerate(csv.DictReader(stream, delimiter="\t"), 1):
            for language in LANGUAGES:
                yield {
                    "id": f"{i:03d}-{language}",
                    "split": group["split"],
                    "category": group["category"],
                    "language": language,
                    "book": "en" if language == "en" else "bn",
                    "scope": group["scope"],
                    "question": group[language],
                    "expected": [] if group["pages"] == "-" else group["pages"].split(","),
                }


def authorized_books(db, *, third_party=False):
    library = {}
    for lang, book_id in BOOKS.items():
        r = db.scalars(select(RevisionRow).where(RevisionRow.book_id == book_id)).one()
        if (
            r.source_kind != "synthetic_fixture"
            or r.text_source != "authored"
            or not rights.may_retrieve(r, fresh=True)
            or not rights.full_pages(r, fresh=True)
            or (third_party and not rights.may_send_to_ai(r, fresh=True))
        ):
            raise ValueError("The evaluation requires exact, authorized self-authored revisions")
        sources.checked_pdf(r)
        chapters = list(
            db.scalars(
                select(ChapterRow)
                .where(ChapterRow.revision_id == r.id)
                .order_by(ChapterRow.ordinal)
            )
        )
        records = evidence(db, r, [c.id for c in chapters])
        for record in records:
            sources.checked_page(r, record.page)
        library[lang] = (r, chapters, records)
    return library


def measure(rows):
    relevant = [r for r in rows if r["expected"]]
    negative = [r for r in rows if not r["expected"]]
    premise = [r for r in rows if r["category"] == "premise"]

    def avg(values):
        return round(statistics.mean(values), 5) if values else None

    def relevance(row, k):
        return len(set(row["ranking"][:k]) & set(row["expected"]))

    def dcg(hits):
        return sum(hit / math.log2(i + 2) for i, hit in enumerate(hits))

    latency = sorted(r["retrieval_ms"] for r in rows)
    citations = sum(r["citations"] for r in rows)
    return {
        "queries": len(rows),
        "answerable": len(relevant),
        "negatives": len(negative),
        **{
            f"recall_at_{k}": avg([relevance(r, k) / len(r["expected"]) for r in relevant])
            for k in (1, 5, 10)
        },
        "precision_at_5": avg([relevance(r, 5) / 5 for r in relevant]),
        "mrr": avg(
            [
                next((1 / i for i, p in enumerate(r["ranking"], 1) if p in r["expected"]), 0)
                for r in relevant
            ]
        ),
        "ndcg_at_10": avg(
            [
                dcg([p in r["expected"] for p in r["ranking"][:10]]) / dcg([1] * len(r["expected"]))
                for r in relevant
            ]
        ),
        "negative_rejection": avg([not r["served"] for r in negative]),
        # A flagged, evidence-grounded correction is not a plain answer to a false premise.
        "negative_handled": avg([not r["served"] or r.get("misconception") for r in negative]),
        "premise_corrected": avg([bool(r["served"]) and r.get("misconception") for r in premise]),
        "false_correction": avg([bool(r.get("misconception")) for r in relevant]),
        "incorrect_premise_excerpt_rate": avg([bool(r["served"]) for r in premise]),
        "useful_extractive_proxy": avg([r["useful"] for r in relevant]),
        "false_refusal": avg([not r["served"] for r in relevant]),
        "exact_excerpt_faithfulness": sum(r["verbatim"] for r in rows) / citations
        if citations
        else None,
        "citation_validity": sum(r["valid"] for r in rows) / citations if citations else None,
        "citations": citations,
        "p50_retrieval_ms": round(statistics.median(latency), 2),
        "p95_retrieval_ms": round(latency[math.ceil(len(latency) * 0.95) - 1], 2),
        "p95_extractive_total_ms": round(
            sorted(r["total_ms"] for r in rows)[math.ceil(len(rows) * 0.95) - 1], 2
        ),
    }


def lexical_rank(question, docs, depth=10):
    q = [t for t in tokens(question) if t not in STOP]
    scores = BM25([tokens(d.text) for d in docs]).scores(q)
    order = sorted((i for i, s in enumerate(scores) if s > 0), key=lambda i: (-scores[i], i))
    return [docs[i].id for i in order[:depth]]


async def run(args, db):
    library = authorized_books(db)
    retriever = HybridRetriever(VectorIndex(HashEmbedder()))
    rows = []
    candidate = None
    if args.method.startswith("f02-"):
        from qdrant_client import QdrantClient
        from services.api.multilingual_index import EmbeddingSpec, LocalQwenEmbedder, VersionedIndex
        from services.api.multilingual_rag import (
            MultilingualRetriever,
            Relevance,
            licensed_documents,
        )

        if args.method in ("f02-qwen", "f02-qwen-rerank"):
            embedder = LocalQwenEmbedder(args.model)
            spec = embedder.spec
        elif args.method == "f02-openai":
            embedder = CachedVectors(args.openai_cache, args.openai_model)
            spec = EmbeddingSpec(embedder.model, "cache-2026-12-06", embedder.dim, "raw-text-v1")
        else:
            embedder = HashEmbedder()
            spec = EmbeddingSpec(embedder.model, "v1", embedder.dim, "source-heading-v1")
        gate = Relevance(
            dense_floor=args.dense_floor,
            dense_margin=args.margin,
            coverage=args.coverage,
            rerank_floor=args.rerank_floor,
            rerank_fallback=args.rerank_fallback,
            contradiction=args.contradiction,
        )
        reranker = None
        if args.method == "f02-qwen-rerank" or (args.method == "f02-openai" and args.reranker):
            from services.api.cross_encoder import LocalCrossEncoder

            reranker = LocalCrossEncoder(args.reranker)
        client = QdrantClient(path=str(args.vector_dir)) if args.vector_dir else None
        entailment = None
        if args.entailment:
            from services.api.entailment import LocalEntailment

            entailment = LocalEntailment(args.entailment)
        candidate = MultilingualRetriever(
            VersionedIndex(embedder, spec, client), gate, reranker, entailment
        )
        build_start = perf_counter()
        for _, _, records in library.values():
            await candidate.index.ensure(licensed_documents(records))
        build_seconds = perf_counter() - build_start
    for row in questions(args.suite):
        if row["split"] not in args.split:
            continue
        r, chapters, records = library[row["book"]]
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
        ids = list(dict.fromkeys(e.chapter.id for e in selected))
        scope = scope_for(r, ids)
        if target.startswith("p"):
            scope = scope.model_copy(update={"page_id": selected[0].page.id})
        docs = retrieval_documents(selected)
        by_block = {e.block.id: e for e in selected}
        start = perf_counter()
        attempts, stages, corrected = 0, [], False
        if candidate:
            plan = await candidate.plan(row["question"], selected)
            retrieval_ms = plan.duration_ms
            picked, ranking = plan.context.evidence, plan.ranked
            attempts, stages, corrected = plan.attempts, plan.stages, plan.misconception
        elif args.method == "baseline":
            picked = await retriever.retrieve(row["question"], selected)
            retrieval_ms = (perf_counter() - start) * 1000
            ranking = (await hybrid_rank(row["question"], docs, retriever.index, depth=20)).ids
        else:
            ranking = lexical_rank(row["question"], docs)
            picked = [by_block[i] for i in ranking[:4]]
            retrieval_ms = (perf_counter() - start) * 1000
        proof_start = perf_counter()
        answer = extractive_answer(picked, row["book"])
        valid = verbatim = 0
        try:
            checked = verify_answer(answer, selected, scope)
            valid = len(checked.citations)
            verbatim = sum(c.support_status == "excerpt_only" for c in checked.claims)
        except ValueError:
            pass
        ranked_pages = list(dict.fromkeys(by_block[i].page.printed_page_label for i in ranking))
        served = list(dict.fromkeys(c.printed_page_label for c in answer.citations))
        useful = (
            bool(row["expected"])
            and set(served) == set(row["expected"])
            and valid == len(answer.citations)
            and not corrected
        )
        rows.append(
            row
            | {
                "ranking": ranked_pages,
                "served": served,
                "useful": useful,
                "misconception": corrected,
                "valid": valid,
                "verbatim": verbatim,
                "citations": len(answer.citations),
                "retrieval_ms": retrieval_ms,
                "attempts": attempts,
                "stages": stages,
                "total_ms": retrieval_ms + (perf_counter() - proof_start) * 1000,
            }
        )
    groups = defaultdict(list)
    for row in rows:
        for key in ("split", "language", "category"):
            groups[f"{key}:{row[key]}"].append(row)
    result = {
        "method": args.method,
        "suite_sha256": hashlib.sha256(args.suite.read_bytes()).hexdigest(),
        "sources": {
            lang: {"revision": r.id, "sha256": r.source_sha256}
            for lang, (r, _, _) in library.items()
        },
        "split": args.split,
        "all": measure(rows),
        "slices": {k: measure(value) for k, value in sorted(groups.items())},
        "peak_rss_bytes": resource.getrusage(resource.RUSAGE_SELF).ru_maxrss
        * (1 if sys.platform == "darwin" else 1024),
        "rows": rows,
    }
    if candidate:
        result["policy"] = {
            "dense_floor": args.dense_floor,
            "margin": args.margin,
            "coverage": args.coverage,
            "rerank_floor": args.rerank_floor if reranker else None,
            "rerank_fallback": args.rerank_fallback if reranker else None,
            "entailment": str(args.entailment.name) if args.entailment else None,
            "contradiction": args.contradiction if args.entailment else None,
            "reranker": f"{reranker.spec.model}@{reranker.spec.revision}" if reranker else None,
        }
        result["build_seconds"] = round(build_seconds, 2)
        result["index_bytes"] = (
            sum(p.stat().st_size for p in args.vector_dir.rglob("*") if p.is_file())
            if args.vector_dir
            else None
        )
        result["embedding_spec"] = candidate.index.collection
        candidate.index.client.close()
    args.out.write_text(json.dumps(result, ensure_ascii=False, indent=2) + "\n")
    print(json.dumps(result["all"], indent=2))


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument(
        "--method",
        choices=("baseline", "bm25", "f02-hash", "f02-qwen", "f02-qwen-rerank", "f02-openai"),
        required=True,
    )
    parser.add_argument(
        "--split",
        choices=(
            "development",
            "calibration",
            "frozen",
            "holdout2",
            "holdout3",
            "dev4",
            "holdout4",
        ),
        nargs="+",
        required=True,
    )
    parser.add_argument("--blobs", type=Path, required=True)
    parser.add_argument("--model", type=Path)
    parser.add_argument("--vector-dir", type=Path)
    parser.add_argument("--dense-floor", type=float, default=0.58)
    parser.add_argument("--margin", type=float, default=0.035)
    parser.add_argument("--coverage", type=float, default=0.55)
    parser.add_argument("--reranker", type=Path)
    parser.add_argument("--openai-cache", type=Path, help="private vector cache (no network)")
    parser.add_argument(
        "--openai-model", choices=("text-embedding-3-small", "text-embedding-3-large")
    )
    parser.add_argument("--rerank-floor", type=float, default=0.3)
    parser.add_argument("--rerank-fallback", type=float, default=0.05)
    parser.add_argument("--entailment", type=Path, help="pinned local NLI snapshot")
    parser.add_argument("--contradiction", type=float, default=0.7)
    parser.add_argument("--out", type=Path, required=True)
    parser.add_argument("--suite", type=Path, default=SUITE)
    args = parser.parse_args()
    if args.method.startswith("f02-qwen") and args.model is None:
        parser.error("f02-qwen needs a pinned local --model snapshot")
    if args.method == "f02-qwen-rerank" and args.reranker is None:
        parser.error("f02-qwen-rerank needs a pinned local --reranker snapshot")
    sources.BLOB_DIR = args.blobs
    with make_sessions(os.environ["ADHYAY_DATABASE_URL"])() as db:
        asyncio.run(run(args, db))


if __name__ == "__main__":
    main()
