"""Stage-level root cause of the reconciliation probe's `unsupported` answers, in process.

    python -m scripts.eval.flagship.diagnose --out docs/v2/flagship/eval/diagnosis

Replays the same probe (first content chapter, the content-neutral question in the book's
medium) through the real pipeline (`tutor.answer_turn` with the multilingual retriever, the
local Qwen embedder, the bge cross-encoder and the mDeBERTa NLI model, as the API builds it)
against adhyay_flagship, as a learner who holds the book (flushed, never committed). Each stage
is wrapped to record counts and scores only; no text leaves this process.
"""

import argparse
import asyncio
import csv
import json
import os
from collections import Counter
from pathlib import Path

M = Path.home() / "Library/Application Support/Adhyay/models"
EMBED = M / "Qwen--Qwen3-Embedding-0.6B/97b0c614be4d77ee51c0cef4e5f07c00f9eb65b3"
RERANK = (Path.home() / ".cache/huggingface/hub/models--BAAI--bge-reranker-v2-m3/snapshots"
          / "953dc6f6f85a1b2dbfca4c34a2796e7dde08d41e")  # fmt: skip
NLI = M / "MoritzLaurer--mDeBERTa-v3-base-xnli-multilingual-nli-2mil7/b5113eb38ab63efdd7f280f8c144ea8b13f978ce"
BLOBS = "/Volumes/ssd(mac)2/Adhyay-Workspace/n01-library/blobs"
QUESTION = {"english": "What are the main ideas of this chapter?",
            "bangla": "এই অধ্যায়ের মূল বিষয়গুলো কী কী?"}  # fmt: skip
LEARNER = "flagship-f-diagnosis"


def cause(t: dict) -> str:
    """The first stage that rejected, in pipeline order (PROTOCOL in docs/v2/flagship)."""
    if t["status"] in ("grounded", "partial"):
        return "answered"
    if t["scope_blocks"] == 0:
        return "missing_text_extraction"
    if t["quotable_in_scope"] == 0:
        return "scanned_or_ocr_gated" if t["ocr_gated_in_scope"] else "missing_text_extraction"
    if "ambiguous" in t["stages"]:
        return "query_too_generic"
    if t["rerank_calls"] == 0:
        return "weak_retrieval"  # lexical/dense gate found no passage worth reranking
    if t["picked"] is None:
        return "reranking_rejection" if t["rerank_max"] < t["rerank_floor"] else "admissibility_rule"
    if t["misconception"]:
        return "entailment_rejection"
    if t["medium_mismatch"]:
        return "incorrect_metadata"
    return "missing_evidence"


async def run(a):
    from qdrant_client import QdrantClient
    from sqlalchemy import select

    from services.api import sources
    from services.api.corpus_retrieval import SharedCorpusIndex
    from services.api.cross_encoder import LocalCrossEncoder
    from services.api.db import make_sessions
    from services.api.entailment import LocalEntailment
    from services.api.grounding import DeterministicTutor, uncertain
    from services.api.library import LibraryRow
    from services.api.multilingual_index import LocalQwenEmbedder, VersionedIndex
    from services.api.multilingual_rag import MultilingualRetriever, normalize_query, topical
    from services.api.query_parts import generic_only
    from services.api.reader import evidence, scope_for
    from services.api.sources import ChapterRow, RevisionRow
    from services.api.tutor import answer_turn

    sources.BLOB_DIR = BLOBS
    embedder = LocalQwenEmbedder(str(EMBED), "cpu")
    index = SharedCorpusIndex(QdrantClient(url="http://127.0.0.1:6333", prefer_grpc=True, timeout=120),
                              embedder.spec, VersionedIndex(embedder, embedder.spec))  # fmt: skip
    retriever = MultilingualRetriever(index, reranker=LocalCrossEncoder(str(RERANK), device="mps"),
                                      entailment=LocalEntailment(str(NLI), device="mps"))  # fmt: skip
    probe = {}
    for f in sorted(Path("docs/v2/flagship/eval").glob("reconciliation-probe-*.json")):
        probe |= json.loads(f.read_text())

    trace = {}
    score, rank = retriever.reranker.score, retriever.rank

    async def scored(q, texts):
        out = await score(q, texts)
        trace["rerank_calls"] += 1
        trace["rerank_max"] = max([trace["rerank_max"], *out])
        return out

    async def ranked(*args, **kw):
        out = await rank(*args, **kw)
        trace["picked"] = out[1] if out[1] is not None else trace["picked"]
        trace["misconception"] |= bool(out[2])
        trace["candidates"] = max(trace["candidates"], len(out[0]))
        return out

    retriever.reranker.score, retriever.rank = scored, ranked
    rows = []
    with make_sessions(a.database_url)() as db:
        db.info["learner"] = LEARNER
        revs = db.scalars(select(RevisionRow).where(RevisionRow.source_kind == "official_pdf")
                          .order_by(RevisionRow.grade_id, RevisionRow.medium, RevisionRow.id)).all()  # fmt: skip
        for r in revs:
            db.add(LibraryRow(uid=LEARNER, book_id=r.book_id, source_sha256=r.source_sha256,
                              added_at=__import__("datetime").datetime.now(__import__("datetime").UTC)))  # fmt: skip
        db.flush()
        for n, r in enumerate(revs, 1):
            chapters = db.scalars(select(ChapterRow).where(ChapterRow.revision_id == r.id)
                                  .order_by(ChapterRow.ordinal)).all()  # fmt: skip
            ch = next((c for c in chapters if c.ordinal > 0), chapters[0])
            records = evidence(db, r, [ch.id])
            q = QUESTION[r.medium]
            lang = "en" if r.medium == "english" else "bn"
            trace.clear()
            trace.update(rerank_calls=0, rerank_max=0.0, picked=None, misconception=False, candidates=0)
            answer, plan, _ = await answer_turn(retriever, DeterministicTutor(), q, lang, records, (),
                                                scope_for(r, [ch.id]))  # fmt: skip
            t = {
                "book_id": r.book_id, "grade": r.grade_id, "medium": r.medium,
                "chapters": len(chapters), "scope_blocks": len(records),
                "quotable_in_scope": sum(not uncertain(e) for e in records),
                "ocr_gated_in_scope": sum(uncertain(e) for e in records),
                "topical_words": len(topical(normalize_query(q))),
                "generic_only": generic_only(topical(normalize_query(q))),
                "stages": list(plan.stages) if plan else [],
                "candidates": trace["candidates"], "rerank_calls": trace["rerank_calls"],
                "rerank_max": round(float(trace["rerank_max"]), 4),
                "rerank_floor": retriever.gate.rerank_floor,
                "picked": trace["picked"] is not None or None, "misconception": trace["misconception"],
                "medium_mismatch": any(e.revision.medium != r.medium for e in records),
                "status": answer.answer_status, "citations": len(answer.citations),
                "api_probe_status": (probe.get(r.book_id) or {}).get("answer_status"),
            }  # fmt: skip
            t["picked"] = trace["picked"]
            t["cause"] = cause(t)
            t["picked"] = t["picked"] is not None
            rows.append(t)
            print(n, r.book_id, t["status"], t["api_probe_status"], t["cause"], flush=True)
        db.rollback()
    out = Path(a.out)
    with out.with_suffix(".csv").open("w", newline="") as f:
        w = csv.DictWriter(f, list(rows[0]))
        w.writeheader()
        w.writerows({k: json.dumps(v) if isinstance(v, list) else v for k, v in x.items()} for x in rows)
    api_unsupported = [x for x in rows if x["api_probe_status"] == "unsupported"]
    summary = {
        "books": len(rows),
        "in_process_status": dict(Counter(x["status"] for x in rows)),
        "agrees_with_api_probe": sum(x["status"] == x["api_probe_status"] for x in rows),
        "cause_of_api_unsupported": dict(Counter(x["cause"] for x in api_unsupported)),
        "cause_all": dict(Counter(x["cause"] for x in rows)),
    }
    out.with_suffix(".json").write_text(json.dumps(summary, indent=1))
    print(json.dumps(summary, indent=1))


def main():
    p = argparse.ArgumentParser()
    p.add_argument("--database-url", default="postgresql+psycopg:///adhyay_flagship")
    p.add_argument("--out", required=True)
    os.environ.setdefault("TOKENIZERS_PARALLELISM", "false")
    asyncio.run(run(p.parse_args()))


if __name__ == "__main__":
    main()
