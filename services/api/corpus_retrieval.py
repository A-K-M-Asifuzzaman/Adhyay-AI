"""Library-scale retrieval for the AI Teacher: the shared Qdrant corpus index supplies the
candidates, and the app's own ranking (`MultilingualRetriever.rank`: cross-encoder rerank of the
top 6, Banglish pivot, answerability floor and fallback, premise check) decides. One change for
corpus scale: the reranked six are taken in dense/BM25 RRF order (`_CorpusRanker`).

The in-memory path (`MultilingualRetriever.plan`) builds BM25 and embeds every passage of the
scope per process, which is right for one chapter and impossible for a learner's whole library
(tens of thousands of passages). Here the index already holds every passage's dense vector and
BM25 terms; each question costs one query embedding and two filtered Qdrant queries per
search string. `allowed` is the set of file SHA-256s this learner may use now (content
policy); nothing outside it is fetched, ranked or returned.
"""

import asyncio
from collections.abc import Callable, Iterable
from dataclasses import dataclass
from time import perf_counter
from types import SimpleNamespace

from services.api.banglish import bangla_pivot, is_banglish
from services.api.multilingual_rag import (
    DENSE_DEPTH,
    MultilingualRetriever,
    Relevance,
    normalize_query,
    topical,
    transformed,
)
from services.api.query_parts import split_parts
from services.api.retrieval import Doc, rrf, tokens
from services.ingestion import corpus_index as ci


@dataclass(frozen=True)
class CorpusResult:
    ranked: tuple[str, ...]  # chunk IDs, best first (fused over the question's parts)
    picks: tuple[str, ...]  # one answer passage per supported part; empty = abstain
    allowed: frozenset[str]
    ms: dict
    unsupported: tuple[str, ...] = ()  # parts with no evidence in the permitted books


class _Candidates:
    """One search string's candidates, in the shapes `MultilingualRetriever.rank` reads."""

    def __init__(self, dense, sparse, text):
        self.dense = [(cid, score) for cid, score, _ in dense]
        lexical = {cid: score for cid, score, _ in sparse if score > 0}
        ids = list(dict.fromkeys([c for c, _ in self.dense] + list(lexical)))
        self.docs = [SimpleNamespace(doc=Doc(c, text[c])) for c in ids if c in text]
        self.shas = {p["source_sha256"] for _, _, p in [*dense, *sparse]}
        self.lexical = SimpleNamespace(
            scores=lambda _tokens: [lexical.get(d.doc.id, 0.0) for d in self.docs]
        )


class _CorpusRanker(MultilingualRetriever):
    """The app's ranker with one change for corpus scale: candidates reach the cross-encoder in
    reciprocal-rank-fusion order of the dense and BM25 lists. The in-memory order (dense plus
    query-word coverage) lets keyword-dense passages from other books crowd the gold passage out
    of the six reranked; on development questions over 65k passages RRF order raised R@1 from
    0.36 to 0.92. The legacy gate's own pick (the answerability fallback) is unchanged."""

    async def _legacy_rank(self, original, query, docs, lexical):
        _, pick = await super()._legacy_rank(original, query, docs, lexical)
        scores = lexical.scores(None)
        lexical_ids = [
            d.doc.id for d, s in sorted(zip(docs, scores), key=lambda x: -x[1]) if s > 0
        ][:DENSE_DEPTH]
        dense = [key for key, _ in await self.index.search(query, docs, DENSE_DEPTH)]
        return rrf([dense, lexical_ids]), pick


class _Scores:
    """The reranker for one question: a retry with a rewritten search string reranks against
    the same question text, so a passage already scored is not scored again (exact reuse)."""

    def __init__(self, reranker):
        self.reranker, self.known = reranker, {}

    async def score(self, query, passages):
        new = list(dict.fromkeys(p for p in passages if (query, p) not in self.known))
        if new:
            self.known.update(zip(((query, p) for p in new), await self.reranker.score(query, new)))
        return [self.known[(query, p)] for p in passages]


class _Dense:
    """`index.search` for the ranker: the dense hits already fetched for that string."""

    embedder = None

    def __init__(self):
        self.found: dict[str, list] = {}

    async def search(self, query, docs, limit):
        return self.found[query][:limit]


class CorpusRetriever:
    def __init__(
        self,
        client,
        embedder,
        texts: Callable[[Iterable[str]], dict[str, str]],
        vocabulary: tuple[str, ...],
        reranker=None,
        entailment=None,
        gate: Relevance = Relevance(),
        banglish: bool = True,
    ):
        self.client, self.embedder, self.texts = client, embedder, texts
        self.banglish = banglish  # False only to measure what the Banglish recovery adds
        self.vocab, self.words = vocabulary, set(vocabulary)
        self.reranker = reranker
        self.entailment, self.gate = entailment, gate

    async def candidates(self, query: str, allowed, grade, subject) -> tuple[_Candidates, float]:
        vector = (await self.embedder.embed_queries([query]))[0]
        t = perf_counter()
        dense, sparse = await asyncio.to_thread(
            ci.candidates, self.client, vector, query, self.embedder.spec, allowed,
            grade=grade, subject=subject, depth=DENSE_DEPTH,
        )  # fmt: skip
        searched = perf_counter() - t
        text = self.texts([cid for cid, _, _ in [*dense, *sparse]])
        found = _Candidates(dense, sparse, text)
        if not found.shas <= allowed:  # the filter is Qdrant's; this is the second lock
            raise RuntimeError("corpus index returned a file outside the permitted set")
        return found, searched

    async def plan(self, question: str, allowed, *, grade=None, subject=None) -> CorpusResult:
        start = perf_counter()
        allowed = frozenset(allowed)
        ms = {"search": 0.0}
        if not allowed:
            return CorpusResult((), (), allowed, {"total": 0.0, "search": 0.0})
        query = normalize_query(question)
        parts = split_parts(query)
        ranked, picks, unsupported = [], [], []
        scores = _Scores(self.reranker) if self.reranker else None

        async def one(part):
            alt = transformed(part, self.words) if self.banglish else part
            pivot = (
                bangla_pivot(part, self.vocab)
                if self.banglish and self.reranker and is_banglish(part)
                else None
            )
            # The Bangla-script reading is searched first (R-02); the romanized form is the retry.
            search = pivot if pivot and pivot != part else alt if alt != part else part
            ranking, picked = await self._rank(
                part, search, pivot, allowed, grade, subject, ms, scores
            )
            if picked is None and (alt != part or search != part or len(topical(part)) >= 3):
                alternate = part if search != part else " ".join(topical(part))
                if alternate and alternate != search:
                    retry, picked = await self._rank(
                        part, alternate, pivot, allowed, grade, subject, ms, scores
                    )
                    ranking = rrf([ranking, retry])
            return ranking, picked

        # Parts are independent: run them together so their query embeddings and rerank
        # pairs share model passes (one queue wait per question, not one per part). Results
        # are folded in part order, so the outcome is the same as one part after another.
        for part, (ranking, picked) in zip(parts, await asyncio.gather(*map(one, parts))):
            ranked = rrf([ranked, ranking])
            if picked is None:
                unsupported.append(part)  # answer the rest; never invent this part
                continue
            picks.append(picked)
        ms["total"] = (perf_counter() - start) * 1000
        return CorpusResult(
            tuple(ranked), tuple(picks), allowed, ms, tuple(unsupported) if picks else ()
        )

    async def _rank(self, part, search, pivot, allowed, grade, subject, ms, scores=None):
        found, searched = await self.candidates(search, allowed, grade, subject)
        ms["search"] += searched * 1000
        dense = _Dense()
        dense.found[search] = found.dense
        ranker = _CorpusRanker(dense, self.gate, scores or self.reranker, self.entailment)
        ranking, picked, _flagged = await ranker.rank(
            part, search, found.docs, found.lexical, pivot
        )
        return ranking, picked


def vocabulary(texts: Iterable[str]) -> tuple[str, ...]:
    """The Bangla words of the permitted passages, for Banglish recovery and the pivot."""
    return tuple(sorted({w for t in texts for w in tokens(normalize_query(t)) if not w.isascii()}))


class SharedCorpusIndex:
    """The app's per-scope dense index (VersionedIndex's interface) backed by the shared corpus
    index. A passage already embedded there (same block ID and exact text, so the same point
    ID) is never embedded again; anything else, such as the demonstration books, goes to the
    in-memory `fallback` as before. Scores are cosine in both, so they merge directly. One
    question vector serves both: they must share one embedding identity."""

    def __init__(self, client, spec, fallback):
        if fallback.spec != spec:
            raise ValueError("The shared and fallback indexes need the same embedding identity")
        self.client, self.fallback = client, fallback
        self.embedder, self.spec = fallback.embedder, spec
        self.name = ci.collection_for(spec)

    def _stored(self, ids: list[str]) -> set[str]:
        found = set()
        for start in range(0, len(ids), 1024):
            batch = ids[start : start + 1024]
            found |= {str(p.id) for p in self.client.retrieve(self.name, batch, with_payload=False)}
        return found

    async def ensure(self, docs):
        shared_ids = [d.id for d in docs if d.shared_corpus]
        stored = await asyncio.to_thread(self._stored, shared_ids) if shared_ids else set()
        await self.fallback.ensure([d for d in docs if d.id not in stored])

    async def search(self, question, docs, limit):
        from qdrant_client import models

        if not docs:
            return []
        by_point = {d.id: d for d in docs}
        shared_ids = [d.id for d in docs if d.shared_corpus]
        if not shared_ids:
            return await self.fallback.search(question, docs, limit)
        stored = await asyncio.to_thread(self._stored, shared_ids)
        vector = await self.fallback.embed_query(question)

        def shared():
            if not stored:
                return []
            hits = self.client.query_points(
                self.name, query=vector, using="dense", limit=limit, with_payload=False,
                query_filter=models.Filter(must=[models.HasIdCondition(has_id=sorted(stored))]),
            ).points  # fmt: skip
            return [(by_point[str(h.id)].doc.id, h.score) for h in hits]

        hits = await asyncio.to_thread(shared)
        rest = [d for d in docs if d.id not in stored]
        if rest:
            hits += await self.fallback.search(question, rest, limit, vector=vector)
        return sorted(hits, key=lambda h: -h[1])[:limit]
