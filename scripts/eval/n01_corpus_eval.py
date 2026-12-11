"""N-01: retrieval quality, latency and isolation at full corpus size, on the app's retrieval
path. No network beyond the local Qdrant server.

    python -m scripts.eval.n01_corpus_eval (--qdrant-url URL | --qdrant-path DIR) --fixture FILE \
        --model-path QWEN --reranker-path BGE --out FILE [--device mps] [--load 1,5,10,20]

The index is `services.ingestion.corpus_index` built from `scripts/n01_scale_fixture.py`: the
58 self-authored pages (the only meaningful text), the same pages again as a never-permitted
"restricted copy", and 65,532 generated distractors with the NCTB corpus's shape. The
questions are the F-02 trilingual sets, labelled against the self-authored pages:
development = calibration + development, holdout = frozen + holdout2-4, reported apart and
used to choose nothing. These numbers measure the engine at NCTB scale; they are not NCTB
retrieval accuracy.

Path measured: `services.api.corpus_retrieval.CorpusRetriever`, the app's library-scale
retrieval: Qdrant dense and BM25 candidates (top 20 each, filtered to the permitted files),
then `MultilingualRetriever.rank` (fusion, coverage, cross-encoder rerank of the top 6,
answerability floor). Quality is measured twice: with the app's Banglish recovery (alternate
query + Bangla-script pivot) and without it.
"""

import argparse
import asyncio
import csv
import json
import math
import os
import random
import resource
import time
from pathlib import Path

from qdrant_client import QdrantClient

from scripts.n01_scale_fixture import sha
from services.api.corpus_retrieval import CorpusRetriever, vocabulary
from services.api.cross_encoder import LocalCrossEncoder
from services.api.multilingual_index import LocalQwenEmbedder
from services.ingestion import corpus_index as ci
from services.ingestion.demo_books import BOOK

SETS = {
    "development": [("docs/v2/f02/questions.tsv", {"calibration", "development"})],
    "holdout": [("docs/v2/f02/questions.tsv", {"frozen"})]
    + [(f"docs/v2/f02/holdout{n}.tsv", None) for n in (2, 3, 4)],
}
LANGS = ("en", "bn", "banglish")


def questions():
    out = []
    for split, files in SETS.items():
        for path, keep in files:
            with open(path) as f:
                for i, row in enumerate(csv.DictReader(f, delimiter="\t")):
                    if keep and row["split"] not in keep:
                        continue
                    for lang in LANGS:
                        book = BOOK["en" if lang == "en" else "bn"][0]
                        pages = [] if row["pages"] == "-" else row["pages"].split(",")
                        out.append({
                            "id": f"{Path(path).stem}-{i}-{lang}", "split": split, "lang": lang,
                            "category": row["category"], "q": row[lang], "book": book,
                            "gold": {f"{book}-p{p}-c0" for p in pages},
                        })  # fmt: skip
    return out


def load_pool(name):
    """Question texts for the load tests: the F-02 answerable sets (single-part), or the frozen
    R-01 suite's answerable non-follow-up questions (about half multi-part or comparison)."""
    if name == "f02":
        return [q["q"] for q in questions() if q["gold"]]
    with open("docs/v2/r01/questions-v1.tsv") as f:
        rows = csv.DictReader(f, delimiter="\t")
        return [r["question"] for r in rows if r["expect"] != "abstain" and not r["follow_up_of"]]


def pct(xs, p):
    xs = sorted(xs)
    return round(xs[min(len(xs) - 1, math.ceil(p / 100 * len(xs)) - 1)], 1) if xs else None


def ndcg(ranked, gold, k=10):
    dcg = sum(1 / math.log2(i + 2) for i, c in enumerate(ranked[:k]) if c in gold)
    ideal = sum(1 / math.log2(i + 2) for i in range(min(len(gold), k)))
    return dcg / ideal if ideal else 0.0


class Engine:
    def __init__(self, a):
        self.client = (
            QdrantClient(url=a.qdrant_url, prefer_grpc=True, timeout=120)
            if a.qdrant_url
            else QdrantClient(path=str(a.qdrant_path))
        )
        self.embedder = LocalQwenEmbedder(a.model_path, a.device)
        self.reranker = LocalCrossEncoder(a.reranker_path)
        if getattr(a, "no_score_reuse", False):  # cold: no pair is ever scored from the cache
            self.reranker.cache_pairs = 0
        self.text, self.page = {}, {}
        with open(a.fixture) as f:
            for line in f:
                c = json.loads(line)
                self.text[c["id"]], self.page[c["id"]] = c["text"], (c["token"], c["printed_page"])
        self.restricted = {sha(f"fixture-restricted-copy-{x}") for x in ("en", "bn")}
        self.permitted = {sha(t) for t in {v[0] for v in self.page.values()}} - self.restricted
        vocab = vocabulary(self.text.values())

        def texts(ids):
            return {i: self.text[i] for i in ids}

        self.app = CorpusRetriever(self.client, self.embedder, texts, vocab, self.reranker)
        self.plain = CorpusRetriever(
            self.client, self.embedder, texts, vocab, self.reranker, banglish=False
        )

    async def ask(self, q, allowed, grade=None, banglish=True):
        r = await (self.app if banglish else self.plain).plan(q, allowed, grade=grade)
        shas = {sha(self.page[c][0]) for c in r.ranked}
        return {"ranked": list(r.ranked), "picks": list(r.picks), "shas": shas, "ms": r.ms}


def metrics(rows):
    ans = [r for r in rows if r["gold"]]
    if not ans:
        return {}
    first = [next((i for i, c in enumerate(r["ranked"]) if c in r["gold"]), None) for r in ans]
    picked = [r for r in ans if r["picks"]]
    return {
        "answerable": len(ans),
        **{f"recall@{k}": round(sum(f is not None and f < k for f in first) / len(ans), 3)
           for k in (1, 5, 10)},
        "mrr": round(sum(1 / (f + 1) for f in first if f is not None) / len(ans), 3),
        "ndcg@10": round(sum(ndcg(r["ranked"], r["gold"]) for r in ans) / len(ans), 3),
        "answered": len(picked),
        # Of the answers given, how many cite a gold page (all citations are valid by
        # construction: a permitted file's stored passage with its page; checked below).
        "citation_on_gold": round(sum(r["picks"][0] in r["gold"] for r in picked)
                                  / max(len(picked), 1), 3),
        "top1_other_book": sum(bool(r["ranked"]) and not r["ranked"][0].startswith(r["book"])
                               for r in ans),
    }  # fmt: skip


async def quality(e: Engine, grade, banglish):
    rows = [q | await e.ask(q["q"], e.permitted, grade, banglish) for q in questions()]
    out = {}
    for split in SETS:
        part = [r for r in rows if r["split"] == split]
        neg = [r for r in part if not r["gold"]]
        out[split] = {
            "queries": len(part),
            "all_languages": metrics(part),
            "by_language": {
                lang: metrics([r for r in part if r["lang"] == lang]) for lang in LANGS
            },
            "no_answer_queries": len(neg),
            "no_answer_abstained": sum(not r["picks"] for r in neg),
            "no_answer_abstained_by_language": {
                lang: f"{sum(not r['picks'] for r in neg if r['lang'] == lang)}"
                f"/{sum(r['lang'] == lang for r in neg)}"
                for lang in LANGS
            },
        }
    cited = [c for r in rows for c in r["picks"]]
    out["citation_validity"] = round(
        sum(sha(e.page[c][0]) in e.permitted and e.page[c][1] is not None for c in cited)
        / max(len(cited), 1), 3)  # fmt: skip
    out["citations"] = len(cited)
    out["restricted_copy_hits"] = sum(bool(r["shas"] & e.restricted) for r in rows)
    out["latency_ms"] = {
        s: {p: pct([r["ms"][s] for r in rows], p) for p in (50, 95, 99)}
        for s in ("search", "total")
    }
    return out


async def isolation(e: Engine):
    q = "What is the change from water vapour to droplets called?"
    copy = await e.ask(q, set(e.restricted))
    return {
        "empty_permission_returns": len((await e.ask(q, set()))["ranked"]),
        "restricted_only_permission_sees_only_restricted": copy["shas"] <= e.restricted
        and bool(copy["shas"]),
        "unpermitted_returned_when_permitted_excludes_it": bool(
            (await e.ask(q, e.permitted))["shas"] & e.restricted
        ),
    }


async def load(e: Engine, users: int, per_user: int, pool):
    en_only = e.permitted - {sha(BOOK["bn"][0])}
    lat, search, errors, leaks = [], [], 0, 0

    async def user(u):
        nonlocal errors, leaks
        rng = random.Random(u)
        allowed = en_only if u % 2 else e.permitted  # odd users may not use the Bangla book
        for _ in range(per_user):
            try:
                r = await e.ask(rng.choice(pool), allowed)
                lat.append(r["ms"]["total"])
                search.append(r["ms"]["search"])
                leaks += bool(r["shas"] - allowed)
            except Exception:  # noqa: BLE001  (counted, reported)
                errors += 1

    t0 = time.perf_counter()
    await asyncio.gather(*(user(u) for u in range(users)))
    wall = time.perf_counter() - t0
    return {"users": users, "requests": users * per_user, "errors": errors, "scope_leaks": leaks,
            "p50_ms": pct(lat, 50), "p95_ms": pct(lat, 95), "p99_ms": pct(lat, 99),
            "search_p95_ms": pct(search, 95), "throughput_rps": round(len(lat) / wall, 2),
            "max_rss_gb": round(resource.getrusage(resource.RUSAGE_SELF).ru_maxrss / 1e9, 2)}  # fmt: skip


async def burst(e: Engine, users: int, rounds: int, pool):
    """F-02's classroom definition: every learner asks one question at the same moment
    (different questions), repeated `rounds` times; the sustained test above has no pause."""
    lat, errors, leaks = [], 0, 0
    rng = random.Random(users)
    for _ in range(rounds):
        asks = [rng.choice(pool) for _ in range(users)]
        results = await asyncio.gather(
            *(e.ask(q, e.permitted) for q in asks), return_exceptions=True
        )
        for r in results:
            if isinstance(r, Exception):
                errors += 1
                continue
            lat.append(r["ms"]["total"])
            leaks += bool(r["shas"] - e.permitted)
    return {"users": users, "rounds": rounds, "requests": users * rounds, "errors": errors,
            "scope_leaks": leaks, "p50_ms": pct(lat, 50), "p95_ms": pct(lat, 95),
            "p99_ms": pct(lat, 99), "max_ms": pct(lat, 100)}  # fmt: skip


async def run(a):
    e = Engine(a)
    await e.ask("warm-up", e.permitted)
    out = {
        "path": "CorpusRetriever (Qdrant candidates + MultilingualRetriever.rank, rerank top 6)",
        "qdrant": a.qdrant_url or "embedded",
        "with_banglish_recovery": await quality(e, None, True),
        "without_banglish_recovery": await quality(e, None, False),
        "class_6_scope": await quality(e, "6", True),
        "isolation": await isolation(e),
    }
    if a.load:
        sizes = list(map(int, a.load.split(",")))
        pool = load_pool(a.pool)
        out["load_pool"] = {"name": a.pool, "questions": len(pool),
                            "score_reuse": not a.no_score_reuse}  # fmt: skip
        out["load"] = [await load(e, n, a.per_user, pool) for n in sizes]
        out["burst"] = [await burst(e, n, 5, pool) for n in sizes]
    out["max_rss_gb"] = round(resource.getrusage(resource.RUSAGE_SELF).ru_maxrss / 1e9, 2)
    out["device"] = {"query_embedder": a.device, "reranker": e.reranker.device}
    e.client.close()
    return out


def main():
    ci.PREFIX = "n01-fixture-"  # the generated fixture's own collection, never the library's
    p = argparse.ArgumentParser()
    where = p.add_mutually_exclusive_group(required=True)
    where.add_argument("--qdrant-url")
    where.add_argument("--qdrant-path", type=Path)
    for name in ("fixture", "model-path", "reranker-path", "out"):
        p.add_argument(f"--{name}", type=Path, required=True)
    p.add_argument("--device", default="cpu", choices=("cpu", "mps"))
    p.add_argument("--load", help="comma-separated user counts, e.g. 1,5,10,20")
    p.add_argument("--per-user", type=int, default=10)
    p.add_argument("--pool", default="f02", choices=("f02", "r01"), help="load-test questions")
    p.add_argument("--no-score-reuse", action="store_true", help="disable shared rerank scores")
    a = p.parse_args()
    os.environ.setdefault("TOKENIZERS_PARALLELISM", "false")
    result = asyncio.run(run(a))
    a.out.write_text(json.dumps(result, indent=1) + "\n")
    print(json.dumps({k: result[k] for k in ("isolation", "max_rss_gb")}, indent=1))


if __name__ == "__main__":
    main()
