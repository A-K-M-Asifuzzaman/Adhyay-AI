"""Where does retrieval lose the gold page? For each generated probe of the given books, run
the API's own MultilingualRetriever.plan in-process with the whole book in scope and record,
per stage, the gold block's rank: lexical (BM25) top 20, dense top 20, fused order, the six
reranked passages and their cross-encoder scores, and the pick. Questions and page text are
processed locally; only ids, ranks, scores and booleans are written.

    python -m scripts.eval.flagship.weak_trace --books weak --out docs/v2/flagship/eval/weak-trace
"""

import argparse
import asyncio
import csv
import json
from collections import Counter
from pathlib import Path

from scripts.eval.flagship.diagnose import BLOBS, EMBED, LEARNER, NLI, RERANK

QUESTIONS = Path("/Volumes/ssd(mac)2/Adhyay-Workspace/flagship-coord/f-book-probe-questions.jsonl")


def weak_books() -> set[str]:
    rows = csv.DictReader(open("docs/v2/flagship/eval/coverage.csv"))
    return {r["book_id"] for r in rows if r["indexed"] == "True" and int(r["probes"]) > 0
            and r["retrieval_verified"] != "True"}  # fmt: skip


def bangla_share(text: str) -> float:
    letters = sum(c.isalpha() or "ঀ" <= c <= "৿" for c in text) or 1
    return sum("ঀ" <= c <= "৿" for c in text) / letters


def stage(t: dict) -> str:
    if t["hit"]:
        return "hit"
    if t["gold_ocr_gated"]:
        return "gold_ocr_gated"
    if t["gold_lexical"] is None and t["gold_dense"] is None:
        return "not_in_candidates"
    if t["gold_fused"] is None or t["gold_fused"] >= 6:
        return "below_rerank_depth"
    if t["picked_page"] is None:
        return "abstained_gold_in_top6"
    return "reranker_preferred_other_page"


async def run(a):
    from qdrant_client import QdrantClient
    from sqlalchemy import select

    from services.api import sources
    from services.api.banglish import is_banglish
    from services.api.corpus_retrieval import SharedCorpusIndex
    from services.api.cross_encoder import LocalCrossEncoder
    from services.api.db import make_sessions
    from services.api.entailment import LocalEntailment
    from services.api.grounding import uncertain
    from services.api.library import LibraryRow
    from services.api.multilingual_index import LocalQwenEmbedder, VersionedIndex
    from services.api.multilingual_rag import MultilingualRetriever, normalize_query
    from services.api.reader import evidence
    from services.api.retrieval import tokens
    from services.api.sources import RevisionRow

    sources.BLOB_DIR = BLOBS
    embedder = LocalQwenEmbedder(EMBED, "cpu")
    index = SharedCorpusIndex(QdrantClient(url="http://127.0.0.1:6333", prefer_grpc=True, timeout=120),
                              embedder.spec, VersionedIndex(embedder, embedder.spec))  # fmt: skip
    retriever = MultilingualRetriever(index, reranker=LocalCrossEncoder(RERANK, device="mps"),
                                      entailment=LocalEntailment(NLI, device="mps"))  # fmt: skip
    books = weak_books() if a.books == "weak" else set(a.books.split(","))
    qs = [q for line in open(QUESTIONS) if (q := json.loads(line))["book_id"] in books]
    trace = {}
    search, legacy, score = index.search, retriever._legacy_rank, retriever.reranker.score

    async def searched(query, docs, k):
        out = await search(query, docs, k)
        trace.setdefault("dense", [d for d, _ in out])
        return out

    async def legacy_ranked(original, query, docs, lexical):
        s = lexical.scores(tokens(query))
        trace.setdefault("lexical", [docs[i].doc.id for i in sorted(range(len(s)), key=lambda i: (-s[i], i))[:20]
                                     if s[i] > 0])  # fmt: skip
        out = await legacy(original, query, docs, lexical)
        trace.setdefault("fused", out[0])
        return out

    async def scored(q, texts):
        out = await score(q, texts)
        trace.setdefault("rerank", list(out))
        return out

    index.search, retriever._legacy_rank, retriever.reranker.score = searched, legacy_ranked, scored
    rows = []
    with make_sessions(a.database_url)() as db:
        db.info["learner"] = LEARNER  # holds the books for this transaction only; rolled back
        revs = db.scalars(select(RevisionRow).where(RevisionRow.id.in_({q["revision_id"] for q in qs}))).all()
        for r in revs:  # all held before the first rights check: holdings are cached per session
            db.add(LibraryRow(uid=LEARNER, book_id=r.book_id, source_sha256=r.source_sha256,
                              added_at=__import__("datetime").datetime.now(__import__("datetime").UTC)))  # fmt: skip
        db.flush()
        records_of = {r.id: evidence(db, r, None) for r in revs}
        for q in qs:
            records = records_of[q["revision_id"]]
            page_of = {e.block.id: e.page.id for e in records}
            by_id = {e.block.id: e for e in records}
            gold = q["block_id"]
            gold_e = next((e for e in records if e.block.id == gold), None)
            trace.clear()
            plan = await retriever.plan(q["question"], records)
            picked = plan.context.evidence[0].block.id if plan.context.evidence else None

            def rank(ids, gold=gold):
                return ids.index(gold) if gold in ids else None

            fused = trace.get("fused", [])
            top6 = fused[:6]
            rer = dict(zip(top6, trace.get("rerank", [])))
            t = {
                "book_id": q["book_id"], "medium": q["medium"], "block_id": gold,
                "question_bangla_share": round(bangla_share(q["question"]), 2),
                "question_script_matches_book": (bangla_share(q["question"]) > 0.5) == (q["medium"] == "bangla"),
                "banglish": is_banglish(q["question"]), "query_changed_by_normalize": normalize_query(q["question"]) != q["question"],
                "scope_blocks": len(records), "gold_ocr_gated": bool(gold_e and uncertain(gold_e)),
                "gold_lexical": rank(trace.get("lexical", [])), "gold_dense": rank(trace.get("dense", [])),
                "gold_fused": rank(fused), "gold_rerank": rer.get(gold),
                "best_rerank": max(rer.values()) if rer else None,
                "best_ocr_gated": bool(rer) and uncertain(by_id[max(rer, key=rer.get)]),
                "top6_ocr_gated": sum(uncertain(by_id[k]) for k in top6),
                "gold_page_in_top6": any(page_of.get(k) == q["page_id"] for k in top6),
                "picked_page": page_of.get(picked), "hit": page_of.get(picked) == q["page_id"],
                "stages": "|".join(plan.stages),
            }  # fmt: skip
            t["stage_lost"] = stage(t)
            rows.append(t)
            print(q["book_id"], t["stage_lost"], flush=True)
        db.rollback()
    out = Path(a.out)
    with out.with_suffix(".csv").open("w", newline="") as f:
        w = csv.DictWriter(f, list(rows[0]))
        w.writeheader()
        w.writerows(rows)
    summary = {"probes": len(rows), "books": len(books), "stage_lost": Counter(r["stage_lost"] for r in rows),
               "question_script_mismatch": sum(not r["question_script_matches_book"] for r in rows),
               "banglish": sum(r["banglish"] for r in rows)}  # fmt: skip
    out.with_suffix(".json").write_text(json.dumps(summary, indent=1) + "\n")
    print(json.dumps(summary, indent=1))


def main():
    p = argparse.ArgumentParser()
    p.add_argument("--database-url", default="postgresql+psycopg:///adhyay_flagship")
    p.add_argument("--books", default="weak", help='"weak" or comma-separated book ids')
    p.add_argument("--out", required=True)
    asyncio.run(run(p.parse_args()))


if __name__ == "__main__":
    main()
