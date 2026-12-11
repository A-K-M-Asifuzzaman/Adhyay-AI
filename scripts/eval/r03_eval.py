"""R-03: the fresh real-textbook suite through the full AI Teacher turn, learning modes and
multi-turn conversations included (docs/v2/r03). Local only.

    python -m scripts.eval.r03_eval --database-url URL --qdrant-url URL --blobs DIR \
        --model QWEN --reranker BGE --entailment NLI --split dev --out FILE

The R-02 harness (scripts/eval/r02_eval.py: learner who holds the books, rolled back; every
citation verified against the stored page) with each row's mode, the previous turn's answer
for follow-ups, and the mode checks of EVALUATION-PROTOCOL.md.
"""

import argparse
import asyncio
import csv
import hashlib
import json
from collections import defaultdict
from pathlib import Path
from time import perf_counter

from scripts.eval import r02_eval

SUITE = Path("docs/v2/r03/fresh-questions-v1.tsv")
BN_DIGITS = str.maketrans("০১২৩৪৫৬৭৮৯", "0123456789")


def load(split):
    with SUITE.open() as f:
        return [r for r in csv.DictReader(f, delimiter="\t") if r["split"] == split]


def mode_check(check: str, answer, gold: list[int]) -> bool:
    """The protocol's per-mode check on a served answer."""
    s = answer.study
    if not check:
        return True
    name, _, value = check.partition(":")
    if s is None:
        return False
    pages = {c.id: c.pdf_page_index for c in answer.citations}
    cited = [pages[c] for i in s.items for c in i.citation_ids if c in pages]
    on_gold = not gold or all(p in gold for p in cited)
    items = s.items
    if name == "study":
        return items[0].kind == value and on_gold
    if name == "items":
        return len(items) >= int(value) and on_gold
    if name == "reveal":
        return s.reveal == value and (value != "on_request" or items[-1].kind == "hint")
    if name == "hints":
        return sum(i.kind == "hint" for i in items) == int(value) and items[-1].kind == "hint"
    if name == "question":
        return items[0].template == "question"
    if name == "graded":
        return items[0].template == value
    if name == "verdict":
        return items[0].template == value
    if name == "math":
        return items[-1].kind == "math_answer" and value in items[-1].text.translate(BN_DIGITS)
    raise ValueError(f"unknown check {check}")


def score(row, answer, plan, ms):
    base = r02_eval.score(row | {"expect": "answer" if row["expect"] == "mode" else row["expect"]},
                          answer, plan)  # fmt: skip
    if row["expect"] == "mode":
        gold = base["gold"]
        grounded = not gold or (base["answered"] and base["on_gold"]
                                and base["parts_cited"] == len(gold))  # fmt: skip
        ok = mode_check(row["check"], answer, gold)
        base |= {"expect": "mode", "check": row["check"], "check_ok": ok,
                 "correct": grounded and ok}  # fmt: skip
    return base | {"mode": row["mode"], "ms": round(ms, 1)}


def summary(rows):
    plain = [r for r in rows if r["expect"] != "mode"]
    modes = [r for r in rows if r["expect"] == "mode"]
    out = r02_eval.summary(plain) if plain else {}
    out["questions"] = len(rows)
    out["correct"] = round(sum(r["correct"] for r in rows) / len(rows), 3) if rows else None
    if modes:
        out["mode_turns"] = len(modes)
        out["mode_checks_passed"] = f"{sum(r['check_ok'] for r in modes)}/{len(modes)}"
        out["mode_turns_correct"] = f"{sum(r['correct'] for r in modes)}/{len(modes)}"
    return out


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
        SharedCorpusIndex(QdrantClient(url=a.qdrant_url, prefer_grpc=True, timeout=120),
                          embedder.spec, VersionedIndex(embedder, embedder.spec)),
        reranker=LocalCrossEncoder(a.reranker, device=a.device),
        entailment=LocalEntailment(a.entailment, device=a.device),
    )  # fmt: skip
    rows, ms, evidence_of, answer_of, valid, cites = [], [], {}, {}, 0, 0
    suite = load(a.split)
    with make_sessions(a.database_url)() as db:
        books = r02_eval.Books(db)
        r02_eval.hold(db, books, suite)
        for row in suite:
            r, chapters, records = books.scope(row)
            scope = scope_for(r, chapters)
            language = "en" if row["lang"] == "en" else "bn"
            prior = evidence_of.get(row["follow_up_of"], ()) if row["follow_up_of"] else ()
            prior_answer = answer_of.get(row["follow_up_of"]) if row["follow_up_of"] else None
            question = row["question"]
            if question == "@answer":  # reply with the blank's own term (protocol)
                q = next(i for i in prior_answer.study.items if i.template == "question")
                quote = next(c.quote for c in prior_answer.citations if c.id == q.citation_ids[0])
                question = _fill(_slot(q, language), quote)[0]
            t0 = perf_counter()
            answer, plan, _ = await answer_turn(
                retriever, DeterministicTutor(), question, language, records, prior, scope,
                mode=row["mode"], prior_answer=prior_answer,
            )  # fmt: skip
            took = (perf_counter() - t0) * 1000
            ids = {c.source_chunk_id for c in answer.citations}
            evidence_of[row["id"]] = [e for e in records if e.block.id in ids]
            answer_of[row["id"]] = answer
            try:
                verify_answer(answer, records, scope)
                valid += len(answer.citations)
            except ValueError:
                pass
            cites += len(answer.citations)
            rows.append(score(row, answer, plan, took) | {"lang": row["lang"]})
            ms.append(took)
            print(row["id"], rows[-1]["correct"], answer.answer_status, rows[-1]["cited"],
                  row["mode"], row.get("check", ""), flush=True)  # fmt: skip
    groups = defaultdict(list)
    for r in rows:
        groups[f"lang:{r['lang']}"].append(r)
        groups[f"category:{r['category']}"].append(r)
    return {
        "suite_sha256": hashlib.sha256(SUITE.read_bytes()).hexdigest(), "split": a.split,
        "all": summary(rows) | {"citation_validity": round(valid / cites, 3) if cites else None,
                                "citations": cites},
        "slices": {k: summary(v) for k, v in sorted(groups.items())},
        "latency_ms": {"p50": r02_eval.pct(ms, 50), "p95": r02_eval.pct(ms, 95)},
        "rows": rows,
    }  # fmt: skip


def main():
    p = argparse.ArgumentParser()
    p.add_argument("--database-url", required=True)
    p.add_argument("--qdrant-url", required=True)
    for name in ("blobs", "model", "reranker", "entailment", "out"):
        p.add_argument(f"--{name}", type=Path, required=True)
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
