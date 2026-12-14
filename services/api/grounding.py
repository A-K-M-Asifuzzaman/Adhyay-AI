"""Independent, exact-extractive verification. No model ID or generated assertion is proof."""

import re
from dataclasses import dataclass
from typing import Protocol, Sequence

from services.api.schemas import Answer, Citation, Scope
from services.api.sources import (
    BlockRow,
    ChapterRow,
    PageRow,
    RevisionRow,
    checked_page,
    digest,
)
from services.api.rights import student_visible


@dataclass(frozen=True)
class Evidence:
    revision: RevisionRow
    chapter: ChapterRow
    page: PageRow
    block: BlockRow


def in_scope(e: Evidence, scope: Scope) -> bool:
    r, c, p, b = e.revision, e.chapter, e.page, e.block
    return (
        student_visible(r)
        and r.book_id == scope.book_id
        and r.edition_id == scope.edition_id
        and r.id == scope.revision_id
        and r.grade_id == f"grade-{scope.grade}"
        and r.medium == scope.medium
        and scope.track == "general_secondary"
        and (scope.chapter_ids is None or c.id in scope.chapter_ids)
        and c.revision_id == r.id
        and (scope.page_id is None or p.id == scope.page_id)
        and p.chapter_id == c.id
        and p.revision_id == r.id
        and b.page_id == p.id
    )


def asset_path(r: RevisionRow) -> str:
    """Where the device reads the original PDF: an official NCTB book always from NCTB's own
    distribution (content_policy), anything else from this API."""
    from services.api.content_policy import official_pdf_url

    if r.source_kind == "official_pdf" and (url := official_pdf_url(r.book_id)):
        return url
    return f"/v1/catalog/books/{r.book_id}/source.pdf?revision_id={r.id}"


def make_citation(e: Evidence) -> Citation:
    r, p, b = e.revision, e.page, e.block
    checked_page(r, p)
    if (
        not 0 <= b.span_start < b.span_end <= len(p.original_text)
        or b.span_end - b.span_start > 4000
    ):
        from services.api.responses import ApiError
        from services.api.schemas import ErrorCode

        raise ApiError(503, ErrorCode.dependency_unavailable, "Source span unavailable.")
    return Citation(
        id=b.citation_id,
        source_chunk_id=b.id,
        source_page_id=p.id,
        book_id=r.book_id,
        edition_id=r.edition_id,
        revision_id=r.id,
        source_kind=r.source_kind,
        source_sha256=r.source_sha256,
        page_text_sha256=p.text_sha256,
        pdf_page_index=p.pdf_page_index,
        printed_page_label=p.printed_page_label,
        span_start=b.span_start,
        span_end=b.span_end,
        quote=p.original_text[b.span_start : b.span_end],
        verification_status="unverified",
        pdf_asset_path=asset_path(r),
        offset_unit="unicode_code_points",
        highlight_mode="text_span_beside_pdf",
    )


def verify_citation(candidate: Citation, records: Sequence[Evidence], scope: Scope) -> Citation:
    # IDs narrow the lookup only. Ambiguous records and every mismatched field fail closed.
    matches = [e for e in records if e.block.id == candidate.source_chunk_id]
    if len(matches) != 1:
        raise ValueError("missing or ambiguous locator")
    e = matches[0]
    if not in_scope(e, scope):
        raise ValueError("out-of-scope evidence")
    checked_page(e.revision, e.page)
    b, p = e.block, e.page
    if not 0 <= b.span_start < b.span_end <= len(p.original_text):
        raise ValueError("invalid span")
    if digest(p.original_text) != p.text_sha256:
        raise ValueError("text checksum mismatch")
    expected = make_citation(e)
    # Never accept provider-supplied verification_status as an input assertion.
    if candidate.model_dump(exclude={"verification_status"}) != expected.model_dump(
        exclude={"verification_status"}
    ):
        raise ValueError("citation mismatch")
    return expected.model_copy(update={"verification_status": "verified_excerpt"})


MIN_SUPPORT = 0.5


def supported_by(claim: str, quotes: Sequence[str], semantic=None) -> bool:
    """Whether a generated claim is supported by its cited excerpts (QA-01-R4 hybrid).

    Layers B and C (`claim_check.assess`) decide alone unless a semantic judgment is supplied;
    with one, `semantic_verifier.decide` applies the hybrid rule. Not semantic entailment by
    itself: see docs/qa-01-r4/SEMANTIC-VERIFICATION-ARCHITECTURE.md.
    """
    from services.api.claim_check import assess
    from services.api.semantic_verifier import decide

    return decide(assess(claim, quotes), semantic)


def _legacy_supported_by(claim: str, quotes: Sequence[str]) -> bool:
    """The QA-01 audited lexical check, kept only to measure the change (not used).

    Numbers and formulas go through `numeric.check`: arithmetic written in the claim must hold
    exactly and take its inputs from the excerpts (the result need not be printed there); any
    other number must appear, with the same unit, in a cited sentence on the same topic.
    Words: at least half of the claim's content words (3+ letters) appear in the excerpts. A
    worked example with at most one word ("উদাহরণ: ১/২ + ১/৪ = ৩/৪") is judged by its numbers.

    ponytail: lexical proxy for entailment. It rejects invented terms, numbers and unrelated
    claims, not subtle misreadings; an NLI or model-judge check plus teacher review is the
    upgrade path.
    """
    from services.api.numeric import check, numbers, normalize
    from services.api.retrieval import tokens

    result = check(claim, list(quotes))
    if not result.ok:
        return False
    has_numbers = bool(numbers(normalize(claim)))
    words = {t for t in tokens(normalize(claim)) if len(t) >= 3 and not t.isdigit()}
    if not (has_numbers or words):
        return False
    if has_numbers and len(words) <= 1:
        return True
    source_words = {t for q in quotes for t in tokens(normalize(q))}
    return len(words & source_words) / len(words) >= MIN_SUPPORT


def claim_content(text: str, printed_labels: Sequence[str | None]) -> str:
    """A leading page locator is attested by citation metadata, not a scientific number.
    Every cited page must agree; all quantities in the remaining claim are checked normally.
    """
    from services.api.numeric import BN_DIGITS

    patterns = (
        r"^(?:on\s+)?(?:printed\s+)?page\s+([A-Za-z]*-?\d+)\b\s*[:,]?\s*",
        r"^(?:পৃষ্ঠা|পাতা)\s*(\d+)\s*[:,]?\s*",
        r"^(\d+)\s*(?:নম্বর|নং)?\s*(?:পাতা[য়য়ায়েয়]*|পৃষ্ঠা[রয়য়েয়]*)\s*[:,]?\s*",
    )
    normalized = text.translate(BN_DIGITS)
    for pattern in patterns:
        match = re.match(pattern, normalized, flags=re.IGNORECASE)
        if match:
            labels = {str(label).translate(BN_DIGITS).casefold() for label in printed_labels}
            if labels != {match.group(1).casefold()}:
                raise ValueError("Claim page locator differs from cited printed pages")
            return normalized[match.end() :]
    return text


class UncertainEvidence(ValueError):
    """The answer would rest on OCR text the quality gate could not trust."""

    def __init__(self, labels: Sequence[str]):
        super().__init__("uncertain OCR evidence")
        self.labels = list(labels)


def uncertain(e: Evidence) -> bool:
    """OCR text the quality gate stored as pdf_fallback (garbled numbers, formulas, diagram
    labels). Born-digital text is exact even in a pdf_fallback block."""
    return getattr(e.revision, "text_source", None) == "ocr" and e.block.kind == "pdf_fallback"


def uncertain_answer(evidence: Sequence[Evidence], language: str) -> Answer:
    """Say so, and point to the original page, instead of answering from unreadable text."""
    labels = sorted(
        {e.page.printed_page_label or f"PDF {e.page.pdf_page_index + 1}" for e in evidence}
    )
    pages = ", ".join(labels)
    if language == "bn":
        text = f"পৃষ্ঠা {pages}-এর লেখা (সংখ্যা, সূত্র বা চিত্র) স্ক্যান থেকে নির্ভরযোগ্যভাবে পড়া যায়নি। মূল পৃষ্ঠাটি দেখে নাও।"
    else:
        text = f"The text on page {pages} (numbers, formulas or diagrams) could not be read reliably from the scan. Please check the original page."
    return Answer(
        answer_status="unsupported",
        text=text,
        claims=[],
        citations=[],
        limitations=["Not answered: the only matching text came from unreliable OCR."],
    )


NOTICES = {
    # Phase E-02: why a live AI explanation was not attempted or could not be completed.
    "ai_unavailable": (
        "AI explanations are unavailable right now, so the textbook's own words are shown.",
        "এই মুহূর্তে এআই ব্যাখ্যা পাওয়া যাচ্ছে না, তাই বইয়ের নিজের কথা দেখানো হলো।",
    ),
    "usage_limit": (
        "You have reached your AI explanation limit for now. Textbook mode is still available.",
        "এখনকার মতো তোমার এআই ব্যাখ্যার সীমা শেষ হয়েছে। বইয়ের অংশ দেখা এখনও যাবে।",
    ),
    # F-02: the question takes for granted something its own textbook evidence contradicts.
    "misconception": (
        "Your question assumes something your book says differently. Here is what the book says.",
        "তোমার প্রশ্নে এমন কিছু ধরে নেওয়া হয়েছে যা বইয়ে অন্যভাবে বলা আছে। বই যা বলে তা নিচে দেওয়া হলো।",
    ),
}


def extractive_answer(
    evidence: Sequence[Evidence], language: str, notice: str | None = None
) -> Answer:
    """The textbook's own words for the retrieved evidence: shown instead of a generated
    explanation that could not be verified (QA-01-R4), or that was not attempted (`notice`,
    Phase E-02). Abstains when nothing was retrieved."""
    note = [NOTICES[notice][language == "bn"]] if notice else []
    if not evidence:
        return Answer(
            notice=notice,
            answer_status="not_found",
            text=(
                "নির্বাচিত অধ্যায়ে এই প্রশ্নের উত্তর পাওয়া যায়নি।"
                if language == "bn"
                else "The selected chapters do not answer this question."
            ),
            claims=[],
            citations=[],
            limitations=note,
        )
    citations = [make_citation(e) for e in evidence]
    return Answer(
        notice=notice,
        answer_status="grounded",
        text="\n\n".join(c.quote for c in citations),
        claims=[
            {"text": c.quote, "citation_ids": [c.id], "support_status": "excerpt_only"}
            for c in citations
        ],
        citations=citations,
        limitations=note
        or [
            "তৈরি করা ব্যাখ্যাটি বইয়ের অংশের সাথে মেলানো যায়নি, তাই বইয়ের নিজের কথা দেখানো হলো।"
            if language == "bn"
            else "The generated explanation could not be verified against the textbook, so the "
            "textbook's own words are shown instead."
        ],
    )


def verify_answer(
    answer: Answer,
    records: Sequence[Evidence],
    scope: Scope,
    judgments: dict | None = None,
    accepted: frozenset[str] | set[str] = frozenset(),
) -> Answer:
    """`judgments`: semantic judgments by claim digest (QA-01-R4), made before this call.
    `accepted`: digests a semantic verifier accepted when the turn was created; a replay accepts
    the same claim text over the same excerpts without a new model call."""
    answer = Answer.model_validate(answer.model_dump())
    from services.api.modes import verify_study

    from services.api.reference import verify_extras

    if answer.answer_status in {"not_found", "unsupported", "needs_clarification"}:
        if answer.claims or answer.citations:
            raise ValueError("abstention cannot cite")
        verify_study(answer)  # only the maths engine's steps can accompany an abstention
        verify_extras(answer, records)
        return answer
    # A partial answer is a grounded answer to the covered parts: verified the same way.
    if answer.answer_status not in ("grounded", "partial"):
        raise ValueError("only exact grounded answers supported by this verifier")
    citations = [verify_citation(c, records, scope) for c in answer.citations]
    by_id = {c.id: c for c in citations}
    used = []
    unsure = [e for e in records if uncertain(e) and e.block.citation_id in by_id]
    if unsure:
        raise UncertainEvidence([e.page.printed_page_label for e in unsure])
    for claim in answer.claims:
        if claim.support_status == "model_cited":
            content = claim_content(
                claim.text, [by_id[i].printed_page_label for i in claim.citation_ids]
            )
            quotes = [by_id[i].quote for i in claim.citation_ids]
            from services.api.semantic_verifier import digest

            key = digest(content, quotes)
            if key not in accepted and not supported_by(
                content, quotes, (judgments or {}).get(key)
            ):
                raise ValueError("generated claim not supported by its excerpts")
        elif (
            len(claim.citation_ids) != 1
            or claim.text != by_id[claim.citation_ids[0]].quote
            or claim.support_status != "excerpt_only"
        ):
            raise ValueError("claim is not the verified excerpt")
        used.extend(claim.citation_ids)
    if set(used) != set(by_id) or answer.text != "\n\n".join(c.text for c in answer.claims):
        raise ValueError("unverified prose or unused evidence")
    verified = answer.model_copy(update={"citations": citations})
    verify_study(verified)
    verify_extras(verified, records)
    return verified


class TutorProvider(Protocol):
    async def generate(
        self, question: str, language: str, evidence: Sequence[Evidence]
    ) -> Answer: ...


class EmbeddingProvider(Protocol):
    """Future backend-only OpenAI large/small benchmark seam; not instantiated in this slice."""

    async def embed(self, texts: Sequence[str], *, model: str) -> Sequence[Sequence[float]]: ...


class EvidenceRetriever(Protocol):
    """Future scoped Qdrant + BM25 + RRF/reranking seam; PostgreSQL revalidation remains mandatory."""

    def retrieve(self, question: str, evidence: Sequence[Evidence]) -> Sequence[Evidence]: ...


QUESTIONS = {
    "what does evaporation do?": ("demo-r1-p1-evaporation",),
    "what is condensation?": ("demo-r1-p2-condensation",),
    "describe the two changes of state.": ("demo-r1-p1-evaporation", "demo-r1-p2-condensation"),
}


class DemoRetriever:
    def retrieve(self, question: str, evidence: Sequence[Evidence]) -> Sequence[Evidence]:
        ids = QUESTIONS.get(question.strip().casefold(), ())
        return [e for key in ids for e in evidence if e.block.id == key]


class DeterministicTutor:
    async def generate(self, question: str, language: str, evidence: Sequence[Evidence]) -> Answer:
        medium = {"en": "english", "bn": "bangla"}.get(language)
        bangla = bool(evidence) and evidence[0].revision.medium == "bangla"
        limitations = [
            "DEMONSTRATION CONTENT - self-authored Bangla text, not NCTB."
            if bangla
            else "DEMONSTRATION CONTENT - original English fixture, not NCTB.",
            "Exact excerpts only; no generative reasoning or curriculum validation.",
        ]
        # Excerpts are quoted as printed, so the question's language must be the book's.
        if not evidence or any(e.revision.medium != medium for e in evidence):
            return Answer(
                answer_status="unsupported",
                text="No supported answer in this demo scope.",
                claims=[],
                citations=[],
                limitations=limitations,
            )
        citations = [make_citation(e) for e in evidence]
        return Answer(
            answer_status="grounded",
            text="\n\n".join(c.quote for c in citations),
            claims=[
                {"text": c.quote, "citation_ids": [c.id], "support_status": "excerpt_only"}
                for c in citations
            ],
            citations=citations,
            limitations=limitations,
        )
