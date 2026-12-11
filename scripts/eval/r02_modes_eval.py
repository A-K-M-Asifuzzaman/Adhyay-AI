"""R-02: the seven learning modes on real NCTB pages (development split). Local only.

    python -m scripts.eval.r02_modes_eval --database-url URL --qdrant-url URL --blobs DIR \
        --model QWEN --reranker BGE --entailment NLI --out FILE

Every development question expected to be answered runs once per mode through the served
turn (services.api.tutor.answer_turn). Recorded per mode: how often a verified study block
came back, its item kinds and counts (no textbook text), and for Test Me whether a correct and
a wrong reply are graded as such. verify_answer re-checks each block against the stored pages.
"""

import argparse
import asyncio
import json
from collections import Counter, defaultdict
from pathlib import Path

from scripts.eval.r02_eval import Books, hold, load

MODES = ("explain_simply", "deep_dive", "step_by_step", "guide_me", "summarize", "test_me",
         "correct_understanding")  # fmt: skip


async def run(a):
    from qdrant_client import QdrantClient

    from services.api import sources
    from services.api.corpus_retrieval import SharedCorpusIndex
    from services.api.cross_encoder import LocalCrossEncoder
    from services.api.db import make_sessions
    from services.api.entailment import LocalEntailment
    from services.api.grounding import DeterministicTutor, verify_answer
    from services.api.modes import _fill, _slot
    from services.api.multilingual_index import LocalQwenEmbedder, VersionedIndex
    from services.api.multilingual_rag import MultilingualRetriever
    from services.api.reader import scope_for
    from services.api.tutor import answer_turn

    sources.BLOB_DIR = a.blobs
    embedder = LocalQwenEmbedder(a.model, "cpu")
    retriever = MultilingualRetriever(
        SharedCorpusIndex(QdrantClient(url=a.qdrant_url, prefer_grpc=True), embedder.spec,
                          VersionedIndex(embedder, embedder.spec)),
        reranker=LocalCrossEncoder(a.reranker, device="mps"),
        entailment=LocalEntailment(a.entailment, device="mps"),
    )  # fmt: skip
    stats = defaultdict(
        lambda: {"turns": 0, "study": 0, "verified": 0, "on_gold": 0, "items": Counter()}
    )
    grading = Counter()
    with make_sessions(a.database_url)() as db:
        books = Books(db)
        if a.suite == "r03":  # R-03: the fresh suite's single questions, both splits
            from scripts.eval import r03_eval

            rows = [r for sp in ("dev", "holdout") for r in r03_eval.load(sp)
                    if r["category"] == "single"]  # fmt: skip
        else:
            rows = [r for r in load("dev") if r["expect"] == "answer" and not r["follow_up_of"]]
        hold(db, books, rows)
        for row in rows:
            r, chapters, records = books.scope(row)
            scope = scope_for(r, chapters)
            lang = "en" if row["lang"] == "en" else "bn"
            for mode in MODES:
                answer, _, _ = await answer_turn(retriever, DeterministicTutor(), row["question"],
                                                 lang, records, (), scope, mode=mode)  # fmt: skip
                s = stats[mode]
                s["turns"] += 1
                gold = {int(p) for p in row["parts"].split("|")}
                s["on_gold"] += bool(answer.citations) and all(
                    c.pdf_page_index in gold for c in answer.citations[:1]
                )
                if answer.study is None:
                    continue
                s["study"] += 1
                s["items"].update(i.kind for i in answer.study.items)
                verify_answer(answer, records, scope)  # raises if any item is unsupported
                s["verified"] += 1
                q = next((i for i in answer.study.items if i.template == "question"), None)
                if mode == "test_me" and q is not None:
                    quote = next(c.quote for c in answer.citations if c.id == q.citation_ids[0])
                    expected, _ = _fill(_slot(q, lang), quote)
                    ids = {c.source_chunk_id for c in answer.citations}
                    prior = [e for e in records if e.block.id in ids]
                    for reply, want in ((expected, "correct"), ("xyz", "incorrect")):
                        graded, _, _ = await answer_turn(
                            retriever, DeterministicTutor(), reply, lang, records, prior, scope,
                            mode="test_me", prior_answer=answer,
                        )  # fmt: skip
                        verify_answer(graded, records, scope)
                        grading[(want, graded.study.items[0].template == want)] += 1
    return {
        "questions": len(rows),
        "modes": {m: s | {"items": dict(s["items"])} for m, s in stats.items()},
        "test_me_grading": {f"{w} reply graded {w}": n for (w, ok), n in grading.items() if ok}
        | {f"{w} reply misgraded": n for (w, ok), n in grading.items() if not ok},
    }


def main():
    p = argparse.ArgumentParser()
    p.add_argument("--database-url", required=True)
    p.add_argument("--suite", default="r02", choices=("r02", "r03"))
    p.add_argument("--qdrant-url", required=True)
    for name in ("blobs", "model", "reranker", "entailment", "out"):
        p.add_argument(f"--{name}", type=Path, required=True)
    a = p.parse_args()
    result = asyncio.run(run(a))
    a.out.write_text(json.dumps(result, ensure_ascii=False, indent=1) + "\n")
    print(json.dumps(result, ensure_ascii=False, indent=1))


if __name__ == "__main__":
    main()
