"""R-01: the full AI Teacher pipeline on the F-02 no-answer questions (pages "-"), which the N-01
retrieval-only run (score floor alone) accepted 46/75 times. Measurement only: these sets are
consumed and nothing is tuned on them.

    python -m scripts.eval.r01_no_answer --database-url URL --blobs DIR --model QWEN \
        --reranker BGE --entailment NLI --out FILE
"""

import argparse
import asyncio
import csv
import json
from pathlib import Path

from services.api import sources
from services.api.db import make_sessions
from services.api.grounding import DeterministicTutor
from services.api.reader import scope_for
from scripts.eval.f02_retrieval import authorized_books

SETS = {
    "development": [("docs/v2/f02/questions.tsv", {"calibration", "development"})],
    "holdout": [("docs/v2/f02/questions.tsv", {"frozen"})]
    + [(f"docs/v2/f02/holdout{n}.tsv", None) for n in (2, 3, 4)],
}


async def run(a):
    from services.api.cross_encoder import LocalCrossEncoder
    from services.api.entailment import LocalEntailment
    from services.api.multilingual_index import LocalQwenEmbedder, VersionedIndex
    from services.api.multilingual_rag import MultilingualRetriever, licensed_documents
    from services.api.tutor import answer_turn

    sources.BLOB_DIR = a.blobs
    out = {}
    with make_sessions(a.database_url)() as db:
        library = authorized_books(db)
        embedder = LocalQwenEmbedder(a.model, "cpu")
        retriever = MultilingualRetriever(
            VersionedIndex(embedder, embedder.spec),
            reranker=LocalCrossEncoder(a.reranker, device="cpu"),
            entailment=LocalEntailment(a.entailment, device="cpu"),
        )
        for _, _, records in library.values():
            await retriever.index.ensure(licensed_documents(records))
        for split, files in SETS.items():
            rows = []
            for path, keep in files:
                for row in csv.DictReader(open(path), delimiter="\t"):
                    if row["pages"] != "-" or (keep and row["split"] not in keep):
                        continue
                    for lang in ("en", "bn", "banglish"):
                        book = "en" if lang == "en" else "bn"
                        r, _, records = library[book]
                        selected = [e for e in records if e.chapter.id.endswith("-" + row["scope"])]
                        if not selected:
                            continue
                        scope = scope_for(r, list(dict.fromkeys(e.chapter.id for e in selected)))
                        answer, plan, _ = await answer_turn(
                            retriever, DeterministicTutor(), row[lang], book, selected, (), scope
                        )
                        rows.append({"lang": lang, "category": row["category"],
                                     "answered": answer.answer_status in ("grounded", "partial"),
                                     "correction": plan.misconception, "question": row[lang],
                                     "cited": [c.quote[:160] for c in answer.citations]})  # fmt: skip
            out[split] = {
                "no_answer_questions": len(rows),
                "answered": sum(r["answered"] for r in rows),
                "answered_as_correction": sum(r["answered"] and r["correction"] for r in rows),
                "abstained": sum(not r["answered"] for r in rows),
                # R-02 analysis: the false premises answered without the correction label.
                "missed_corrections": [
                    {k: r[k] for k in ("lang", "question", "cited")}
                    for r in rows
                    if r["category"] == "premise" and r["answered"] and not r["correction"]
                ],
                "by_language": {
                    lang: f"{sum(not r['answered'] for r in rows if r['lang'] == lang)}/"
                    f"{sum(r['lang'] == lang for r in rows)} abstained"
                    for lang in ("en", "bn", "banglish")
                },
                "by_category": {
                    c: f"{sum(not r['answered'] for r in rows if r['category'] == c)}/"
                    f"{sum(r['category'] == c for r in rows)} abstained"
                    for c in sorted({r["category"] for r in rows})
                },
            }
    return out


def main():
    p = argparse.ArgumentParser()
    p.add_argument("--database-url", required=True)
    for name in ("blobs", "model", "reranker", "entailment", "out"):
        p.add_argument(f"--{name}", type=Path, required=True)
    a = p.parse_args()
    result = asyncio.run(run(a))
    a.out.write_text(json.dumps(result, ensure_ascii=False, indent=1) + "\n")
    print(json.dumps(result, ensure_ascii=False, indent=1))


if __name__ == "__main__":
    main()
