"""Hybrid retrieval: BM25 + dense vectors in Qdrant, fused with reciprocal rank fusion (RRF).

Candidates are only ever the PostgreSQL in-scope records the caller passes in: the vector
search is filtered to their block IDs, and every hit is mapped back to a record by block ID and
text hash. Anything else the index returns is dropped (revalidation by construction).
"""

import hashlib
import math
import re
import uuid
from collections import Counter
from collections.abc import Sequence
from dataclasses import dataclass
from typing import Protocol

import httpx

from services.api.grounding import Evidence

# Bangla vowel signs and virama are combining marks, not \w: keep the whole Bengali block.
WORD = re.compile(r"[\wঀ-৿]+")


def tokens(text: str) -> list[str]:
    return [t.casefold() for t in WORD.findall(text)]


# Question words carry no topic; coverage is measured on the rest.
STOP = set(
    "what which who whom whose when where why how does did do is are was were the and for with "
    "from that this these those into about can could would should will shall have has had its "
    "their there them they you your our not but any all some one two explain describe tell give "
    "কী কি কেন কোথায় কখন কীভাবে কিভাবে কোন কোনো কারা কাকে কার এবং বা ও যে যা এই সেই হয় হলো হল "
    "করে করা করো কর দাও লেখ লিখ বলো বলে ব্যাখ্যা বর্ণনা কর".split()
)


def content_words(text: str) -> set[str]:
    return {t for t in tokens(text) if len(t) >= 3 and t not in STOP}


BN_DIGITS = str.maketrans("০১২৩৪৫৬৭৮৯", "0123456789")
_NO = r"(?:no\.?|number|num|#|নং|নম্বর|নাম্বার)?"
_PAGE = r"(?:page|pg|p\.|পৃষ্ঠা(?:র|য়)?|পেজ(?:ের|এর)?)"
_ITEM = (
    r"(?:math|maths|problem|question|exercise|sum|example|q\.?|অংক|অঙ্ক|প্রশ্ন|সমস্যা|উদাহরণ|"
    r"ম্যাথ|কাজ)"
)
# "10 no page" binds first: in "10 no page 2 no math" the 2 belongs to the math problem.
PAGE_REFS = [
    re.compile(rf"\b(\d{{1,3}})\s*{_NO}\s*{_PAGE}", re.I),  # 10 no page, ১০ নং পৃষ্ঠা
    re.compile(rf"{_PAGE}\s*{_NO}\s*(\d{{1,3}})\b", re.I),  # page 10, পৃষ্ঠা ১০
]
ITEM_REFS = [
    re.compile(rf"{_ITEM}\s*{_NO}\s*(\d{{1,3}})\b", re.I),  # problem 2, উদাহরণ ২
    re.compile(rf"\b(\d{{1,3}})\s*{_NO}\s*{_ITEM}", re.I),  # 2 no math, ২ নং অংক
]


def page_reference(question: str) -> tuple[int | None, int | None]:
    """The printed page (and problem number) a student cites, e.g. "10 no page 2 no math"."""
    q = question.translate(BN_DIGITS)
    page, rest = None, q
    for r in PAGE_REFS:
        if m := r.search(q):
            page, rest = int(m.group(1)), q[: m.start()] + " " + q[m.end() :]
            break
    item = next((int(m.group(1)) for r in ITEM_REFS if (m := r.search(rest))), None)
    return page, item


def item_marker(n: int) -> re.Pattern:
    """Where problem n starts: "7.", "৭।", "(7)", "Example 7", "উদাহরণ ৭"."""
    digits = rf"(?:{n}|{str(n).translate(str.maketrans('0123456789', '০১২৩৪৫৬৭৮৯'))})"
    return re.compile(
        rf"(?:^|\n)\s*\(?{digits}\s*[.)।:]|(?:example|উদাহরণ|problem|প্রশ্ন)\s*{digits}\b",
        re.I,
    )


def label_number(label: str | None) -> int | None:
    digits = re.sub(r"\D", "", (label or "").translate(BN_DIGITS))
    return int(digits) if digits and digits == (label or "").translate(BN_DIGITS).strip() else None


def route_to_page(question: str, items: Sequence[tuple[str, int | None, str]]) -> list[str] | None:
    """For "page 10, problem 2": the IDs on printed page 10 in reading order, the block where
    problem 2 starts first. [] when that page is not in scope (abstain, never guess); None when
    the question cites no page. Students cite the printed number, never the PDF index.
    """
    page, item = page_reference(question)
    if page is None:
        return None
    on_page = [(i, text) for i, printed, text in items if printed == page]
    if item is not None:
        marker = item_marker(item)
        on_page.sort(key=lambda it: not marker.search(it[1]))  # stable: reading order kept
    return [i for i, _ in on_page]


# Bangla case and plural endings, longest first. "সালোকসংশ্লেষণে" and "সালোকসংশ্লেষণ" must
# match; a stem keeps at least 3 code points so short words are left alone.
BN_SUFFIXES = sorted(
    "গুলোর গুলোকে গুলো গুলি দেরকে দের কে তে টির টিকে টি টার টা য়ের য়ে য় ের র ে".split(),
    key=len,
    reverse=True,
)


def stem(token: str) -> str:
    """Light, deterministic Bangla suffix stripping for lexical search (other scripts untouched)."""
    if not re.search(r"[\u0980-\u09FF]", token):
        return token
    for suffix in BN_SUFFIXES:
        if token.endswith(suffix) and len(token) - len(suffix) >= 3:
            return token[: -len(suffix)]
    return token


def with_stems(words: Sequence[str]) -> list[str]:
    """Each word, plus a stem token for every Bangla word: an exact form matches twice and stays
    ahead of an inflection, while "সালোকসংশ্লেষণে" still finds "সালোকসংশ্লেষণ"."""
    out = []
    for w in words:
        out.append(w)
        if re.search(r"[\u0980-\u09FF]", w):
            out.append("~" + stem(w))
    return out


class BM25:
    """BM25 over words and their Bangla stems."""

    def __init__(self, docs: Sequence[Sequence[str]], k1: float = 1.5, b: float = 0.75):
        docs = [with_stems(d) for d in docs]
        self.k1, self.b = k1, b
        self.tf = [Counter(d) for d in docs]
        self.len = [len(d) for d in docs]
        self.avg = sum(self.len) / max(len(docs), 1) or 1.0
        df = Counter(t for d in docs for t in set(d))
        n = len(docs)
        self.idf = {t: math.log(1 + (n - f + 0.5) / (f + 0.5)) for t, f in df.items()}

    def scores(self, query: Sequence[str]) -> list[float]:
        q = set(with_stems(query))
        k1, b = self.k1, self.b
        return [
            sum(
                self.idf[t] * tf[t] * (k1 + 1) / (tf[t] + k1 * (1 - b + b * n / self.avg))
                for t in q
                if t in tf
            )
            for tf, n in zip(self.tf, self.len)
        ]


class Embedder(Protocol):
    model: str

    async def embed(self, texts: Sequence[str]) -> list[list[float]]: ...


class HashEmbedder:
    """Deterministic, offline stand-in for an embedding model (tests and free evaluation).

    Signed feature hashing of words and character trigrams. It captures spelling overlap, not
    meaning, so its scores are a floor for what a real embedding model should beat.
    """

    model = "hash-v1"

    def __init__(self, dim: int = 512):
        self.dim = dim

    async def embed(self, texts: Sequence[str]) -> list[list[float]]:
        return [self.one(t) for t in texts]

    def one(self, text: str) -> list[float]:
        v = [0.0] * self.dim
        for word in tokens(text):
            for f in [word] + [word[i : i + 3] for i in range(max(len(word) - 2, 1))]:
                h = int.from_bytes(hashlib.blake2b(f.encode(), digest_size=8).digest(), "big")
                v[h % self.dim] += 1.0 if h >> 63 else -1.0
        norm = math.sqrt(sum(x * x for x in v)) or 1.0
        return [x / norm for x in v]


class OpenAIEmbedder:
    """OpenAI embeddings over plain HTTPS. The key never leaves the backend.

    Every request is charged against the spend budget before it is sent.
    """

    URL = "https://api.openai.com/v1/embeddings"
    external = True  # sends text to a third party: needs that right for every book
    BATCH = 256

    def __init__(self, api_key: str, model: str, budget, client: httpx.AsyncClient | None = None):
        self.model, self.budget = model, budget
        self.key = api_key
        self.client = client or httpx.AsyncClient(timeout=30)

    async def embed(self, texts: Sequence[str]) -> list[list[float]]:
        from services.api.openai_tutor import count_tokens

        out: list[list[float]] = []
        for i in range(0, len(texts), self.BATCH):
            batch = list(texts[i : i + self.BATCH])
            estimate = sum(count_tokens(t, self.model) for t in batch)
            with self.budget.charge(self.model, estimate, 0) as settle:
                r = await self.client.post(
                    self.URL,
                    headers={"Authorization": f"Bearer {self.key}"},
                    json={"model": self.model, "input": batch, "encoding_format": "float"},
                )
                r.raise_for_status()
                body = r.json()
                settle(body["usage"]["prompt_tokens"], 0)
            data = sorted(body["data"], key=lambda d: d["index"])
            if len(data) != len(batch):
                raise ValueError("embedding count mismatch")
            out += [d["embedding"] for d in data]
        return out


@dataclass(frozen=True)
class Doc:
    id: str
    text: str
    revision_id: str = ""  # stored with the vector, so a source's vectors can be removed


def point_id(doc: Doc) -> str:
    """Changing a block's text changes its point, so a stale vector can never match."""
    return str(
        uuid.uuid5(uuid.NAMESPACE_URL, f"{doc.id}#{hashlib.sha256(doc.text.encode()).hexdigest()}")
    )


class VectorIndex:
    """One Qdrant collection per embedding model. Local (in-memory or on-disk) or a server URL."""

    def __init__(self, embedder: Embedder, client=None):
        from qdrant_client import QdrantClient

        self.embedder = embedder
        self.client = client or QdrantClient(location=":memory:")
        self.collection = "blocks-" + re.sub(r"[^a-z0-9-]", "-", embedder.model.lower())

    async def ensure(self, docs: Sequence[Doc]) -> None:
        from qdrant_client import models

        ids = [point_id(d) for d in docs]
        if self.client.collection_exists(self.collection):
            have = {
                str(p.id) for p in self.client.retrieve(self.collection, ids, with_payload=False)
            }
        else:
            have = set()
        todo = [(i, d) for i, d in zip(ids, docs) if i not in have]
        if not todo:
            return
        vectors = await self.embedder.embed([d.text for _, d in todo])
        if not self.client.collection_exists(self.collection):
            self.client.create_collection(
                self.collection,
                vectors_config=models.VectorParams(
                    size=len(vectors[0]), distance=models.Distance.COSINE
                ),
            )
        self.client.upsert(
            self.collection,
            [
                models.PointStruct(
                    id=i, vector=v, payload={"doc_id": d.id, "revision_id": d.revision_id}
                )
                for (i, d), v in zip(todo, vectors)
            ],
        )

    def count(self, revision_id: str) -> int:
        from qdrant_client import models

        if not self.client.collection_exists(self.collection):
            return 0
        flt = models.Filter(
            must=[
                models.FieldCondition(key="revision_id", match=models.MatchValue(value=revision_id))
            ]
        )
        return self.client.count(self.collection, count_filter=flt, exact=True).count

    async def search(self, query: str, docs: Sequence[Doc], limit: int) -> list[tuple[str, float]]:
        from qdrant_client import models

        [vector] = await self.embedder.embed([query])
        allowed = [point_id(d) for d in docs]
        hits = self.client.query_points(
            self.collection,
            query=vector,
            query_filter=models.Filter(must=[models.HasIdCondition(has_id=allowed)]),
            limit=limit,
            with_payload=True,
        ).points
        return [(h.payload["doc_id"], h.score) for h in hits]


def rrf(rankings: Sequence[Sequence[str]], k: int = 60) -> list[str]:
    score: dict[str, float] = {}
    for ranking in rankings:
        for rank, doc_id in enumerate(ranking):
            score[doc_id] = score.get(doc_id, 0.0) + 1.0 / (k + rank + 1)
    return sorted(score, key=lambda d: (-score[d], d))


@dataclass(frozen=True)
class Ranked:
    ids: list[str]
    coverage: float  # share of the question's content words found in the top passages
    best_dense: float
    requires_lexical: bool = False  # spelling-derived candidates need original-query support
    recovered: bool = False
    admitted: tuple[str, ...] | None = None


_VOCABULARIES: dict[tuple, object] = {}


def vocabulary(docs: Sequence[Doc]):
    """Banglish vocabulary of a scope, cached per exact set of documents."""
    from services.api.banglish import Vocabulary

    key = tuple((d.id, hashlib.sha256(d.text.encode()).hexdigest()) for d in docs)
    if key not in _VOCABULARIES:
        if len(_VOCABULARIES) > 32:  # ponytail: tiny FIFO-ish cache; scopes are few per process
            _VOCABULARIES.clear()
        _VOCABULARIES[key] = Vocabulary([d.text for d in docs])
    return _VOCABULARIES[key]


async def hybrid_rank(
    question: str,
    docs: Sequence[Doc],
    index: VectorIndex,
    depth: int = 20,
    k: int = 4,
    banglish: bool = True,
) -> Ranked:
    if not docs:
        return Ranked([], 0.0, 0.0)
    from services.api.banglish import (
        BANGLA_WORD,
        LATIN_WORD,
        enough_topics,
        evidence_coverage,
        expansions,
        is_banglish,
        recovery_candidates,
        recovery_support,
        recovery_terms,
    )

    await index.ensure(docs)
    # Banglish words also search as the in-scope Bangla words they spell; the original words
    # are kept, and the dense side always embeds the question exactly as asked.
    extra = expansions(question, vocabulary(docs)) if banglish else {}
    query = tokens(question) + [t for words in extra.values() for w in words for t in tokens(w)]

    def ranked(scores: list[float]) -> list[str]:
        order = sorted((i for i, s in enumerate(scores) if s > 0), key=lambda i: -scores[i])
        return [docs[i].id for i in order[:depth]]

    lexical = BM25([tokens(d.text) for d in docs])
    # Function words carry no topic. Scoring them let "the"/"of" outrank the only passages
    # that share a content word with the question (QA-01-R3: "Describe the two changes of
    # state" retrieved an unrelated sentence first). Short Bangla words are content.
    topical = [t for t in query if t not in STOP and (len(t) >= 3 or not t.isascii())]
    rankings = [ranked(lexical.scores(topical or query))]
    dense = await index.search(question, docs, depth)
    if extra:
        # A Banglish question is ranked by two lexical views: its words expanded to the scope's
        # Bangla words, and consonant skeletons. Dense embeddings of Latin-script Banglish
        # ranked poorly (Phase A: text-embedding-3-small MRR 0.305; dev set: hash 0.22) and only
        # add noise to fusion, so they inform the abstention gate, not the order.
        from services.api.banglish import skeleton_tokens

        rankings.append(
            ranked(BM25([skeleton_tokens(d.text) for d in docs]).scores(skeleton_tokens(question)))
        )
    else:
        rankings.append([d for d, _ in dense])
    ids = rrf(rankings)
    from services.api.banglish import QUESTION_WORDS

    asked = content_words(question) - QUESTION_WORDS
    text = {d.id: d.text for d in docs}
    found = set().union(*(tokens(text[i]) for i in ids[:k])) if ids else set()
    mixed = bool(BANGLA_WORD.search(question) and LATIN_WORD.search(question))
    _, comparison = recovery_terms(question)
    requires_lexical = bool(
        banglish and vocabulary(docs).by_skeleton and (is_banglish(question) or mixed)
    )
    if requires_lexical:
        if not mixed and not comparison:
            coverage = evidence_coverage(question, [text[i] for i in ids[:k]])
            if coverage:
                grounded = [i for i in ids[:k] if evidence_coverage(question, [text[i]])]
                return Ranked(
                    grounded + [i for i in ids if i not in grounded],
                    coverage,
                    dense[0][1] if dense else 0.0,
                    True,
                    admitted=tuple(grounded),
                )
        # Reuse the existing lexical index. No second embedding request. The alternate
        # ranking can propose evidence but only the original question can admit it.
        alternate = recovery_candidates(question, list(text.values()))
        if alternate and enough_topics(sum(map(bool, alternate)), len(alternate), comparison):
            reranked = ranked(lexical.scores([w for matches in alternate for w in matches]))
            candidates = list(dict.fromkeys(reranked[:12] + ids[:12]))
            supported = [i for i in candidates if recovery_support(question, text[i])]
            if supported:
                return Ranked(supported, 1.0, dense[0][1] if dense else 0.0, True, True)
        return Ranked(ids, 0.0, dense[0][1] if dense else 0.0, True)
    if banglish and re.search(r"(?<!\S)দিয়ে(?!\S)", question) and not LATIN_WORD.search(question):
        # Pooling matches across passages can join a named instrument to an unrelated effect.
        # Require the terms together before allowing an explicit "using X" question through.
        terms = {stem(w) for w in asked - {"দিয়ে"}}
        admitted = tuple(
            i for i in ids[:k] if terms and terms <= {stem(w) for w in tokens(text[i])}
        )
        return Ranked(
            ids, float(bool(admitted)), dense[0][1] if dense else 0.0, True, admitted=admitted
        )
    covered = {w for w in asked if w in found}
    coverage = len(covered) / len(asked) if asked else 0.0
    return Ranked(ids, coverage, dense[0][1] if dense else 0.0)


def retrieval_documents(evidence: Sequence[Evidence]) -> list[Doc]:
    """Headings route to their page's substantive evidence; they cannot consume the context
    budget while displacing the paragraph that actually answers the question. Heading text is
    search metadata only: returned citations still point to the original body spans.
    """
    body_pages = {e.page.id for e in evidence if e.block.kind != "heading"}
    titles: dict[str, list[str]] = {}
    for e in evidence:
        if e.block.kind == "heading":
            titles.setdefault(e.page.id, []).append(
                e.page.original_text[e.block.span_start : e.block.span_end]
            )
    return [
        Doc(
            e.block.id,
            "\n".join(
                titles.get(e.page.id, [])
                + [e.page.original_text[e.block.span_start : e.block.span_end]]
            ),
            getattr(getattr(e, "revision", None), "id", ""),
        )
        for e in evidence
        if e.block.kind != "heading" or e.page.id not in body_pages
    ]


def conflicting_quantities(passages: Sequence[str]) -> bool:
    """Refuse direct conflicts in the same written assertion with different values."""
    assertions: dict[str, str] = {}
    for passage in passages:
        for sentence in re.split(r"[।!?]|(?<!\d)\.(?!\d)", passage.translate(BN_DIGITS)):
            if len(numbers := re.findall(r"\d+(?:\.\d+)?", sentence)) != 1:
                continue
            key = re.sub(r"\d+(?:\.\d+)?", "#", sentence.casefold())
            key = " ".join(key.split())
            if key in assertions and float(assertions[key]) != float(numbers[0]):
                return True
            assertions[key] = numbers[0]
    return False


class HybridRetriever:
    """Scoped hybrid retrieval with honest abstention.

    Returns no evidence (so the tutor abstains) unless the top passages contain enough of the
    question's content words, or the best passage clears a dense-similarity floor. The floors
    come from `services/ingestion/evaluate.py` runs; recalibrate `min_dense` per embedding model.
    """

    def __init__(
        self, index: VectorIndex, k: int = 4, min_coverage: float = 0.5, min_dense: float = 0.75
    ):
        self.index, self.k = index, k
        self.min_coverage, self.min_dense = min_coverage, min_dense

    def supported(self, r: Ranked) -> bool:
        return r.coverage >= self.min_coverage or (
            not r.requires_lexical and r.best_dense >= self.min_dense
        )

    async def retrieve(self, question: str, evidence: Sequence[Evidence]) -> list[Evidence]:
        docs = retrieval_documents(evidence)
        eligible = {d.id for d in docs}
        by_id = {e.block.id: e for e in evidence if e.block.id in eligible}
        routed = route_to_page(
            question,
            [
                (
                    e.block.id,
                    label_number(e.page.printed_page_label),
                    e.page.original_text[e.block.span_start : e.block.span_end],
                )
                for e in by_id.values()
            ],
        )
        if routed is not None:
            return [by_id[i] for i in routed[: self.k]]
        ranked = await hybrid_rank(question, docs, self.index, k=self.k)
        if not self.supported(ranked):
            return []
        usable = ranked.ids if ranked.admitted is None else ranked.admitted
        selected = [by_id[i] for i in usable[: self.k] if i in by_id]
        if conflicting_quantities(
            [e.page.original_text[e.block.span_start : e.block.span_end] for e in selected]
        ):
            return []
        return selected
