"""Proposed v1 wire types. No curriculum facts or provider credentials live here."""

from enum import StrEnum
from typing import Annotated, Generic, Literal, TypeVar
from uuid import UUID

from pydantic import BaseModel, ConfigDict, Field, HttpUrl, model_validator

Id = Annotated[str, Field(min_length=1, max_length=128, pattern=r"^[A-Za-z0-9_.:-]+$")]
Text = Annotated[str, Field(min_length=1, max_length=4000)]
Grade = Annotated[int, Field(ge=6, le=10)]
Sha256 = Annotated[str, Field(pattern=r"^[a-f0-9]{64}$")]
T = TypeVar("T")


class Wire(BaseModel):
    model_config = ConfigDict(extra="forbid")


class Envelope(Wire, Generic[T]):
    status: Literal["mock", "live"]
    request_id: UUID
    contract_version: Literal["1.0.0-draft.1"] = "1.0.0-draft.1"
    data: T


class Page(Wire, Generic[T]):
    items: list[T]
    next_cursor: str | None = None


class ErrorCode(StrEnum):
    unauthenticated = "unauthenticated"
    forbidden = "forbidden"
    not_found = "not_found"
    conflict = "conflict"
    validation_error = "validation_error"
    quota_exceeded = "quota_exceeded"
    capability_disabled = "capability_disabled"
    dependency_unavailable = "dependency_unavailable"
    timeout = "timeout"
    version_mismatch = "version_mismatch"
    internal_error = "internal_error"
    cancelled = "cancelled"


class ErrorDetail(Wire):
    code: ErrorCode
    message: str
    retryable: bool


class ErrorResponse(Wire):
    status: Literal["mock", "live"]
    request_id: UUID
    contract_version: Literal["1.0.0-draft.1"] = "1.0.0-draft.1"
    error: ErrorDetail


class ProfilePatch(Wire):
    display_name: Annotated[str, Field(min_length=1, max_length=80)] | None = None
    grade: Grade | None = None
    medium: Literal["bangla", "english"] | None = None
    language: Literal["bn", "en"] | None = None


class Profile(Wire):
    uid: Id
    display_name: str
    grade: Grade | None
    medium: Literal["bangla", "english"]
    language: Literal["bn", "en"]
    role: Literal["student", "teacher", "admin"]


class RevisionAvailability(Wire):
    """Whether an exact revision is still available to the learner, and whether a copy of it
    may stay on their device. The same answer for an unknown revision as for a hidden one."""

    revision_id: Id
    available: bool
    offline_copy: bool


class TutorMode(Wire):
    id: str
    # False: accepted by the schema but not offered by this server (the UI must not show it).
    available: bool


class Capabilities(Wire):
    catalog: bool
    tutor: bool
    assessments: bool
    analytics: bool
    image_upload: bool
    jev_mode: Literal["off", "shadow"]
    curriculum_status: Literal["mock", "empty", "verified_subset"]
    # R-03: every tutor mode the schema knows, with whether this server offers it.
    tutor_modes: list[TutorMode] = []


class GradeItem(Wire):
    id: Id
    grade: Grade


class CatalogueEdition(Wire):
    id: Id
    year: Annotated[int, Field(ge=2000, le=2100)]


class PageSearchHit(Wire):
    page_id: Id
    chapter_id: Id
    section_id: Id
    printed_page_label: str


class Subject(Wire):
    id: Id
    title: Text
    provenance_status: Literal["mock", "verified", "unverified"]


class Book(Wire):
    revision_id: Id | None = None
    id: Id
    subject_id: Id
    title: Text
    edition_id: Id
    edition_year: Annotated[int, Field(ge=2000, le=2100)]
    grades: Annotated[list[Grade], Field(min_length=1, max_length=5)]
    medium: Literal["bangla", "english"]
    track: Literal["general_secondary"]
    origin_url: HttpUrl | None
    source_sha256: Sha256 | None
    provenance_status: Literal["mock", "verified", "unverified"]
    rights_status: Literal[
        "unknown", "source_link_only", "rehosting_authorized", "synthetic", "learner_copy"
    ]
    ingestion_status: Literal["mock", "pending", "review_required", "indexed", "rejected"]
    pdf_page_count: Annotated[int, Field(ge=1)] | None


class Chapter(Wire):
    revision_id: Id | None = None
    id: Id
    book_id: Id
    title: Text
    order: Annotated[int, Field(ge=0)]
    mapping_status: Literal["mock", "review_required", "verified"]
    has_practice_questions: bool | None = None


class ContentBlock(Wire):
    id: Id
    order: Annotated[int, Field(ge=0)]
    kind: Literal["heading", "paragraph", "pdf_fallback"]
    text: Text
    source_page_id: Id
    span_start: Annotated[int, Field(ge=0)]
    span_end: Annotated[int, Field(ge=1)]
    citation_id: Id


class Section(Wire):
    revision_id: Id | None = None
    # Self-authored demonstration content, or a book from an external rights holder (which is
    # shown only with its attribution).
    source_kind: Literal["official_pdf", "synthetic_fixture"] | None = None
    # Credit the rights holder requires wherever this text is shown (None: none required).
    attribution: str | None = None
    blocks: list[ContentBlock] | None = None
    id: Id
    chapter_id: Id
    title: Text
    source_page_ids: list[Id]


class SourcePage(Wire):
    revision_id: Id | None = None
    # Credit the rights holder requires wherever this text is shown (None: none required).
    attribution: str | None = None
    extraction_method: str | None = None
    extraction_confidence: Annotated[float, Field(ge=0, le=1)] | None = None
    representation: Literal["structured", "pdf_fallback"] | None = None
    pdf_asset_path: str | None = None
    offset_unit: Literal["unicode_code_points"] | None = None
    id: Id
    book_id: Id
    edition_id: Id
    source_kind: Literal["official_pdf", "synthetic_fixture"]
    pdf_page_index: Annotated[int, Field(ge=0)] | None
    printed_page_label: str | None
    original_text: Annotated[str, Field(max_length=100000)]
    text_sha256: Sha256
    source_sha256: Sha256
    origin_url: HttpUrl | None
    provenance_status: Literal["mock", "verified", "unverified"]

    @model_validator(mode="after")
    def official_page_has_locator(self):
        if self.source_kind == "official_pdf" and (
            self.pdf_page_index is None or self.origin_url is None
        ):
            raise ValueError("official_pdf requires a PDF index and origin URL")
        if self.source_kind == "synthetic_fixture" and self.provenance_status != "mock":
            raise ValueError("synthetic evidence must be marked mock")
        return self


class Citation(Wire):
    revision_id: Id | None = None
    # Self-authored demonstration content, or a book from an external rights holder (which is
    # shown only with its attribution).
    source_kind: Literal["official_pdf", "synthetic_fixture"] | None = None
    # Credit the rights holder requires wherever this text is shown (None: none required).
    attribution: str | None = None
    pdf_asset_path: str | None = None
    offset_unit: Literal["unicode_code_points"] | None = None
    highlight_mode: Literal["text_span_beside_pdf"] | None = None
    id: Id
    source_chunk_id: Id
    source_page_id: Id
    book_id: Id
    edition_id: Id
    source_sha256: Sha256
    page_text_sha256: Sha256
    pdf_page_index: Annotated[int, Field(ge=0)] | None
    printed_page_label: str | None
    span_start: Annotated[int, Field(ge=0)]
    span_end: Annotated[int, Field(ge=1)]
    quote: Text
    verification_status: Literal["mock", "verified_excerpt", "unverified"]

    @model_validator(mode="after")
    def ordered_span(self):
        if self.span_end <= self.span_start:
            raise ValueError("span_end must exceed span_start")
        return self


class Scope(Wire):
    revision_id: Id | None = None
    grade: Grade
    medium: Literal["bangla", "english"]
    track: Literal["general_secondary"]
    edition_id: Id
    book_id: Id
    # Absent: the whole book, under the same rights checks (flagship 4.1). Omitted from the
    # wire when absent, so chapter-scoped sessions keep their idempotency fingerprints.
    chapter_ids: Annotated[list[Id], Field(min_length=1, max_length=3)] | None = Field(
        default=None, exclude_if=lambda value: value is None
    )
    # Existing session idempotency fingerprints must survive this additive field.
    page_id: Id | None = Field(default=None, exclude_if=lambda value: value is None)


class ChapterScope(Scope):
    """Practice still draws from named chapters."""

    chapter_ids: Annotated[list[Id], Field(min_length=1, max_length=3)]


# R-02 learning modes. Each answers from the same verified evidence; `Answer.study` carries
# what makes the mode different (see services/api/modes.py).
LEARNING_MODES = (
    "explain_simply",
    "deep_dive",
    "step_by_step",
    "guide_me",
    "summarize",
    "test_me",
    "correct_understanding",
)


class SessionCreate(Wire):
    scope: Scope
    mode: Literal[
        "explain",
        "explain_simply",
        "deep_dive",
        "step_by_step",
        "guide_me",
        "summarize",
        "test_me",
        "correct_understanding",
        "guided_lesson",
        "hint",
        "practice_review",
        "exam_review",
        "remediate",
        "compare_chapters",
    ] = "explain"


class Session(Wire):
    id: Id
    scope: Scope
    mode: str


TurnMode = Literal["explain", *LEARNING_MODES]  # type: ignore[valid-type]


class TurnCreate(Wire):
    question: Text
    language: Literal["bn", "en"]
    allow_broader_scope: bool = False
    follow_up_to: Id | None = Field(default=None, exclude_if=lambda value: value is None)
    # R-03: this turn's mode when it differs from the session's (several modes, one
    # conversation). Omitted: the session's mode.
    mode: TurnMode | None = Field(default=None, exclude_if=lambda value: value is None)


class TurnAccepted(Wire):
    id: Id
    session_id: Id
    state: Literal["queued", "completed", "failed"]
    events_path: str
    # R-03: the mode that produced the answer ("mode_applied").
    mode: str | None = Field(default=None, exclude_if=lambda value: value is None)


class TurnCancel(Wire):
    """Cancel this learner's in-flight turn, named by the Idempotency-Key it was sent with."""

    idempotency_key: Annotated[
        str, Field(min_length=8, max_length=128, pattern=r"^[A-Za-z0-9_.:-]+$")
    ]


class TurnCancellation(Wire):
    # cancelled: it was running and has stopped; nothing was stored. not_running: nothing of
    # this learner's with that key is running (finished, never started, or already cancelled).
    state: Literal["cancelled", "not_running"]


class Claim(Wire):
    text: Text
    citation_ids: Annotated[list[Id], Field(min_length=1)]
    # model_cited: generated wording citing verified excerpts (checked for overlap, not reviewed).
    support_status: Literal["mock", "excerpt_only", "human_reviewed", "model_cited"]


class Usage(Wire):
    # local: a model on the API's own machine (ADHYAY_TUTOR=local_llm); never billed.
    provider: Literal["deterministic_demo", "openai", "local"]
    model: str | None = None
    input_tokens: Annotated[int, Field(ge=0)] = 0
    output_tokens: Annotated[int, Field(ge=0)] = 0
    # Withheld (null) in answers sent to learners; the server keeps the amount in its ledger.
    cost_usd: Annotated[str, Field(pattern=r"^[0-9]+(\.[0-9]+)?$")] | None = "0"
    pricing_version: str = "demo-zero-v1"

    @model_validator(mode="after")
    def demo_is_free(self):
        if self.provider == "deterministic_demo" and (
            self.model is not None
            or self.input_tokens
            or self.output_tokens
            or self.cost_usd != "0"
            or self.pricing_version != "demo-zero-v1"
        ):
            raise ValueError("demo usage is always zero")
        return self


class StudyItem(Wire):
    """One item of a learning mode. Either an exact sentence of a cited excerpt
    (`template` null), a fixed teaching template whose slot is checked against the cited
    excerpts, or a step of the deterministic maths engine. The server re-verifies every item."""

    kind: Literal[
        "definition", "example", "point", "cause", "effect", "step", "summary", "hint",
        "question", "feedback", "verdict", "correction", "support", "math_step", "math_answer",
        "related",
    ]  # fmt: skip
    text: str
    citation_ids: list[Id] = []
    template: str | None = Field(default=None, exclude_if=lambda value: value is None)


class Study(Wire):
    mode: Literal[
        "explain_simply", "deep_dive", "step_by_step", "guide_me", "summarize", "test_me",
        "correct_understanding",
    ]  # fmt: skip
    items: list[StudyItem]
    # When the client shows the answer's excerpts: "immediate"; "on_request" (Guide Me: hints
    # first, the excerpt when the learner asks); "after_attempt" (Test Me: after an answer).
    reveal: Literal["immediate", "on_request", "after_attempt"] = "immediate"
    problem: str | None = Field(default=None, exclude_if=lambda value: value is None)


class Verification(Wire):
    """Flagship 4.2: whether the textbook source and the calculation were checked. Derived
    from the answer itself (services/api/reference.py: indicators); never a percentage."""

    source: Literal["verified", "insufficient", "unavailable"]
    calculation: Literal["verified", "failed", "not_applicable", "unavailable"]


class ReferenceCandidate(Wire):
    page_id: str = ""
    printed_page: str = ""
    label: str = ""
    book_id: str = ""


class Reference(Wire):
    """Which page/exercise of which book the question names, as resolved from printed page
    labels (never the PDF index)."""

    status: Literal["resolved", "ambiguous", "not_found", "none"]
    book_id: str = ""
    revision_id: str = ""
    chapter_id: str = ""
    page_id: str = ""
    printed_page: str = ""
    pdf_page_index: int | None = None
    exercise: str = ""
    question: str = ""
    subquestion: str = ""
    candidates: list[ReferenceCandidate] = []


class MathCheck(Wire):
    method: Literal["substitution", "re-evaluation", "equivalence"]
    passed: bool
    detail: str


class MathWork(Wire):
    """The deterministic maths engine's worked solution. `check` confirms the final answer
    independently; it does not prove each step."""

    problem: str
    concept: str
    given: list[str]
    formula: str
    steps: list[str]
    final_answer: str
    check: MathCheck


class Visualization(Wire):
    type: str
    params: dict
    alt_text: str


class Explanation(Wire):
    """Workstream H: a local model's explanation of the maths engine's verified steps. Every
    written step was checked by SymPy against the engine's answer and every other number
    against its work (services/api/generative_teacher.py); re-checked on every replay."""

    sentences: Annotated[list[Text], Field(min_length=1, max_length=6)]
    model: str
    student_answer: str | None = None


class Action(Wire):
    """A deterministic pointer to another feature: practice (generated elsewhere), a
    visualization, or a prerequisite-first lesson."""

    intent: Literal["practice", "visualize", "prerequisite"]
    chapter_id: str = ""
    mode: str = ""


def _absent(value) -> bool:
    return value is None


class TranscriptionCheck(Wire):
    name: str
    passed: bool


class Transcription(Wire):
    """How an exercise's problem was read (flagship B). `provisional` readings (unreliable page
    text or the page image read by local models) are shown for the learner to confirm or
    correct; a follow-up turn with the (edited) expression returns `confirmed`."""

    status: Literal["provisional", "confirmed", "failed"]
    problem_text: str = ""
    math_expression: str | None = None
    read_method: Literal["page_image_local_model", "text", "learner_typed"]
    page_id: str = ""
    printed_page: str = ""
    checks: list[TranscriptionCheck] = []
    models: list[str] = []
    read_ms: int | None = Field(default=None, exclude_if=lambda v: v is None)


class Answer(Wire):
    usage: Usage | None = None
    # Phase E-02: set when a live AI explanation was not attempted or not completed and the
    # textbook's own words (or an abstention) are shown instead.
    notice: Literal["ai_unavailable", "usage_limit", "misconception"] | None = None
    answer_status: Literal["grounded", "partial", "not_found", "unsupported", "needs_clarification"]
    text: str
    claims: list[Claim]
    citations: list[Citation]
    limitations: list[str]
    # R-02: present only in a learning-mode session; omitted otherwise, so explain-mode
    # transcripts and their fingerprints are unchanged.
    study: Study | None = Field(default=None, exclude_if=lambda value: value is None)
    # Flagship 4.2, all optional and omitted when absent (older transcripts are unchanged).
    verification: Verification | None = Field(default=None, exclude_if=_absent)
    reference: Reference | None = Field(default=None, exclude_if=_absent)
    math: MathWork | None = Field(default=None, exclude_if=_absent)
    visualization: Visualization | None = Field(default=None, exclude_if=_absent)
    action: Action | None = Field(default=None, exclude_if=_absent)
    transcription: Transcription | None = Field(default=None, exclude_if=_absent)
    # Workstream H: which path produced the answer (derived from the answer, re-checked on
    # replay); the maths explanation; questions the cited passages also answer.
    answer_kind: (
        Literal["generative_verified", "extractive", "deterministic_math", "unsupported"] | None
    ) = Field(default=None, exclude_if=_absent)
    explanation: Explanation | None = Field(default=None, exclude_if=_absent)
    suggested_questions: Annotated[list[Text], Field(max_length=2)] | None = Field(
        default=None, exclude_if=_absent
    )

    @model_validator(mode="after")
    def citation_references_exist(self):
        ids = {c.id for c in self.citations}
        if len(ids) != len(self.citations):
            raise ValueError("duplicate citation IDs")
        if any(not set(c.citation_ids) <= ids for c in self.claims):
            raise ValueError("claim references missing citation")
        if self.answer_status == "grounded" and not self.claims:
            raise ValueError("grounded answers require cited claims")
        if self.answer_status in {"not_found", "unsupported", "needs_clarification"} and (
            self.claims or self.citations
        ):
            raise ValueError("abstention must not include asserted source claims")
        return self


class StartData(Wire):
    turn_id: Id


class StatusData(Wire):
    stage: Literal["retrieving", "verifying", "answering"]


class DeltaData(Wire):
    text: str


class QuizPromptData(Wire):
    assessment_id: Id


class EventBase(Wire):
    status: Literal["mock", "live"]
    contract_version: Literal["1.0.0-draft.1"] = "1.0.0-draft.1"
    request_id: UUID
    sequence: Annotated[int, Field(ge=1)]
    turn_id: Id


class StartEvent(EventBase):
    event: Literal["start"]
    data: StartData


class StatusEvent(EventBase):
    event: Literal["status"]
    data: StatusData


class DeltaEvent(EventBase):
    event: Literal["delta"]
    data: DeltaData


class CitationEvent(EventBase):
    event: Literal["citation"]
    data: Citation


class QuizPromptEvent(EventBase):
    event: Literal["quiz_prompt"]
    data: QuizPromptData


class CompleteEvent(EventBase):
    event: Literal["complete"]
    data: Answer


class ErrorEvent(EventBase):
    event: Literal["error"]
    data: ErrorDetail


StreamEvent = Annotated[
    StartEvent
    | StatusEvent
    | DeltaEvent
    | CitationEvent
    | QuizPromptEvent
    | CompleteEvent
    | ErrorEvent,
    Field(discriminator="event"),
]


class StreamFixture(Wire):
    status: Literal["mock"]
    scenario: Literal["grounded", "abstain", "error"]
    events: Annotated[list[StreamEvent], Field(min_length=2)]


class AssessmentCreate(Wire):
    scope: ChapterScope
    item_count: Annotated[int, Field(ge=1, le=20)] = 5
    difficulty: Literal["easy", "medium", "hard", "any"] = "easy"
    # F-04: a timed exam is graded like practice, but the server refuses a late submission.
    mode: Literal["practice", "exam"] = "practice"
    time_limit_minutes: Annotated[int, Field(ge=1, le=120)] | None = None
    # F-05: how questions are chosen. "adaptive" uses the learner's mastery estimates,
    # "weak" only their weakest concepts, "mistakes" only questions they last got wrong.
    selection: Literal["random", "adaptive", "weak", "mistakes"] = "random"
    # Flagship E: generate verified questions from the learner's own copy of an official book
    # (learner-copy basis only), in these formats. Difficulty is not calibrated: "any" only.
    generate: Literal["mcq", "fill_blank", "mixed"] | None = Field(
        default=None, exclude_if=lambda value: value is None
    )

    @model_validator(mode="after")
    def exam_has_a_time_limit(self):
        if (self.mode == "exam") != (self.time_limit_minutes is not None):
            raise ValueError("an exam needs a time limit, and only an exam has one")
        if self.generate is not None and self.difficulty != "any":
            raise ValueError("generated practice has no calibrated difficulty: use any")
        return self


class Option(Wire):
    id: Id
    text: Text


class Question(Wire):
    id: Id
    concept_id: Id
    prompt: Text
    # F-04: "numeric", "short_answer" and "fill_blank" are typed; "true_false" has two options.
    kind: Literal["mcq", "true_false", "numeric", "short_answer", "fill_blank"] = "mcq"
    options: Annotated[list[Option], Field(max_length=4)]
    difficulty: Literal["easy", "medium", "hard"] | None = Field(
        default=None, exclude_if=lambda value: value is None
    )
    # Why an adaptive selection chose this question (F-05), as stable codes.
    reasons: list[
        Literal["low_mastery", "not_practised", "previous_mistake", "difficulty_match",
                "prerequisite", "random"]
    ] = Field(default_factory=list, exclude_if=lambda value: not value)  # fmt: skip
    unit: Annotated[str, Field(max_length=40)] | None = Field(
        default=None, exclude_if=lambda value: value is None
    )
    time_limit_seconds: Annotated[int, Field(ge=10, le=3600)]
    # "mock": self-authored for a demonstration book. "ai_generated": written by an AI model
    # from the cited page and checked against it by software, not reviewed by a teacher.
    # "auto_generated": built by local deterministic code from the learner's own copy, not
    # official NCTB material and not reviewed by a teacher (flagship E).
    provenance_status: Literal["mock", "human_reviewed", "ai_generated", "auto_generated"]

    @model_validator(mode="after")
    def options_match_kind(self):
        if len({x.id for x in self.options}) != len(self.options):
            raise ValueError("option IDs must be unique")
        expected = {"mcq": 4, "true_false": 2}.get(self.kind, 0)
        if len(self.options) != expected:
            raise ValueError("four options for multiple choice, two for true/false, else none")
        return self


class Assessment(Wire):
    id: Id
    scope: Scope
    questions: Annotated[list[Question], Field(min_length=1, max_length=20)]
    use: Literal["formative", "timed_exam"]
    selection: Literal["random", "adaptive", "weak", "mistakes"] = "random"
    time_limit_seconds: Annotated[int, Field(ge=60, le=7200)] | None = Field(
        default=None, exclude_if=lambda value: value is None
    )


class AttemptCreate(Wire):
    assessment_id: Id


class Attempt(Wire):
    id: Id
    assessment_id: Id
    state: Literal["in_progress", "submitted"]


class Selection(Wire):
    question_id: Id
    option_id: Id | None = None
    value: Annotated[str, Field(min_length=1, max_length=40)] | None = None
    text: Annotated[str, Field(min_length=1, max_length=200)] | None = None

    @model_validator(mode="after")
    def exactly_one_answer(self):
        if sum(x is not None for x in (self.option_id, self.value, self.text)) != 1:
            raise ValueError("answer with exactly one of option_id, value or text")
        return self


class Submission(Wire):
    # Empty is allowed: a learner may submit with every question unanswered (scored wrong).
    answers: Annotated[list[Selection], Field(max_length=20)]

    @model_validator(mode="after")
    def unique_questions(self):
        if len({x.question_id for x in self.answers}) != len(self.answers):
            raise ValueError("duplicate question answers")
        return self


class ItemResult(Wire):
    question_id: Id
    selected_option_id: Id | None
    correct_option_id: Id | None
    kind: Literal["mcq", "true_false", "numeric", "short_answer", "fill_blank"] = "mcq"
    concept_id: Id | None = Field(default=None, exclude_if=lambda value: value is None)
    given: str | None = Field(default=None, exclude_if=lambda value: value is None)
    expected: str | None = Field(default=None, exclude_if=lambda value: value is None)
    correct: bool
    rationale: Text
    citations: Annotated[list[Citation], Field(min_length=1)]


class Result(Wire):
    attempt_id: Id
    correct_count: Annotated[int, Field(ge=0)]
    total_count: Annotated[int, Field(ge=1)]
    items: list[ItemResult]
    policy_version: Literal["formative-v1"]

    @model_validator(mode="after")
    def consistent_score(self):
        if self.total_count != len(self.items) or self.correct_count != sum(
            i.correct for i in self.items
        ):
            raise ValueError("score must match item evidence")
        return self


class OfflinePack(Wire):
    """One exact revision, complete, for reading without a connection."""

    book: Book
    chapters: list[Chapter]
    sections: dict[str, list[Section]]
    pages: dict[str, SourcePage]
    citations: dict[str, Citation]


class AttemptSummary(Wire):
    """One row of a learner's own practice history. Scores exist only after server grading."""

    id: Id
    assessment_id: Id
    state: Literal["in_progress", "submitted"]
    scope: Scope
    chapter_titles: list[str]
    correct_count: Annotated[int, Field(ge=0)] | None
    total_count: Annotated[int, Field(ge=1)]
    created_at: str
    submitted_at: str | None
    use: Literal["formative", "timed_exam"] = "formative"
    selection: Literal["random", "adaptive", "weak", "mistakes"] = "random"


class LearningEventCreate(Wire):
    id: Annotated[str, Field(pattern=r"^[A-Za-z0-9_.:-]{8,128}$")]
    kind: Literal["chapter_opened", "chapter_completed"]
    book_id: Id
    revision_id: Id
    chapter_id: Id


class LearningEvent(Wire):
    id: Id
    kind: Literal["chapter_opened", "chapter_completed"]
    book_id: Id
    revision_id: Id
    chapter_id: Id
    chapter_title: str
    recorded_at: str


class ChapterScore(Wire):
    book_id: Id
    revision_id: Id
    chapter_id: Id
    chapter_title: str
    correct_count: Annotated[int, Field(ge=0)]
    total_count: Annotated[int, Field(ge=1)]
    attempt_id: Id
    submitted_at: str


class RevisionSuggestion(Wire):
    chapter_id: Id
    section_id: Id
    section_title: str
    missed_count: Annotated[int, Field(ge=1)]
    evidence_attempt_id: Id


class Progress(Wire):
    """Server-recorded reading events and graded practice. Counts, not a mastery estimate."""

    continue_reading: LearningEvent | None
    completed_chapters: list[LearningEvent]
    recent_scores: list[AttemptSummary]
    weak_chapters: list[ChapterScore]
    suggestions: list[RevisionSuggestion]
    history: list[LearningEvent]
    policy_version: Literal["latest-attempt-below-60pct-v1"]


Date = Annotated[str, Field(pattern=r"^\d{4}-\d{2}-\d{2}$")]
MasteryLabel = Literal["insufficient_data", "needs_practice", "developing", "secure"]


class MasteryItem(Wire):
    """Bayesian Knowledge Tracing estimate for one concept, from this learner's own graded
    answers. Parameters are interpretable defaults, not yet calibrated on learner data."""

    concept_id: Id
    revision_id: Id
    chapter_id: Id
    estimate: Annotated[float, Field(ge=0, le=1)]
    observed_answers: Annotated[int, Field(ge=0)]
    correct_answers: Annotated[int, Field(ge=0)]
    label: MasteryLabel
    last_practised_at: str | None
    policy_version: Literal["bkt-uncalibrated-v1"]


class Recommendation(Wire):
    kind: Literal["practice", "review_mistakes", "flashcards", "read", "study_plan", "mock_exam"]
    reason_code: Literal[
        "weak_concept",
        "insufficient_data",
        "recent_mistakes",
        "cards_due",
        "continue_reading",
        "planned_today",
        "exam_soon",
        "all_secure",
    ]
    concept_id: Id | None
    revision_id: Id | None
    chapter_id: Id | None
    estimate: Annotated[float, Field(ge=0, le=1)] | None
    evidence: dict[str, int]


class StudyPlanCreate(Wire):
    revision_id: Id
    chapter_ids: Annotated[list[Id], Field(min_length=1, max_length=20)]
    exam_date: Date
    daily_minutes: Annotated[int, Field(ge=15, le=480)]
    # Optional per-weekday override (Monday first); 0 means no study that day.
    weekday_minutes: Annotated[list[Annotated[int, Field(ge=0, le=480)]], Field(min_length=7, max_length=7)] | None = None  # fmt: skip


class StudyActivity(Wire):
    id: Id
    day: Date
    kind: Literal["learn", "practice", "revise", "mock_exam"]
    chapter_id: Id
    concept_id: Id | None
    minutes: Annotated[int, Field(ge=5, le=240)]
    status: Literal["planned", "done", "skipped"]
    reason_code: Literal[
        "not_read_yet",
        "low_mastery",
        "insufficient_data",
        "spaced_review",
        "exam_rehearsal",
        "rescheduled",
        "flashcards_due",
    ]


class StudyPlan(Wire):
    id: Id
    revision_id: Id
    chapter_ids: list[Id]
    exam_date: Date
    daily_minutes: int
    weekday_minutes: list[int] | None
    activities: list[StudyActivity]
    unscheduled_minutes: Annotated[int, Field(ge=0)]
    generated_at: str
    policy_version: Literal["greedy-constrained-v1"]


class StudyActivityPatch(Wire):
    status: Literal["planned", "done", "skipped"] | None = None
    day: Date | None = None


class AccuracyPoint(Wire):
    week_start: Date
    answered: Annotated[int, Field(ge=0)]
    correct: Annotated[int, Field(ge=0)]


class Analytics(Wire):
    """Computed from this learner's recorded activity only; nothing is estimated or filled in."""

    practice_minutes: Annotated[int, Field(ge=0)]
    review_minutes: Annotated[int, Field(ge=0)]
    chapters_completed: Annotated[int, Field(ge=0)]
    answered: Annotated[int, Field(ge=0)]
    correct: Annotated[int, Field(ge=0)]
    by_kind: dict[str, list[int]]
    attempts: list[AttemptSummary]
    mastery: list[MasteryItem]
    weekly: list[AccuracyPoint]
    next_activity: Recommendation | None
    reading_time_measured: Literal[False]


class NoteCreate(Wire):
    id: Annotated[str, Field(pattern=r"^[A-Za-z0-9_.:-]{8,128}$")]
    revision_id: Id
    # A note belongs to a chapter, or to a page (whose chapter it then takes).
    chapter_id: Id | None = None
    page_id: Id | None = None
    quote: Annotated[str, Field(min_length=1, max_length=1000)] | None = None
    body: Annotated[str, Field(max_length=4000)] = ""


class NotePatch(Wire):
    body: Annotated[str, Field(max_length=4000)]


class Note(Wire):
    id: Id
    revision_id: Id
    chapter_id: Id
    chapter_title: str
    page_id: Id | None
    printed_page_label: str | None
    quote: str | None
    body: str
    created_at: str
    updated_at: str


class Deleted(Wire):
    id: Id
    deleted: Literal[True]


class DeckCreate(Wire):
    id: Annotated[str, Field(pattern=r"^[A-Za-z0-9_.:-]{8,128}$")]
    title: Annotated[str, Field(min_length=1, max_length=120)]
    revision_id: Id | None = None
    chapter_id: Id | None = None


class Deck(Wire):
    id: Id
    title: str
    revision_id: Id | None
    chapter_id: Id | None
    card_count: Annotated[int, Field(ge=0)]
    due_count: Annotated[int, Field(ge=0)]


class CardCreate(Wire):
    id: Annotated[str, Field(pattern=r"^[A-Za-z0-9_.:-]{8,128}$")]
    deck_id: Id
    front: Annotated[str, Field(min_length=1, max_length=1000)]
    back: Annotated[str, Field(min_length=1, max_length=2000)]
    concept_id: Id | None = None
    page_id: Id | None = None


class CardPatch(Wire):
    front: Annotated[str, Field(min_length=1, max_length=1000)] | None = None
    back: Annotated[str, Field(min_length=1, max_length=2000)] | None = None


class Card(Wire):
    id: Id
    deck_id: Id
    front: str
    back: str
    concept_id: Id | None
    page_id: Id | None
    source: Literal["learner", "mistake"]
    state: Literal["new", "learning", "review", "relearning"]
    due: str
    stability: float | None
    difficulty: float | None
    reps: Annotated[int, Field(ge=0)]
    lapses: Annotated[int, Field(ge=0)]
    weak_concept: bool = False


class ReviewCreate(Wire):
    rating: Literal[1, 2, 3, 4]  # Again, Hard, Good, Easy
    duration_ms: Annotated[int, Field(ge=0, le=600000)] = 0


class ReviewQueue(Wire):
    cards: list[Card]
    due_count: Annotated[int, Field(ge=0)]
    new_count: Annotated[int, Field(ge=0)]
    reviewed_today: Annotated[int, Field(ge=0)]
    policy_version: Literal["fsrs-4.5-default"]


class MistakeCards(Wire):
    deck_id: Id
    created: Annotated[int, Field(ge=0)]
    existing: Annotated[int, Field(ge=0)]


class MistakeCardsRequest(Wire):
    revision_id: Id


class OfficialBook(Wire):
    """A public NCTB catalogue row and what this learner can do with it (content_policy):
    `available` (usable in Adhyay now: reader, search, AI Teacher), `add_to_library`
    (Adhyay has processed this file; the app downloads it from `pdf_url`, NCTB's own
    distribution, and adds it), or `official_link` (open it on nctb.gov.bd). No content."""

    academic_year: int
    grade: Literal["6", "7", "8", "9-10"]
    version: Literal["bangla", "english"]
    title: str
    serial: str
    subject_family: str | None
    official_page: HttpUrl
    availability: Literal["official_link", "add_to_library", "available"]
    book_id: str
    pdf_url: HttpUrl | None = None
    source_sha256: Annotated[str, Field(pattern=r"^[0-9a-f]{64}$")] | None = None


class LibraryAdd(Wire):
    """The SHA-256 of an official book file on this device: downloaded from NCTB by the app, or
    a PDF the learner imported (hashed on the device; the file itself is never uploaded).
    Without `book_id`, any official book with that exact file matches."""

    book_id: Annotated[str, Field(min_length=1, max_length=128)] | None = None
    source_sha256: Annotated[str, Field(pattern=r"^[0-9a-f]{64}$")]


class LibraryEntry(Wire):
    book_id: str
    revision_id: str | None = None
    source_sha256: str | None = None
    in_library: bool


class ConnectPhone(Wire):
    phone: str  # masked: last three digits only
    linked_at: str
    opted_in: bool
    daily_quiz: bool


class ConnectStatus(Wire):
    """Adhyay Connect (SMS/USSD via AppLink) as this server actually is: configuration and the
    last provider acceptance / inbound message recorded. Nothing here is assumed."""

    receiving_configured: bool
    sending_enabled: bool
    short_code: str | None
    keyword: str | None
    ussd_code: str | None
    last_provider_acceptance: str | None
    last_inbound_message: str | None
    commands: list[str]
    phones: list[ConnectPhone]


class ConnectLinkCode(Wire):
    code: Annotated[str, Field(pattern=r"^[0-9]{6}$")]
    expires_in_seconds: int
    sms_text: str
    short_code: str | None


class ConnectEvent(Wire):
    channel: Literal["sms", "ussd"]
    direction: Literal["in", "out"]
    command: str | None
    outcome: str
    delivery_status: str | None
    at: str


class ConnectPreferences(Wire):
    daily_quiz: bool | None = None
    opted_in: Literal[False] | None = None
    unlink: bool = False


class UploadRequest(Wire):
    content_type: Literal["image/jpeg", "image/png"]
    size_bytes: Annotated[int, Field(ge=1, le=5242880)]
    purpose: Literal["question_image"]
    consent: Literal[True]


class UploadGrant(Wire):
    upload_id: Id
    upload_url: HttpUrl
    method: Literal["PUT"]
    required_headers: dict[str, str]
    expires_in_seconds: Annotated[int, Field(ge=1, le=300)]
    max_size_bytes: Annotated[int, Field(ge=1, le=5242880)]


class MathSolveRequest(Wire):
    problem: Annotated[str, Field(min_length=1, max_length=200)]
    language: Literal["bn", "en"] = "en"


class MathSolution(Wire):
    # arithmetic, linear_equation, quadratic_equation, simplify, factorise, expand,
    # simultaneous_equations, linear_inequality, pythagoras, motion, <shape>_<measure>
    kind: str
    problem: str
    steps: list[str]
    answer: str
    visualization: Visualization | None = Field(default=None, exclude_if=_absent)


class PhotoTextRequest(Wire):
    """A photo the learner chose to have read on the Adhyay server (not stored)."""

    image_base64: Annotated[str, Field(min_length=8, max_length=7_000_000)]
    content_type: Literal["image/jpeg", "image/png"]
    languages: Literal["bn+en", "bn", "en"] = "bn+en"
    consent: Literal[True]


class PhotoVisionRequest(Wire):
    """Send ONE photo to OpenAI vision for transcription, after local OCR read it poorly.
    Requires the learner's explicit consent to that transfer; disabled unless activated."""

    image_base64: Annotated[str, Field(min_length=8, max_length=7_000_000)]
    content_type: Literal["image/jpeg", "image/png"]
    consent_external_processing: Literal[True]


class PhotoText(Wire):
    text: str
    lines: list[str]
    languages: Literal["bn+en", "bn", "en"]
    mean_confidence: Annotated[float, Field(ge=0, le=100)] | None
    engine: Literal["local_ocr", "openai_vision"] = "local_ocr"
    # Local OCR was weak (F-03 rule): the app may offer, never force, the vision fallback.
    low_confidence: bool = False


FeedbackRating = Literal[
    "helpful", "unhelpful", "incorrect_citation", "incorrect_explanation", "too_difficult",
    "too_simple",
]  # fmt: skip


class FeedbackCreate(Wire):
    """One rating per learner per answer: sending again replaces it."""

    turn_id: Id
    rating: FeedbackRating
    comment: Annotated[str, Field(max_length=1000)] | None = None


class Feedback(Wire):
    id: Id
    accepted: Literal[True]
    turn_id: Id | None = None
    rating: FeedbackRating | None = None
    comment: str | None = None
    updated_at: str | None = None


class ConversationSummary(Wire):
    id: Id
    title: str
    mode: str
    book_id: Id
    revision_id: Id
    chapter_ids: list[Id]
    grade: int
    medium: str
    created_at: str
    updated_at: str
    turn_count: Annotated[int, Field(ge=0)]
    # False when the book is no longer available to this learner: its turns are not shown.
    available: bool


class Conversation(ConversationSummary):
    scope: Scope


class ConversationPatch(Wire):
    title: Annotated[str, Field(min_length=1, max_length=120)]


class ConversationTurn(Wire):
    id: Id
    question: str | None
    language: str | None
    mode: str | None
    follow_up_to: Id | None
    created_at: str
    answer: "Answer"
    feedback: Feedback | None = None


ConversationTurn.model_rebuild()
