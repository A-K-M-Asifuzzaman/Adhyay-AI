"""Phase B1 retrieval evaluation (free): Banglish handling against the Phase A baseline.

    python -m services.ingestion.phase_b1 --set dev|test|phase-a [--cache DIR] [--out FILE]

dev     : the development questions (the only set used to build Banglish handling)
test    : the frozen held-out set (never used for tuning)
test2   : a second held-out set, frozen before the Banglish abstention fix
phase-a : Phase A's questions over the Phase A corpus, adding OpenAI dense results from the
          Phase A embedding cache. Reads the cache only: a miss raises, nothing is paid for.

Every number here is a measured retrieval result; no mocks.
"""

import argparse
import asyncio
import json
from pathlib import Path

from services.api.banglish import skeleton_tokens
from services.api.retrieval import (
    BM25,
    Doc,
    HashEmbedder,
    HybridRetriever,
    VectorIndex,
    hybrid_rank,
    tokens,
)

EVAL = Path(__file__).parent / "eval"


class CacheOnly:
    """Phase A's cached OpenAI vectors. Raises on a miss: never calls the API."""

    def __init__(self, model: str, cache_dir: Path):
        from services.ingestion.phase_a import CachedEmbedder

        self.model = model
        self._cached = CachedEmbedder(self, cache_dir / f"{model}.json")
        self._cached.inner = self

    async def embed(self, texts):
        missing = [t for t in texts if self._cached.key(t) not in self._cached.cache]
        if missing:
            raise RuntimeError(
                f"{len(missing)} text(s) not in the Phase A cache; refusing to call the API"
            )
        return [self._cached.cache[self._cached.key(t)] for t in texts]


def load(which: str) -> tuple[list[dict], list[dict]]:
    corpus = json.loads((EVAL / "phase-a/corpus.json").read_text())["passages"]
    if which == "phase-a":
        return corpus, json.loads((EVAL / "phase-a/questions.json").read_text())["questions"]
    corpus += json.loads((EVAL / "phase-b1/corpus.json").read_text())["passages"]
    files = {
        "dev": ["dev-questions", "dev-negatives"],
        "test": ["test-questions"],
        "test2": ["test2-questions"],
    }[which]
    questions = [
        q for f in files for q in json.loads((EVAL / f"phase-b1/{f}.json").read_text())["questions"]
    ]
    return corpus, questions


def rank_of(ids: list[str], gold: str | None) -> int | None:
    return ids.index(gold) + 1 if gold in ids else None


async def evaluate(which: str, cache: Path | None) -> dict:
    corpus, questions = load(which)
    scopes = {s: [Doc(p["id"], p["text"]) for p in corpus if p["lang"] == s] for s in ("en", "bn")}
    embedders = {"hash-v1": HashEmbedder()}
    if which == "phase-a" and cache:
        embedders.update(
            {m: CacheOnly(m, cache) for m in ("text-embedding-3-small", "text-embedding-3-large")}
        )
    rows = []
    indexes = {}
    for name, emb in embedders.items():
        indexes[name] = VectorIndex(emb)
        await indexes[name].ensure(scopes["en"] + scopes["bn"])
    for q in questions:
        docs = scopes[q["scope"]]
        row = {"id": q["id"], "kind": q["kind"], "gold": q["gold"]}
        bm = BM25([tokens(d.text) for d in docs]).scores(tokens(q["q"]))
        row["bm25"] = rank_of(
            [docs[i].id for i in sorted(range(len(docs)), key=lambda i: -bm[i]) if bm[i] > 0],
            q["gold"],
        )
        sk = BM25([skeleton_tokens(d.text) for d in docs]).scores(skeleton_tokens(q["q"]))
        row["bm25_skeleton"] = rank_of(
            [docs[i].id for i in sorted(range(len(docs)), key=lambda i: -sk[i]) if sk[i] > 0],
            q["gold"],
        )
        for name, index in indexes.items():
            dense = await index.search(q["q"], docs, len(docs))
            row[f"{name}:dense"] = rank_of([d for d, _ in dense], q["gold"])
            plain = await hybrid_rank(q["q"], docs, index, banglish=False)
            row[f"{name}:hybrid"] = rank_of(plain.ids, q["gold"])
            withx = await hybrid_rank(q["q"], docs, index, banglish=True)
            row[f"{name}:hybrid+banglish"] = rank_of(withx.ids, q["gold"])
            if name == "hash-v1":
                row["bm25+banglish"] = rank_of(await _lexical_only(q["q"], docs, index), q["gold"])
                row["gate_kept"] = HybridRetriever(index).supported(withx)
        rows.append(row)
    return {"set": which, "questions": len(questions), "summary": summarise(rows), "rows": rows}


async def _lexical_only(question: str, docs, index) -> list[str]:
    from services.api.banglish import expansions
    from services.api.retrieval import vocabulary

    extra = expansions(question, vocabulary(docs))
    query = tokens(question) + [t for ws in extra.values() for w in ws for t in tokens(w)]
    s = BM25([tokens(d.text) for d in docs]).scores(query)
    return [docs[i].id for i in sorted(range(len(docs)), key=lambda i: -s[i]) if s[i] > 0]


def summarise(rows: list[dict]) -> dict:
    methods = [k for k in rows[0] if k not in ("id", "kind", "gold", "gate_kept")]
    out = {}
    for kind in sorted({r["kind"] for r in rows if r["gold"]}):
        mine = [r for r in rows if r["kind"] == kind and r["gold"]]
        out[kind] = {
            m: {
                "recall@1": round(sum(r[m] == 1 for r in mine) / len(mine), 3),
                "recall@3": round(sum(bool(r[m]) and r[m] <= 3 for r in mine) / len(mine), 3),
                "mrr": round(sum(1 / r[m] for r in mine if r[m]) / len(mine), 3),
            }
            for m in methods
        }
        out[kind]["n"] = len(mine)
    pos = [r for r in rows if r["gold"]]
    neg = [r for r in rows if not r["gold"]]
    out["gate_hash_hybrid+banglish"] = {
        "positives_kept": f"{sum(r['gate_kept'] for r in pos)}/{len(pos)}",
        "negatives_refused": f"{sum(not r['gate_kept'] for r in neg)}/{len(neg)}",
    }
    return out


def main(argv=None) -> None:
    p = argparse.ArgumentParser(prog="services.ingestion.phase_b1")
    p.add_argument("--set", choices=["dev", "test", "test2", "phase-a"], required=True)
    p.add_argument("--cache", type=Path)
    p.add_argument("--out", type=Path)
    a = p.parse_args(argv)
    report = asyncio.run(evaluate(a.set, a.cache))
    if a.out:
        a.out.write_text(json.dumps(report, ensure_ascii=False, indent=1) + "\n")
    print(json.dumps(report["summary"], indent=1))


if __name__ == "__main__":
    main()
