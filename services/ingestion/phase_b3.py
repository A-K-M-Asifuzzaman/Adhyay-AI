"""Offline B3 evaluation. Uses local hash vectors and read-only self-authored demo records."""

import argparse
import asyncio
import hashlib
import json
import math
import statistics
import time
from pathlib import Path
from types import SimpleNamespace

from sqlalchemy import select

from services.api.grounding import DeterministicTutor, Evidence, verify_answer
from services.api.reader import evidence, scope_for
from services.api.retrieval import HashEmbedder, HybridRetriever, VectorIndex, hybrid_rank
from services.api.sources import ChapterRow, RevisionRow
from services.ingestion.demo_books import BOOK, pages_for
from services.ingestion.phase_b2 import DATABASE, ROOT, validate_sources

DATA = ROOT / "services/ingestion/eval/phase-b3"


def proportion(successes, total):
    if not total:
        return None
    p = successes / total
    z2 = 1.96**2
    center = (p + z2 / (2 * total)) / (1 + z2 / total)
    half = 1.96 * math.sqrt(p * (1 - p) / total + z2 / (4 * total**2)) / (1 + z2 / total)
    return {
        "count": successes,
        "n": total,
        "rate": p,
        "wilson_95": [max(0, center - half), min(1, center + half)],
    }


def summarise(rows):
    pos = [r for r in rows if r["expected"]]
    neg = [r for r in rows if not r["expected"]]
    ms = sorted(r["milliseconds"] for r in rows)
    ranks = [r["gold_rank"] for r in pos]
    return {
        "retention": proportion(sum(r["correct"] for r in pos), len(pos)),
        "false_refusal": proportion(sum(not r["selected"] for r in pos), len(pos)),
        "supported_wrong_evidence": sum(bool(r["selected"]) and not r["correct"] for r in pos),
        "rejection": proportion(sum(r["correct"] for r in neg), len(neg)),
        "false_acceptance": proportion(sum(not r["correct"] for r in neg), len(neg)),
        "candidate_mrr": sum(1 / n for n in ranks if n) / len(pos),
        "candidate_recall_at_5": proportion(sum(bool(n and n <= 5) for n in ranks), len(pos)),
        "citation_count": sum(r["citation_count"] for r in rows),
        "valid_citation_count": sum(r["valid_citations"] for r in rows),
        "retrieval_median_ms": statistics.median(ms),
        "retrieval_p95_ms": ms[math.ceil(0.95 * len(ms)) - 1],
        "recovery_count": sum(r["recovered"] for r in rows),
    }


def load(data, split):
    manifest = json.loads((data / "manifest.json").read_text())
    for name, digest in manifest["sha256"].items():
        p = Path(name)
        source = data / p.name if p.parent.name == "phase-b3" else ROOT / p
        if hashlib.sha256(source.read_bytes()).hexdigest() != digest:
            raise ValueError(f"Frozen input changed: {name}")
    if split != "instructor":
        return json.loads((data / f"{split}.json").read_text())
    original = json.loads((ROOT / "docs/rag/phase-b2/evaluation-manifest.json").read_text())
    return [
        {
            "id": f"demo-{q['n']:02}",
            "q": q["q"],
            "kind": q["kind"],
            "lang": q["lang"],
            "scope": "all",
            "gold": (
                None
                if q["expect"] == "refuse"
                else q["expect"]
                if q["expect"].startswith("page ")
                else f"{q['expect']}-{q['lang']}"
            ),
        }
        for q in original["instructor_questions"]
    ]


class MeasuredRetriever(HybridRetriever):
    """Measures real retrieve once. Candidate ranking is reconstructed separately for scoring."""

    async def measure(self, question, records):
        from services.api.retrieval import page_reference, retrieval_documents

        start = time.perf_counter()
        selected = await self.retrieve(question, records)
        ms = (time.perf_counter() - start) * 1000
        if page_reference(question)[0] is not None:
            return selected, [e.block.id for e in selected], ms, False
        ranked = await hybrid_rank(question, retrieval_documents(records), self.index, k=self.k)
        return selected, ranked.ids, ms, getattr(ranked, "recovered", False)


async def evaluate(cases, data, sessions):
    from services.api.retrieval import retrieval_documents

    books = {}
    # Synthetic scopes: conflict.json, plus an optional held-out-only passages.json whose
    # items join scope "fresh" and their own group. Citation checks need a book revision.
    extra: dict[str, list] = {}
    items = [{**i, "group": "conflict"} for i in json.loads((data / "conflict.json").read_text())]
    if (data / "passages.json").exists():
        items += json.loads((data / "passages.json").read_text())
    for n, item in enumerate(items, 1):
        page = SimpleNamespace(id=item["id"], printed_page_label=str(n), original_text=item["text"])
        block = SimpleNamespace(
            id=item["id"], kind="paragraph", span_start=0, span_end=len(item["text"])
        )
        record = Evidence(None, None, page, block)
        for name in {item["group"], "fresh" if item["group"] != "conflict" else "conflict"}:
            extra.setdefault(name, []).append(record)
    tutor = DeterministicTutor()
    cached = json.loads((ROOT / "docs/rag/phase-b2/live-results.json").read_text())
    cached = {r["id"]: r["answer"] for r in cached["rows"] if r.get("answer")}
    from services.api.schemas import Answer

    rows = []
    retriever = MeasuredRetriever(VectorIndex(HashEmbedder()), k=2)
    with sessions() as db:
        for lang, (book_id, _, _) in BOOK.items():
            revision = db.scalar(select(RevisionRow).where(RevisionRow.book_id == book_id))
            chapters = db.scalars(
                select(ChapterRow.id).where(ChapterRow.revision_id == revision.id)
            ).all()
            books[lang] = revision, chapters, evidence(db, revision, chapters)
            await retriever.index.ensure(retrieval_documents(books[lang][2]))
        for records in extra.values():
            await retriever.index.ensure(retrieval_documents(records))
        for case in cases:
            lang = case.get("lang", "bn")
            revision, chapters, records = books[lang]
            scope_name = case["scope"]
            if scope_name in extra:
                eligible = extra[scope_name]
            else:
                if scope_name != "all":
                    chapters = [c for c in chapters if c.endswith("-" + scope_name)]
                eligible = [e for e in records if e.chapter.id in chapters]
            keys = {e.block.id: e for e in eligible}
            gold = case["gold"]

            def topic(record):
                if scope_name in extra:
                    return record.page.id
                if gold and gold.startswith("page "):
                    return f"page {record.page.printed_page_label}"
                return pages_for(lang)[record.page.pdf_page_index]["topic"] + "-" + lang

            selected, ranked, ms, recovered = await retriever.measure(case["q"], eligible)
            selected_topics = list(dict.fromkeys(topic(e) for e in selected))
            ranked_topics = list(dict.fromkeys(topic(keys[i]) for i in ranked if i in keys))
            correct = gold in selected_topics if gold else not selected
            count, valid = 0, 0
            if selected and scope_name not in extra:
                candidate = await tutor.generate(case["q"], lang, selected)
                count = len(candidate.citations)
                valid = len(
                    verify_answer(candidate, selected, scope_for(revision, chapters)).citations
                )
            replay = None
            if case["id"] in cached:
                old = Answer.model_validate(cached[case["id"]])
                verify_answer(old, eligible, scope_for(revision, chapters))
                replay = set(c.id for c in old.citations) <= {e.block.citation_id for e in selected}
            rows.append(
                {
                    "id": case["id"],
                    "kind": case["kind"],
                    "expected": gold,
                    "correct": correct,
                    "selected": selected_topics,
                    "ranked_top5": ranked_topics[:5],
                    "gold_rank": ranked_topics.index(gold) + 1 if gold in ranked_topics else None,
                    "milliseconds": ms,
                    "recovered": recovered,
                    "citation_count": count,
                    "valid_citations": valid,
                    "cached_citations_still_retrieved": replay,
                }
            )
    return {"summary": summarise(rows), "rows": rows}


def main():
    from services.api import sources
    from services.api.db import make_sessions

    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--data", type=Path, default=DATA)
    parser.add_argument("--split", choices=["development", "held-out", "instructor"], required=True)
    parser.add_argument("--blob-dir", type=Path, required=True)
    parser.add_argument("--out", type=Path, required=True)
    args = parser.parse_args()
    sources.BLOB_DIR = args.blob_dir
    sessions = make_sessions(DATABASE + "?options=-c%20default_transaction_read_only%3Don")
    validate_sources(sessions)
    result = asyncio.run(evaluate(load(args.data, args.split), args.data, sessions))
    args.out.write_text(json.dumps(result, ensure_ascii=False, indent=2) + "\n")
    print(json.dumps(result["summary"], indent=2))


if __name__ == "__main__":
    main()
