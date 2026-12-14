"""Bounded multilingual retrieval for the offline educational tutor."""

import asyncio
from collections import Counter
import json
import re
import unicodedata
from collections.abc import Sequence
from dataclasses import dataclass
from time import perf_counter

from services.api.banglish import (
    QUESTION_WORDS,
    bangla_pivot,
    en_lemma,
    is_banglish,
    recovery_match,
    recovery_terms,
    source_stems,
)
from services.api.claim_check import Verdict, assess
from services.api.query_parts import MAX_PARTS, generic_only, split_parts
from services.api.grounding import Evidence, make_citation, uncertain
from services.api.multilingual_index import SourceDocument, VersionedIndex
from services.api.retrieval import (
    BM25,
    ITEM_REFS,
    PAGE_REFS,
    STOP,
    conflicting_quantities,
    item_marker,
    label_number,
    page_reference,
    retrieval_documents,
    rrf,
    tokens,
)
from services.api.rights import may_retrieve
from services.api.schemas import Citation

MAX_PASSAGES = 4
RERANK_DEPTH = 6
MAX_CONTEXT_BYTES = 12_000
DENSE_DEPTH = 20
PARTS = re.compile(
    # ", and why?" closing a clause is part of it, not a second question (dev4).
    r";|\?(?=\s*\S)|,\s*(?:and\s+(?=(?:what|which|where|how|why)\b\s+\w)|আর\s+)",
    re.I,
)
FOLLOW_UP = re.compile(r"\b(?:it|this|that|they|these|eta|eita|oita|seta|এটি|এটা|সেটা|এগুলো)\b", re.I)
EXTRA_STOP = {
    "it",
    "eta",
    "eita",
    "এটা",
    "এটি",
    "name",
    "called",
    "makes",
    "make",
    "using",
    "uses",
    "gets",
    "happen",
    "happens",
    "boi",
    "bole",
    "nam",
    "korle",
    "hoy",
    "koyta",
    "koto",
    "kivabe",
    "ki",
    "er",
    "ar",
    "কত",
    "কয়টি",
    "কীভাবে",
    "কিভাবে",
    "কেন",
    "কোথা",
    "থেকে",
    "দিয়ে",
    "নাম",
    "বই",
    "হলে",
}
PREMISE = re.compile(r"^(?:why|how)\s+(?:does|do|did|is|are|was|were)\s+", re.I)
CAN_PREMISE = re.compile(r"^why\s+can\s+(.+?)\s+(\w+)(\s.*)?$", re.I)
BN_PREMISE_ASK = re.compile(r"\s*(?:কেন|কীভাবে|কিভাবে)(?=\s|$)")
# A clause that still asks something ("what happens ... and why?") states no premise.
INTERROGATIVE = re.compile(
    r"\b(?:what|who|whom|whose|how\s+(?:many|much))\b"  # not when/which: also conjunctions
    r"|(?:^|\s)(?:কী|কি|কোন|কোনটি|কে|কারা|কাকে|কোথায়|কখন|কত|কয়টি)(?=\s|$)",
    re.I,
)
# Possibility is asked, not asserted: "why could X ...", "X ... পারে, কেন?" state no checkable
# fact. "Why can X ...?" does presuppose "X can ...", and a page saying "X cannot ..." contradicts
# it (R-01): it is checked like any other premise.
MODAL = re.compile(r"\b(?:could|may|might)\b|\bcan\b(?!\s+\w+\s)|পার(?:ে|ি|বে|তে)", re.I)
MEASUREMENT = (
    re.compile(r"\b(?:kilometres?|kilometers?|kilometer|km|কিলোমিটার)\b", re.I),
    re.compile(r"\b(?:litres?|liters?|লিটার)\b", re.I),
    re.compile(r"\b(?:degrees?|celsius|ডিগ্রি|সেলসিয়াস)\b", re.I),
    re.compile(r"\b(?:ph|পিএইচ)\b", re.I),
    re.compile(r"\b(?:dosage|dose|মাত্রা|matra)\b", re.I),
)

DIGITS = str.maketrans("০১২৩৪৫৬৭৮৯٠١٢٣٤٥٦٧٨٩۰۱۲۳۴۵۶۷۸۹", "0123456789" * 3)


def normalize_query(text: str) -> str:
    return " ".join(unicodedata.normalize("NFC", text).translate(DIGITS).split())


def topical(text: str):
    return tuple(
        dict.fromkeys(
            t
            for t in tokens(normalize_query(text))
            if t not in STOP and t not in QUESTION_WORDS and t not in EXTRA_STOP and len(t) >= 2
        )
    )


def term_hits(query, passage: str) -> int:
    words = set(tokens(normalize_query(passage)))
    english = {en_lemma(w) for w in words if w.isascii()}
    bangla = {w for w in words if not w.isascii()}
    stems = {s for word in bangla for s in source_stems(word)}
    return sum(
        w in words
        or en_lemma(w) in english
        or (not w.isascii() and bool(source_stems(w) & stems))
        or (w.isascii() and any(recovery_match(w, b) for b in bangla))
        for w in query
    )


def transformed(question: str, words: set[str]) -> str:
    """Replace only uniquely recoverable Banglish words in the alternate retrieval query."""
    query = normalize_query(question)
    if not is_banglish(query) and not any(not w.isascii() for w in tokens(query)):
        return query
    terms, _ = recovery_terms(query)
    substitutions = {}
    for term in terms:
        if not term.isascii() or len(term) < 3 or "_" in term:
            continue
        matches = {word for word in words if recovery_match(term, word)}
        if len(matches) == 1:
            substitutions[term] = next(iter(matches))
    return re.sub(r"[a-zA-Z]+", lambda m: substitutions.get(m[0].lower(), m[0]), query)


@dataclass(frozen=True)
class Context:
    question: str
    excerpts: tuple[Citation, ...]
    evidence: tuple[Evidence, ...]
    wire_json: str

    @property
    def bytes_used(self) -> int:
        return len(self.wire_json.encode())


def build_context(
    question: str, ranked: Sequence[Evidence], *, max_bytes=MAX_CONTEXT_BYTES
) -> Context:
    selection, citations, passages = [], [], []
    seen_pages = set()
    seen_text = set()

    def encode():
        return json.dumps(
            {"question": question, "source_data": passages},
            ensure_ascii=False,
            separators=(",", ":"),
        )

    wire = encode()
    if len(wire.encode()) > max_bytes:
        return Context(question, (), (), "")
    for e in ranked:
        if len(selection) >= MAX_PASSAGES or uncertain(e) or e.page.id in seen_pages:
            continue
        c = make_citation(e)
        key = " ".join(tokens(c.quote))
        if not key or key in seen_text:
            continue
        passages.append(
            {
                "grade": e.revision.grade_id,
                "subject": e.revision.subject_title,
                "chapter": e.chapter.title,
                "locator": c.model_dump(mode="json"),
            }
        )
        trial = encode()
        if len(trial.encode()) > max_bytes:
            passages.pop()
            continue
        wire = trial
        selection.append(e)
        citations.append(c)
        seen_pages.add(e.page.id)
        seen_text.add(key)
    return Context(question, tuple(citations), tuple(selection), wire)


@dataclass(frozen=True)
class Relevance:
    dense_floor: float = 0.58
    dense_margin: float = 0.035
    coverage: float = 0.55
    # With a cross-encoder: the passage must reach `rerank_floor`, or be the legacy gate's own
    # choice and still reach `rerank_fallback` (romanized questions score low even when right).
    rerank_floor: float = 0.3  # selected on calibration data (docs/v2/f02/final-policy.json)
    rerank_fallback: float = 0.05
    # With an entailment model: a passage contradicting the question's premise at or above
    # this probability turns the answer into an evidence-grounded correction.
    contradiction: float = 0.7  # selected on calibration data (tie with 0.5: the stricter one)


@dataclass(frozen=True)
class RetrievalResult:
    ranked: tuple[str, ...]
    context: Context
    stages: tuple[str, ...]
    attempts: int
    duration_ms: float
    # The question assumes something its own evidence contradicts: answer with a correction.
    misconception: bool = False
    # Parts of the question the scope has no evidence for (the rest is answered: partial).
    unsupported: tuple[str, ...] = ()
    # The question names no topic and has no conversation to resolve it: ask which topic.
    ambiguous: bool = False
    # Of a multi-part question, the parts whose premise the book contradicts (I-01A).
    corrected_parts: tuple[str, ...] = ()


def licensed_documents(records: Sequence[Evidence]) -> list[SourceDocument]:
    by_block = {e.block.id: e for e in records}
    revisions = {e.revision.id: e.revision for e in records}
    if any(not may_retrieve(r, fresh=True) for r in revisions.values()):
        raise ValueError("The source revision is not authorized for this retrieval")
    return [
        SourceDocument(
            d,
            {
                "source_sha256": e.revision.source_sha256,
                "page_sha256": e.page.text_sha256,
                "page_id": e.page.id,
                "pdf_page_index": e.page.pdf_page_index,
                "printed_page_label": e.page.printed_page_label,
                "chapter_id": e.chapter.id,
                "language": e.revision.medium,
                "academic_year": e.revision.edition_year,
                "grade_id": e.revision.grade_id,
                "subject_id": e.revision.subject_id,
            },
            shared_corpus=e.revision.source_kind == "official_pdf",
        )
        for d in retrieval_documents(records)
        if not uncertain(e := by_block[d.id])
    ]


def explicit_premise(question: str) -> str | None:
    """The statement a causal or manner question takes for granted, if it states one.

    "Why does X happen?" and "How does X do Y?" presuppose "X happens" / "X does Y"; the Bangla
    কেন/কীভাবে forms work the same way inside the clause. Only a rule-level contradiction of
    that statement by the chosen passage blocks it; an unsupported paraphrase never does.
    """
    text = normalize_query(question).rstrip(" ?।")
    if MODAL.search(text):
        return None
    statement = None
    if m := CAN_PREMISE.match(text):
        statement = (
            f"{m[1]} can {m[2]}{m[3] or ''}"  # "why can sound travel ..." -> "sound can travel ..."
        )
    elif PREMISE.match(text):
        statement = PREMISE.sub("", text)
    elif BN_PREMISE_ASK.search(text):
        statement = BN_PREMISE_ASK.sub("", text).strip()
    # A premise must say something: "how does it help?" presupposes nothing checkable.
    if not statement or INTERROGATIVE.search(statement) or len(topical(statement)) < 2:
        return None
    return statement


def admissible(original: str, passage: str, premise_source: str = "") -> bool:
    """Checks every answer passage must pass, whichever relevance signal chose it."""
    # A requested quantity must be present when the question supplies operands, units or
    # numeric premises. Never silently borrow numbers from another page.
    operands = set(re.findall(r"\d+", normalize_query(original)))
    if not operands <= set(re.findall(r"\d+", normalize_query(passage))):
        return False
    return not any(unit.search(original) and not unit.search(passage) for unit in MEASUREMENT)


# "X কাকে বলে?", "X কী?", "What is X?", "Define X": the term a definition question asks about.
DEFINITION_ASK = (
    re.compile(r"^(.{2,40}?)\s+(?:কাকে|কারে)\s+(?:বলে|বলা\s+হয়)", re.I),
    re.compile(
        r"^(?:what\s+(?:is|are)\s+(?:an?\s+|the\s+)?|define\s+(?:an?\s+|the\s+)?)"
        r"([^?.,]{2,40}?)\s*[?.]?$",
        re.I,
    ),  # fmt: skip
)
DEFINES = re.compile(
    r"বলা\s+হয়|বলে(?=[\s।,]|$)|হলো|হচ্ছে|\b(?:is|are)\s+(?:called|known\s+as|defined\s+as)\b"
    r"|\bmeans\b|\brefers\s+to\b",
    re.I,
)


def defined_term(question: str) -> str | None:
    q = normalize_query(question).strip(" ?।")
    for pattern in DEFINITION_ASK:
        m = pattern.match(q)
        if m and m.group(1).strip():
            return m.group(1).strip()
    return None


def defines(passage: str, term: str) -> bool:
    """Does a sentence of the passage both name the term and define it?"""
    head = term.split()[-1].casefold()[:6]  # inflected forms: শ্রমণদের, পরমাণুর
    return any(
        head in sentence.casefold() and DEFINES.search(sentence)
        for sentence in re.split(r"(?<=[.!?।])\s+", normalize_query(passage))
    )


POSSIBLE = re.compile(r"(?<!\S)(?:যায়|যাবে|পারে|পারি|পারবে|jay|jabe|pare|pari|parbe)(?=[\s?।.,]|$)")


def negated(text: str) -> bool:
    from services.api.claim_check import _negated

    return _negated(text)


def rule_contradicts(passage: str, premise_source: str) -> bool:
    premise = explicit_premise(premise_source)
    return bool(premise) and assess(premise, [passage]).verdict == Verdict.CONTRADICTED


def candidate_queries(question: str, vocab: set[str]) -> set[str]:
    """Every string `plan` may send to the dense index for this question (no follow-up),
    so an external embedder can be asked once, in bulk, and cached."""
    query = normalize_query(question)
    if page_reference(query)[0] is not None:
        for pattern in (*PAGE_REFS, *ITEM_REFS):
            query = pattern.sub("", query, count=1)
    out = set()
    for part in (q.strip(" ,?") for q in PARTS.split(query) if q.strip(" ,?")):
        alt = transformed(part, vocab)
        out |= {part, alt, " ".join(topical(part))}
        if is_banglish(part):  # plan searches the Bangla-script reading first (R-02)
            out.add(bangla_pivot(part, vocab))
    return {q for q in out if q}


class MultilingualRetriever:
    def __init__(self, index: VersionedIndex, gate=Relevance(), reranker=None, entailment=None):
        self.index, self.gate = index, gate
        self.reranker, self.entailment = reranker, entailment

    async def misconception(self, passage: str, premise_source: str) -> bool:
        """Does the chosen passage contradict what the question takes for granted?"""
        if rule_contradicts(passage, premise_source):
            return True
        premise = explicit_premise(premise_source)
        # "Why can X ...?" is checked by rule only (an explicit "cannot" in the passage): the
        # entailment model is not trusted with possibility questions (R-01).
        if (
            premise is None
            or self.entailment is None
            or CAN_PREMISE.match(normalize_query(premise_source).rstrip(" ?।"))
            # A negated premise ("why can't X be measured with a ruler?") is checked by rule
            # only (R-03): the model reads a later "there is a way to measure X" as a
            # contradiction. A flipped negation is still caught by the rule above.
            or negated(premise)
            # ... and so is a Bangla/Banglish possibility ("পরিধি মাপা যায়", "mapa jay"), as
            # English "why can X ...?" already is (R-01).
            or POSSIBLE.search(premise)
        ):
            return False
        # Whole passage only: a sentence-by-sentence check with an entailment veto helped the
        # development set (dev4) but lost on the fresh holdout4 (9 Dec), so it was not kept.
        judged = await self.entailment.judge(passage, premise)
        return judged.contradiction >= self.gate.contradiction

    async def warm(self) -> None:
        """Load the local models with a fixed, content-free input."""
        embed = getattr(self.index.embedder, "embed_queries", None)
        if embed is not None:
            await embed(["warm-up"])
        if self.reranker is not None:
            await self.reranker.score("warm-up", ["warm-up"])
        if self.entailment is not None:
            await self.entailment.judge("warm-up", "warm-up")

    async def rank(self, original: str, query: str, docs, lexical, pivot: str | None = None):
        ranked, legacy = await self._legacy_rank(original, query, docs, lexical)
        by_id = {d.doc.id: d.doc.text for d in docs}
        if self.reranker is None or not ranked or not topical(original):
            if legacy is not None and not admissible(original, by_id[legacy]):
                legacy = None
            flagged = legacy is not None and await self.misconception(by_id[legacy], original)
            return ranked, legacy, flagged
        top = ranked[:RERANK_DEPTH]
        texts = [by_id[key] for key in top]
        # Romanized Bangla is scored in its Bangla-script reading: the cross-encoder barely
        # recognizes the romanized form, and unmatched Latin words stay in the pivot anyway.
        scores = await self.reranker.score(pivot or original, texts)
        relevance = dict(zip(top, scores))
        reranked = sorted(top, key=lambda key: (-relevance[key], top.index(key)))
        reranked += ranked[RERANK_DEPTH:]
        best = reranked[0]
        # A definition question prefers the passage that defines the term over one that only
        # mentions it (R-03: an exercise page outranked the defining page). Only among the
        # reranked passages that clear the floor; nothing new is added, the floor is unchanged.
        term = defined_term(pivot or original)
        if term and relevance[best] >= self.gate.rerank_floor and not defines(by_id[best], term):
            best = next(
                (k for k in reranked[:RERANK_DEPTH]
                 if relevance[k] >= self.gate.rerank_floor and defines(by_id[k], term)),
                best,
            )  # fmt: skip
            reranked = [best] + [k for k in reranked if k != best]
        if relevance[best] >= self.gate.rerank_floor:
            pick = best
        elif legacy is not None and relevance.get(legacy, 0.0) >= self.gate.rerank_fallback:
            pick = legacy
        else:
            return reranked, None, False
        if not admissible(original, by_id[pick]):
            return reranked, None, False
        return reranked, pick, await self.misconception(by_id[pick], pivot or original)

    async def _legacy_rank(self, original: str, query: str, docs, lexical):
        words = topical(original)
        by_id = {d.doc.id: d.doc.text for d in docs}
        scores = lexical.scores(tokens(query))
        lexical_ids = [
            docs[i].doc.id
            for i in sorted(range(len(scores)), key=lambda i: (-scores[i], i))[:DENSE_DEPTH]
            if scores[i] > 0
        ]
        dense = dict(await self.index.search(query, docs, DENSE_DEPTH))
        fused = rrf([lexical_ids, list(dense)])
        counts = {key: term_hits(words, by_id[key]) for key in fused}
        coverage = {key: counts[key] / max(len(words), 1) for key in fused}
        # A continuous, multilingual rerank over the fused shortlist. Keep rank ties stable.
        ranked = sorted(
            fused,
            key=lambda key: -(
                dense.get(key, 0) + 0.20 * coverage[key] + 0.025 * (key in lexical_ids)
            ),
        )
        if not ranked or not words:
            return ranked, None
        best = ranked[0]
        score = dense.get(best, 0.0)
        rival = max((dense.get(key, 0.0) for key in ranked[1:]), default=0.0)
        grounded = counts[best] >= min(2, len(words)) and coverage[best] >= self.gate.coverage
        distinct = score >= self.gate.dense_floor and score - rival >= self.gate.dense_margin
        if len(words) == 2 and counts[best] < 2:
            return ranked, None
        if not grounded and not distinct:
            return ranked, None
        return ranked, best

    async def plan(
        self,
        question: str,
        records: Sequence[Evidence],
        prior: Sequence[Evidence] = (),
    ) -> RetrievalResult:
        start = perf_counter()
        stages = ["normalize", "authorize_scope"]
        query = normalize_query(question)
        # A follow-up names its subject by pronoun ("explain it more simply") or asks only for
        # more of the same ("give another example"): bind it to the previous turn's pages.
        meta = bool(prior) and generic_only(topical(query))
        if prior and (FOLLOW_UP.search(query) or meta):
            prior_ids = {e.page.id for e in prior}
            records = [e for e in records if e.page.id in prior_ids]
            stages.append("bind_follow_up")
        elif not prior and topical(query) and generic_only(topical(query)):
            # "Explain the process." names no topic and has no conversation to resolve it.
            stages += ["ambiguous", "abstain"]
            return RetrievalResult(
                (), build_context(question, ()), tuple(stages), 0,
                (perf_counter() - start) * 1000, ambiguous=True,
            )  # fmt: skip
        docs = licensed_documents(records)
        by_block = {e.block.id: e for e in records}
        ranked, picks, attempts, corrected, unsupported = [], [], 0, False, []
        corrected_parts: list[str] = []
        explicit_page, problem = page_reference(query)
        if explicit_page is not None:
            docs = [
                d for d in docs if label_number(d.metadata["printed_page_label"]) == explicit_page
            ]
            for pattern in PAGE_REFS:
                query = pattern.sub("", query, count=1)
            if problem is not None:
                docs = [d for d in docs if item_marker(problem).search(d.doc.text)]
                for pattern in ITEM_REFS:
                    query = pattern.sub("", query, count=1)
        parts = split_parts(query)
        if docs and (
            (not topical(query) and (explicit_page is not None or "bind_follow_up" in stages))
            or (meta and "bind_follow_up" in stages)
        ):
            context = build_context(question, [by_block[d.doc.id] for d in docs])
            stages += ["verified_locator", "context", "excerpt" if context.evidence else "abstain"]
            return RetrievalResult(
                tuple(d.doc.id for d in docs),
                context,
                tuple(stages),
                0,
                (perf_counter() - start) * 1000,
            )
        if docs and len(question.encode()) <= MAX_CONTEXT_BYTES and 1 <= len(parts) <= MAX_PARTS:
            await self.index.ensure(docs)
            lexical = BM25([tokens(normalize_query(d.doc.text)) for d in docs])
            # Most frequent first (R-03): when two of the book's words sound alike in Banglish
            # (ধনী, ধ্বনি: both "dhoni"), the pivot takes the one the scope actually uses more.
            counts = Counter(w for d in docs for w in tokens(d.doc.text) if not w.isascii())
            vocab = tuple(w for w, _ in sorted(counts.items(), key=lambda x: (-x[1], x[0])))
            stages += ["retrieve", "fuse", "rerank", "assess"]
            if len(parts) > 1:
                stages.append(f"decompose:{len(parts)}")
            retry_available = True

            def searches(part):
                alt = transformed(part, vocab)
                pivot = bangla_pivot(part, vocab) if self.reranker and is_banglish(part) else None
                # Romanized Bangla is searched in its Bangla-script reading too (R-02): BM25 and
                # the dense index match the book's own spelling; the romanized form is the retry.
                search = pivot if pivot and pivot != part else alt if alt != part else part
                # A pronoun uses a source title as supplemental search context, never a
                # previous student's prose. The candidate scope is already pinned above.
                if prior and "bind_follow_up" in stages:
                    search = f"{prior[0].page.section_title} {search}"
                return alt, search, pivot

            # First passes run together so the parts share model passes; the one bounded
            # retry below still goes, in part order, to the first part that needs it.
            plans = [searches(part) for part in parts]
            firsts = await asyncio.gather(*(
                self.rank(part, search, docs, lexical, pivot)
                for part, (_, search, pivot) in zip(parts, plans)
            ))  # fmt: skip
            for part, (alt, search, pivot), first in zip(parts, plans, firsts):
                attempts += 1
                ranking, picked, flagged = first
                if (
                    picked is None
                    and retry_available
                    and (alt != part or search != part or len(topical(part)) >= 3)
                ):
                    retry_available = False
                    alternate = part if search != part else " ".join(topical(part))
                    if alternate != search:
                        stages.append("retry")
                        attempts += 1
                        retry_rank, picked, flagged = await self.rank(
                            part, alternate, docs, lexical, pivot
                        )
                        ranking = rrf([ranking, retry_rank])
                ranked = rrf([ranked, ranking])
                corrected = corrected or (picked is not None and flagged)
                if picked is not None and flagged:
                    corrected_parts.append(part)
                if picked is None:
                    # Answer what the book supports; name what it does not (never invent it).
                    unsupported.append(part)
                    continue
                picks.append(by_block[picked])
        # Multi-part requests require each part's evidence within the same bounded context.
        context = build_context(question, picks)
        if len(context.evidence) < len({e.page.id for e in picks}) or conflicting_quantities(
            [c.quote for c in context.excerpts]
        ):
            context = build_context(question, ())
        stages += ["context", "excerpt" if context.evidence else "abstain"]
        if corrected and context.evidence:
            stages.append("misconception")
        if unsupported and context.evidence:
            stages.append("partial")
        return RetrievalResult(
            tuple(ranked),
            context,
            tuple(stages),
            attempts,
            (perf_counter() - start) * 1000,
            misconception=corrected and bool(context.evidence),
            unsupported=tuple(unsupported) if context.evidence else (),
            corrected_parts=tuple(corrected_parts)
            if corrected and context.evidence and len(parts) > 1
            else (),
        )

    async def retrieve(self, question, records):
        return (await self.plan(question, records)).context.evidence
