"""R-01: the full AI Teacher pipeline on the frozen R-01 suite (docs/v2/r01). No network.

    python -m scripts.eval.r01_eval --database-url URL --blobs DIR --model QWEN --reranker BGE \
        --entailment NLI --split dev --out FILE [--device cpu]

Each question runs as a tutor turn does (services.api.tutor.create_turn, non-live path): the
retrieval plan over the chapter scope, the extractive answer (or the misconception correction),
then citation verification against the stored pages. Follow-ups carry the previous turn's
evidence. Scoring follows EVALUATION-PROTOCOL.md; it is automatic, with no human judge.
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

from services.api import sources
from services.api.db import make_sessions
from services.api.grounding import DeterministicTutor, verify_answer
from services.api.multilingual_rag import RetrievalResult
from services.api.reader import scope_for
from scripts.eval.f02_retrieval import authorized_books

SUITE = Path("docs/v2/r01/questions-v1.tsv")


def load(split):
    with SUITE.open() as f:
        return [r for r in csv.DictReader(f, delimiter="\t") if r["split"] == split]


async def turn(retriever, row, library, prior):
    """One AI Teacher turn, as served (non-live path)."""
    from services.api.tutor import answer_turn

    lang = "en" if row["lang"] == "en" else "bn"
    r, _, records = library[lang]
    selected = [e for e in records if e.chapter.id.endswith("-" + row["scope"])]
    scope = scope_for(r, list(dict.fromkeys(e.chapter.id for e in selected)))
    t0 = perf_counter()
    answer, plan, _ = await answer_turn(
        retriever, DeterministicTutor(), row["question"], lang, selected, prior, scope
    )
    ms = (perf_counter() - t0) * 1000
    by_block = {e.block.id: e for e in selected}
    return answer, plan, ms, by_block


def score(row, answer, plan: RetrievalResult, by_block):
    parts = row["parts"].split("|") if row["parts"] != "-" else []
    covered = [p for p in parts if p != "-"]
    cited = [c.printed_page_label for c in answer.citations]
    answered = answer.answer_status in ("grounded", "partial")
    # R-03: a recognised follow-up answers from the previous evidence without a retrieval plan.
    order = plan.ranked if plan is not None else [c.source_chunk_id for c in answer.citations]
    ranked = list(
        dict.fromkeys(by_block[i].page.printed_page_label for i in order if i in by_block)
    )
    gold = set(covered)
    first = next((i for i, p in enumerate(ranked) if p in gold), None)
    hit_parts = sum(p in cited for p in covered)
    on_gold = all(p in gold for p in cited)
    expect = row["expect"]
    if expect == "abstain":
        correct = not answered
    elif expect == "partial":
        correct = answer.answer_status == "partial" and hit_parts == len(covered) and on_gold
    elif expect == "correct":
        correct = answered and plan is not None and plan.misconception and hit_parts == len(covered)
    else:
        correct = answered and on_gold and hit_parts == len(covered)
    return {
        "id": row["id"], "lang": row["lang"], "category": row["category"], "expect": expect,
        "status": answer.answer_status, "cited": cited, "gold": sorted(gold),
        "parts": len(covered), "parts_cited": hit_parts, "first_gold_rank": first,
        "misconception": bool(plan and plan.misconception), "correct": correct,
        "answered": answered,
        "unsupported_claims": sum(
            any(c.printed_page_label not in gold for c in answer.citations if c.id in cl.citation_ids)
            for cl in answer.claims
        ) if gold else len(answer.claims),
        "claims": len(answer.claims), "stages": list(plan.stages) if plan else ["follow_up"],
    }  # fmt: skip


def summary(rows):
    def rate(xs):
        return round(sum(xs) / len(xs), 3) if xs else None

    ans = [r for r in rows if r["expect"] in ("answer", "partial", "correct")]
    multi = [r for r in rows if r["parts"] >= 2 or r["category"] == "partial"]
    neg = [r for r in rows if r["expect"] == "abstain"]
    return {
        "questions": len(rows),
        "correct": rate([r["correct"] for r in rows]),
        "recall@1": rate([r["first_gold_rank"] == 0 for r in ans]),
        "recall@5": rate([r["first_gold_rank"] is not None and r["first_gold_rank"] < 5 for r in ans]),
        "part_coverage": rate([r["parts_cited"] / r["parts"] for r in multi if r["parts"]]),
        "correct_abstention": rate([not r["answered"] for r in neg]),
        "false_answers": sum(r["answered"] for r in neg),
        "unnecessary_refusals": sum(not r["answered"] for r in ans),
        "unsupported_claim_rate": rate(
            [r["unsupported_claims"] / r["claims"] for r in ans if r["claims"]]
        ),
    }  # fmt: skip


def pct(xs, p):
    xs = sorted(xs)
    return round(xs[min(len(xs) - 1, math.ceil(p / 100 * len(xs)) - 1)], 1) if xs else None


async def run(a):
    from services.api.cross_encoder import LocalCrossEncoder
    from services.api.entailment import LocalEntailment
    from services.api.multilingual_index import LocalQwenEmbedder, VersionedIndex
    from services.api.multilingual_rag import MultilingualRetriever, licensed_documents

    sources.BLOB_DIR = a.blobs
    with make_sessions(a.database_url)() as db:
        library = authorized_books(db)
        embedder = LocalQwenEmbedder(a.model, "cpu")
        retriever = MultilingualRetriever(
            VersionedIndex(embedder, embedder.spec),
            reranker=LocalCrossEncoder(a.reranker, device=a.device),
            entailment=LocalEntailment(a.entailment, device=a.device) if a.entailment else None,
        )
        for _, _, records in library.values():
            await retriever.index.ensure(licensed_documents(records))
        rows, ms, evidence_of, valid = [], [], {}, 0
        for row in load(a.split):
            prior = evidence_of.get(row["follow_up_of"], ()) if row["follow_up_of"] else ()
            answer, plan, took, by_block = await turn(retriever, row, library, prior)
            r, _, records = library["en" if row["lang"] == "en" else "bn"]
            evidence_of[row["id"]] = [
                by_block[c.source_chunk_id]
                for c in answer.citations
                if c.source_chunk_id in by_block
            ]
            # The server's own check, again: every citation must still match the stored page.
            selected = [e for e in records if e.chapter.id.endswith("-" + row["scope"])]
            try:
                verify_answer(
                    answer, selected, scope_for(r, list({e.chapter.id for e in selected}))
                )
                valid += len(answer.citations)
            except ValueError:
                pass
            rows.append(score(row, answer, plan, by_block) | {"ms": round(took, 1)})
            ms.append(took)
    cites = sum(len(r["cited"]) for r in rows)
    groups = defaultdict(list)
    for r in rows:
        groups[f"lang:{r['lang']}"].append(r)
        groups[f"category:{r['category']}"].append(r)
    return {
        "suite_sha256": hashlib.sha256(SUITE.read_bytes()).hexdigest(), "split": a.split,
        "all": summary(rows) | {"citation_validity": round(valid / cites, 3) if cites else None,
                                "citations": cites},
        "slices": {k: summary(v) for k, v in sorted(groups.items())},
        "latency_ms": {"p50": pct(ms, 50), "p95": pct(ms, 95)},
        "peak_rss_gb": round(resource.getrusage(resource.RUSAGE_SELF).ru_maxrss / 1e9, 2),
        "rows": rows,
    }  # fmt: skip


def main():
    p = argparse.ArgumentParser()
    p.add_argument("--database-url", required=True)
    for name in ("blobs", "model", "reranker", "out"):
        p.add_argument(f"--{name}", type=Path, required=True)
    p.add_argument("--entailment", type=Path)
    p.add_argument("--split", choices=("dev", "holdout"), required=True)
    p.add_argument("--device", default="cpu", choices=("cpu", "mps"))
    a = p.parse_args()
    if a.split == "holdout" and not a.out.name.startswith("holdout"):
        raise SystemExit("holdout results go to a holdout-*.json file: run it once, at the end")
    result = asyncio.run(run(a))
    a.out.write_text(json.dumps(result, ensure_ascii=False, indent=1) + "\n")
    print(json.dumps(result["all"], indent=1))


if __name__ == "__main__":
    main()
