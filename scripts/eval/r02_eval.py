"""R-02: the full AI Teacher turn on real NCTB textbook pages (docs/v2/r02). Local only.

    python -m scripts.eval.r02_eval --database-url URL --qdrant-url URL --blobs DIR --model QWEN \
        --reranker BGE --entailment NLI --split dev --out FILE

Each question runs as a served tutor turn (services.api.tutor.answer_turn, non-live, explain
mode) over the stored pages of its book in the library database, scoped to the chapters a
learner would open (EVALUATION-PROTOCOL.md). Dense vectors come from the verified library
collection; nothing leaves the machine. Every citation is verified against the stored page.
"""

import argparse
import asyncio
import csv
import hashlib
import json
import math
import resource
from collections import defaultdict
from pathlib import Path
from time import perf_counter

from sqlalchemy import select

SUITE = Path("docs/v2/r02/real-questions-v1.tsv")


def load(split):
    with SUITE.open() as f:
        return [r for r in csv.DictReader(f, delimiter="\t") if r["split"] == split]


class Books:
    """Real library books, only those with a basis for local processing (as when indexed)."""

    def __init__(self, db):
        self.db, self.cache = db, {}

    def revision(self, sha12):
        from services.api import content_policy
        from services.api.sources import RevisionRow

        r = self.db.scalars(
            select(RevisionRow).where(RevisionRow.source_sha256.startswith(sha12))
        ).one()
        local = content_policy.basis("official_pdf", "local_processing")
        if not (
            r.source_kind == "official_pdf"
            and r.technical_status == "technically_validated"
            and local == content_policy.LEARNER_COPY
        ):
            raise ValueError(f"{sha12}: no basis for local processing")
        return r

    def scope(self, row):
        """(revision, chapter ids, evidence records) for a question's learner scope."""
        from services.api.reader import evidence
        from services.api.sources import ChapterRow, PageRow

        r = self.revision(row["book_sha12"])
        pages = [int(p) for p in row["scope_pages"].split(",")]
        chapters = list(
            self.db.scalars(
                select(ChapterRow)
                .where(ChapterRow.revision_id == r.id)
                .order_by(ChapterRow.ordinal)
            )
        )
        holding = list(dict.fromkeys(
            self.db.scalars(select(PageRow.chapter_id).where(
                PageRow.revision_id == r.id, PageRow.pdf_page_index.in_(pages)))
        ))  # fmt: skip
        order = [c.id for c in chapters]
        first = min(order.index(c) for c in holding)
        extra = order[first + 1 :] + order[:first][::-1]
        chosen = sorted((holding + [c for c in extra if c not in holding])[:3], key=order.index)
        key = (r.id, tuple(chosen))
        if key not in self.cache:
            self.cache[key] = evidence(self.db, r, chosen)
        return r, chosen, self.cache[key]


LEARNER = "r02-evaluation-learner"


def hold(db, books, rows):
    """Run as a learner who has added these books to their library (content policy: learner
    copy). The rows are flushed, never committed: the session rolls back when it closes."""
    from datetime import datetime, timezone

    from services.api.library import LibraryRow

    db.info["learner"] = LEARNER
    for sha12 in sorted({r["book_sha12"] for r in rows}):
        r = books.revision(sha12)
        db.add(LibraryRow(uid=LEARNER, book_id=r.book_id, source_sha256=r.source_sha256,
                          added_at=datetime.now(timezone.utc)))  # fmt: skip
    db.flush()


def score(row, answer, plan):
    gold = [int(p) for p in row["parts"].split("|")] if row["parts"] != "-" else []
    cited = [c.pdf_page_index for c in answer.citations]
    answered = answer.answer_status in ("grounded", "partial")
    covered = sum(p in cited for p in gold) if gold else 0
    on_gold = all(p in gold for p in cited)
    misconception = bool(plan is not None and plan.misconception)
    expect = row["expect"]
    if expect == "abstain":
        correct = not answered
    elif expect == "correct":
        correct = answered and misconception and covered == len(gold)
    else:
        correct = answered and on_gold and covered == len(gold) and not misconception
    return {
        "id": row["id"], "lang": row["lang"], "category": row["category"], "expect": expect,
        "status": answer.answer_status, "cited": cited, "gold": gold, "parts": len(gold),
        "parts_cited": covered, "on_gold": on_gold, "misconception": misconception,
        "answered": answered, "correct": correct,
        "stages": list(plan.stages) if plan is not None else [],
    }  # fmt: skip


def summary(rows):
    def rate(xs):
        return round(sum(xs) / len(xs), 3) if xs else None

    ans = [r for r in rows if r["expect"] in ("answer", "correct")]
    neg = [r for r in rows if r["expect"] == "abstain"]
    multi = [r for r in rows if r["parts"] >= 2]
    fp = [r for r in rows if r["category"] == "false_premise"]
    valid = [r for r in rows if r["expect"] == "answer"]
    return {
        "questions": len(rows),
        "correct": rate([r["correct"] for r in rows]),
        "answered_on_gold": rate([r["answered"] and r["on_gold"] and r["parts_cited"] == r["parts"]
                                  for r in ans]),
        "part_coverage": rate([r["parts_cited"] / r["parts"] for r in multi]),
        "correct_abstention": rate([not r["answered"] for r in neg]),
        # I-01A: the denominator is small; always show it next to the rate.
        "correct_abstention_count": f"{sum(not r['answered'] for r in neg)}/{len(neg)}",
        "unnecessary_refusals_of": len(ans),
        "false_answers": sum(r["answered"] for r in neg),
        "unnecessary_refusals": sum(not r["answered"] for r in ans),
        "correction_labels": f"{sum(r['misconception'] and r['answered'] for r in fp)}/{len(fp)}",
        "false_corrections": sum(r["misconception"] for r in valid),
    }  # fmt: skip


def pct(xs, p):
    xs = sorted(xs)
    return round(xs[min(len(xs) - 1, math.ceil(p / 100 * len(xs)) - 1)], 1) if xs else None


async def run(a):
    from qdrant_client import QdrantClient

    from services.api.corpus_retrieval import SharedCorpusIndex
    from services.api.cross_encoder import LocalCrossEncoder
    from services.api.db import make_sessions
    from services.api.entailment import LocalEntailment
    from services.api.grounding import DeterministicTutor, verify_answer
    from services.api.multilingual_index import LocalQwenEmbedder, VersionedIndex
    from services.api.multilingual_rag import MultilingualRetriever
    from services.api.reader import scope_for
    from services.api.tutor import answer_turn

    from services.api import sources

    sources.BLOB_DIR = a.blobs  # the library's PDFs: every citation checks its file's SHA-256
    client = QdrantClient(url=a.qdrant_url, prefer_grpc=True, timeout=120)
    embedder = LocalQwenEmbedder(a.model, "cpu")
    index = SharedCorpusIndex(client, embedder.spec, VersionedIndex(embedder, embedder.spec))
    retriever = MultilingualRetriever(
        index,
        reranker=LocalCrossEncoder(a.reranker, device=a.device),
        entailment=LocalEntailment(a.entailment, device=a.device) if a.entailment else None,
    )
    rows, ms, prior_of, valid, cites = [], [], {}, 0, 0
    with make_sessions(a.database_url)() as db:
        books = Books(db)
        hold(db, books, load(a.split))
        for row in load(a.split):
            r, chapters, records = books.scope(row)
            scope = scope_for(r, chapters)
            language = "en" if row["lang"] == "en" else "bn"
            prior = prior_of.get(row["follow_up_of"], ()) if row["follow_up_of"] else ()
            t0 = perf_counter()
            answer, plan, _ = await answer_turn(
                retriever, DeterministicTutor(), row["question"], language, records, prior, scope
            )
            took = (perf_counter() - t0) * 1000
            ids = {c.source_chunk_id for c in answer.citations}
            prior_of[row["id"]] = [e for e in records if e.block.id in ids]
            try:  # the server's own check, again, against the stored pages
                verify_answer(answer, records, scope)
                valid += len(answer.citations)
            except ValueError:
                pass
            cites += len(answer.citations)
            rows.append(
                score(row, answer, plan) | {"ms": round(took, 1), "scope_blocks": len(records)}
            )
            ms.append(took)
            print(row["id"], rows[-1]["correct"], rows[-1]["status"], rows[-1]["cited"], flush=True)
    groups = defaultdict(list)
    for r in rows:
        groups[f"lang:{r['lang']}"].append(r)
        groups[f"category:{r['category']}"].append(r)
    return {
        "suite_sha256": hashlib.sha256(SUITE.read_bytes()).hexdigest(), "split": a.split,
        "all": summary(rows) | {"citation_validity": round(valid / cites, 3) if cites else None,
                                "citations": cites},
        "slices": {k: summary(v) for k, v in sorted(groups.items())},
        "latency_ms": {"p50": pct(ms, 50), "p95": pct(ms, 95), "max": pct(ms, 100)},
        "peak_rss_gb": round(resource.getrusage(resource.RUSAGE_SELF).ru_maxrss / 1e9, 2),
        "rows": rows,
    }  # fmt: skip


def main():
    p = argparse.ArgumentParser()
    p.add_argument("--database-url", required=True)
    p.add_argument("--qdrant-url", required=True)
    for name in ("blobs", "model", "reranker", "out"):
        p.add_argument(f"--{name}", type=Path, required=True)
    p.add_argument("--entailment", type=Path)
    p.add_argument("--split", choices=("dev", "holdout"), required=True)
    p.add_argument("--device", default="mps", choices=("cpu", "mps"))
    a = p.parse_args()
    if a.split == "holdout" and not a.out.name.startswith("holdout"):
        raise SystemExit("holdout results go to a holdout-*.json file: run it once, at the end")
    result = asyncio.run(run(a))
    a.out.write_text(json.dumps(result, ensure_ascii=False, indent=1) + "\n")
    print(json.dumps(result["all"], indent=1))


if __name__ == "__main__":
    main()
