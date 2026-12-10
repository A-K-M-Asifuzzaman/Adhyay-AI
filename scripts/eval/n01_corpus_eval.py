"""N-01: retrieval quality, latency and isolation on the full-scale fixture index. No network.

    python -m scripts.eval.n01_corpus_eval --qdrant-path DIR --fixture FILE --model-path QWEN \
        --reranker-path BGE --out FILE [--load 1,5,10,20]

The index is `services.ingestion.corpus_index` built from `scripts/n01_scale_fixture.py`: the
58 self-authored pages (the only meaningful text), the same pages again as a never-permitted
"restricted copy", and 65,532 generated distractors with the NCTB corpus's shape. The
questions are the F-02 trilingual sets, labelled against the self-authored pages:
development = calibration + development, holdout = frozen + holdout2-4, reported apart and
used to choose nothing. These numbers measure the engine at NCTB scale; they are not NCTB
retrieval accuracy (no NCTB text is indexed).

Stack measured: Qwen3 dense + BM25 sparse, RRF-fused in Qdrant (depth 50), then the BGE
reranker over the top 20. Banglish is scored as typed (the app's Bangla pivot is not applied
here), so its numbers are a lower bound.
"""

import argparse
import asyncio
import csv
import json
import math
import os
import random
import resource
import subprocess
import time
from pathlib import Path

from qdrant_client import QdrantClient

from scripts.n01_scale_fixture import sha
from services.api.cross_encoder import LocalCrossEncoder
from services.api.multilingual_index import LocalQwenEmbedder
from services.ingestion import corpus_index as ci
from services.ingestion.demo_books import BOOK

SETS = {
    "development": [("docs/v2/f02/questions.tsv", {"calibration", "development"})],
    "holdout": [("docs/v2/f02/questions.tsv", {"frozen"})]
    + [(f"docs/v2/f02/holdout{n}.tsv", None) for n in (2, 3, 4)],
}
RERANK_DEPTH, REJECT_FLOOR = 20, 0.3  # F-02's selected rerank floor (final-policy.json)


def questions():
    out = []
    for split, files in SETS.items():
        for path, keep in files:
            with open(path) as f:
                for i, row in enumerate(csv.DictReader(f, delimiter="\t")):
                    if keep and row["split"] not in keep:
                        continue
                    for lang in ("en", "bn", "banglish"):
                        book = BOOK["en" if lang == "en" else "bn"][0]
                        pages = [] if row["pages"] == "-" else row["pages"].split(",")
                        out.append({
                            "id": f"{Path(path).stem}-{i}-{lang}", "split": split, "lang": lang,
                            "category": row["category"], "q": row[lang], "book": book,
                            "gold": {f"{book}-p{p}-c0" for p in pages},
                        })  # fmt: skip
    return out


def pct(xs, p):
    xs = sorted(xs)
    return round(xs[min(len(xs) - 1, math.ceil(p / 100 * len(xs)) - 1)], 1) if xs else None


def ndcg(ranked, gold, k=10):
    dcg = sum(1 / math.log2(i + 2) for i, c in enumerate(ranked[:k]) if c in gold)
    ideal = sum(1 / math.log2(i + 2) for i in range(min(len(gold), k)))
    return dcg / ideal if ideal else 0.0


class Engine:
    def __init__(self, a):
        self.client = QdrantClient(path=str(a.qdrant_path))
        self.embedder = LocalQwenEmbedder(a.model_path, a.device)
        self.reranker = LocalCrossEncoder(a.reranker_path)
        self.spec = self.embedder.spec
        self.text, self.page = {}, {}
        with open(a.fixture) as f:
            for line in f:
                c = json.loads(line)
                self.text[c["id"]], self.page[c["id"]] = c["text"], (c["token"], c["printed_page"])
        self.restricted = {sha(f"fixture-restricted-copy-{x}") for x in ("en", "bn")}
        self.permitted = {sha(t) for t in {v[0] for v in self.page.values()}} - self.restricted
        # ponytail: embedded (local-mode) Qdrant is not built for concurrent queries, so search
        # is serialized like the two models; a Qdrant server would let searches overlap.
        self.search_lock = asyncio.Lock()

    async def ask(self, q, allowed, grade=None):
        t0 = time.perf_counter()
        vector = (await self.embedder.embed_queries([q]))[0]
        t1 = time.perf_counter()
        async with self.search_lock:
            hits = await asyncio.to_thread(ci.search, self.client, vector, q, self.spec, allowed,
                                           grade=grade, limit=RERANK_DEPTH, depth=50)  # fmt: skip
        t2 = time.perf_counter()
        fused = [h[0] for h in hits]
        scores = await self.reranker.score(q, [self.text[c] for c in fused])
        order = sorted(range(len(fused)), key=lambda i: (-scores[i], i))
        t3 = time.perf_counter()
        return {
            "fused": fused, "reranked": [fused[i] for i in order],
            "top_score": scores[order[0]] if order else None, "shas": {h[2]["source_sha256"] for h in hits},
            "ms": {"embed": (t1 - t0) * 1e3, "search": (t2 - t1) * 1e3,
                   "rerank": (t3 - t2) * 1e3, "total": (t3 - t0) * 1e3},
        }  # fmt: skip


def metrics(rows, key):
    ans = [r for r in rows if r["gold"]]
    if not ans:
        return {}
    first = [next((i for i, c in enumerate(r[key]) if c in r["gold"]), None) for r in ans]
    top = [r[key][0] if r[key] else None for r in ans]
    return {
        "answerable": len(ans),
        **{f"recall@{k}": round(sum(f is not None and f < k for f in first) / len(ans), 3)
           for k in (1, 5, 10)},
        "mrr": round(sum(1 / (f + 1) for f in first if f is not None) / len(ans), 3),
        "ndcg@10": round(sum(ndcg(r[key], r["gold"]) for r in ans) / len(ans), 3),
        "precision@5": round(sum(len(set(r[key][:5]) & r["gold"]) for r in ans) / (5 * len(ans)), 3),
        "top1_other_book": sum(t is not None and not t.startswith(r["book"]) for t, r in zip(top, ans)),
        "top1_generated_distractor": sum(t is not None and t.startswith("fixture-book") for t in top),
    }  # fmt: skip


async def quality(e: Engine, grade):
    rows = []
    for q in questions():
        r = await e.ask(q["q"], e.permitted, grade)
        rows.append(q | r)
    out = {}
    for split in SETS:
        part = [r for r in rows if r["split"] == split]
        neg = [r for r in part if not r["gold"]]
        out[split] = {
            "questions": len(part),
            "fused": metrics(part, "fused"),
            "reranked": metrics(part, "reranked"),
            "by_language": {
                lang: metrics([r for r in part if r["lang"] == lang], "reranked")
                for lang in ("en", "bn", "banglish")
            },  # fmt: skip
            "no_gold_questions": len(neg),
            "no_gold_rejected_at_floor": sum((r["top_score"] or 0) < REJECT_FLOOR for r in neg),
            "answerable_kept_at_floor": sum(
                (r["top_score"] or 0) >= REJECT_FLOOR for r in part if r["gold"]
            ),
        }
    citations = [(c, e.page.get(c, (None, None))) for r in rows for c in r["reranked"][:1]]
    lat = [r["ms"]["total"] for r in rows]
    # A top citation is valid when it names a stored chunk of a permitted file with a page.
    out["citation_validity"] = round(
        sum(sha(t) in e.permitted and p is not None for _, (t, p) in citations)
        / max(len(citations), 1), 3)  # fmt: skip
    out["restricted_copy_hits"] = sum(bool(r["shas"] & e.restricted) for r in rows)
    out["latency_ms"] = {s: {"p50": pct([r["ms"][s] for r in rows], 50),
                             "p95": pct([r["ms"][s] for r in rows], 95)}
                         for s in ("embed", "search", "rerank", "total")}  # fmt: skip
    out["latency_ms"]["total"]["p99"] = pct(lat, 99)
    return out


async def isolation(e: Engine):
    q = "What is the change from water vapour to droplets called?"
    only_copy = await e.ask(q, set(e.restricted))
    return {
        "empty_permission_returns": len((await e.ask(q, set()))["fused"]),
        "restricted_only_permission_sees_only_restricted": only_copy["shas"] <= e.restricted,
        "unpermitted_returned_when_permitted_excludes_it": bool(
            (await e.ask(q, e.permitted))["shas"] & e.restricted
        ),
    }


async def load(e: Engine, users: int, per_user: int):
    pool = [q for q in questions() if q["gold"]]
    en_only = e.permitted - {sha(BOOK["bn"][0])}
    lat, errors, leaks = [], 0, 0

    async def user(u):
        nonlocal errors, leaks
        rng = random.Random(u)
        allowed = en_only if u % 2 else e.permitted  # odd users may not use the Bangla book
        for _ in range(per_user):
            try:
                r = await e.ask(rng.choice(pool)["q"], allowed)
                lat.append(r["ms"]["total"])
                leaks += bool(r["shas"] - allowed)
            except Exception:  # noqa: BLE001  (counted, reported)
                errors += 1

    t0 = time.perf_counter()
    await asyncio.gather(*(user(u) for u in range(users)))
    wall = time.perf_counter() - t0
    return {"users": users, "requests": users * per_user, "errors": errors, "scope_leaks": leaks,
            "p50_ms": pct(lat, 50), "p95_ms": pct(lat, 95), "p99_ms": pct(lat, 99),
            "throughput_rps": round(len(lat) / wall, 2),
            "max_rss_gb": round(resource.getrusage(resource.RUSAGE_SELF).ru_maxrss / 1e9, 2)}  # fmt: skip


async def run(a):
    e = Engine(a)
    loaded = time.perf_counter()
    await e.ask("warm-up", e.permitted)
    out = {
        "index": {
            "points": e.client.count(ci.collection_for(e.spec), exact=True).count,
            "disk_bytes": int(subprocess.check_output(["du", "-sk", str(a.qdrant_path)]).split()[0])
            * 1024,
            "open_seconds": round(loaded - a.started, 1),
        },  # fmt: skip
        "unscoped": await quality(e, None),
        "class_6_scope": await quality(e, "6"),
        "isolation": await isolation(e),
    }
    if a.load:
        out["load"] = [await load(e, n, a.per_user) for n in map(int, a.load.split(","))]
    out["max_rss_gb"] = round(resource.getrusage(resource.RUSAGE_SELF).ru_maxrss / 1e9, 2)
    out["device"] = {"embedder": a.device, "reranker": e.reranker.device}
    e.client.close()
    return out


def main():
    p = argparse.ArgumentParser()
    for name in ("qdrant-path", "fixture", "model-path", "reranker-path", "out"):
        p.add_argument(f"--{name}", type=Path, required=True)
    p.add_argument("--device", default="cpu", choices=("cpu", "mps"))
    p.add_argument("--load", help="comma-separated user counts, e.g. 1,5,10,20")
    p.add_argument("--per-user", type=int, default=10)
    a = p.parse_args()
    a.started = time.perf_counter()
    os.environ.setdefault("TOKENIZERS_PARALLELISM", "false")
    result = asyncio.run(run(a))
    a.out.write_text(json.dumps(result, indent=1) + "\n")
    print(json.dumps({k: result[k] for k in ("index", "isolation", "max_rss_gb")}, indent=1))


if __name__ == "__main__":
    main()
