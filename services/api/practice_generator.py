"""Local, deterministic practice from a learner's own copy of a textbook (flagship E).

No model writes anything here. From one chapter's blocks it picks definitional sentences
("X is called Y.", "X is the ...", "...কে X বলে।", "X হলো ..."), blanks the defined term,
and offers either a typed fill-in-the-blank or a four-option MCQ whose wrong options are
other terms the same chapter defines the same way. Every item is verified before it is
kept, by strict deterministic rules:

- the sentence is clean text in one script (OCR-garble and mixed-script checks), a
  statement of 6-40 words, with no digits or formula symbols (nothing we cannot verify);
- the answer term occurs exactly once in the evidence sentence, so blanking it leaks
  nothing and the evidence sentence itself proves the key;
- no distractor occurs in the evidence sentence, and no chapter sentence uses a distractor
  in the same frame (the stem with the distractor filled in is not stated by the chapter);
- a fill-in-the-blank is rejected when another chapter term fits its frame (ambiguous);
- duplicate stems and a second item for the same term are rejected.

The same file and generator version always yield the same items. Questions are stored per
learner (`owner_uid`), labelled `auto_generated`, and never enter the shared bank.
"""

import hashlib
import re
import unicodedata
from collections import Counter
from dataclasses import dataclass, field
from difflib import SequenceMatcher

GENERATOR = "local-cloze-v1"
BLANK = "_____"
MIN_WORDS, MAX_WORDS = 6, 40
MAX_BLOCK_CHARS = 4000  # grounding.make_citation refuses longer blocks
FRAME_SIMILARITY = 0.85


def nfc(text: str) -> str:
    return unicodedata.normalize("NFC", text)


def bengali(ch: str) -> bool:
    return "ঀ" <= ch <= "৿"


def latin(ch: str) -> bool:
    return ch.isascii() and ch.isalpha()


TOKEN = re.compile(r"[A-Za-zঀ-৿][A-Za-zঀ-৿'\-]*")
FORMULA = set("=+×÷<>^√%/∑∫≤≥±*")
OK_PUNCT = set(" .,;:!?'\"()-–—‘’“”।")
MARK = {"Mn", "Mc"}

STOP = {
    "en": set(
        "it this that these those there they he she we you i its their his her our which what"
        " who one some each all both such here other another many most any".split()
    ),
    "bn": {
        nfc(w)
        for w in "এটি এটা এই এ ইহা তা তাহা সে তারা তিনি যা যে এর এগুলো এরা ও আমরা "
        "তুমি আমি তোমরা কোনো কিছু এসব সব এসকল তাকে একে যাকে এদের তাদের".split()
    },  # fmt: skip
}

EN_CALLED = re.compile(
    r"\b(?:is|are|was|were)\s+(?:called|known\s+as|termed|named)\s+(?:an?\s+|the\s+)?"
    r"(?P<term>[A-Za-z][A-Za-z\-]*(?:\s+[A-Za-z][A-Za-z\-]*){0,2})\s*\.$"
)
EN_SUBJECT = re.compile(
    r"^(?:An?\s+|The\s+)?(?P<term>[A-Za-z][A-Za-z\-]*(?:\s+[A-Za-z][A-Za-z\-]*){0,2})"
    r"\s+(?:is|are|means|refers\s+to)\s+(?:an?|the)\s+\S"
)
BN_WORD = r"[^\s,;:।?!()\"'“”‘’]+"
BN_CALLED = re.compile(
    nfc(
        rf"{BN_WORD}(?:কে|দেরকে|গুলোকে)\s+(?P<term>{BN_WORD}(?:\s+{BN_WORD}){{0,2}})"
        r"\s+(?:বলে|বলা\s+হয়(?:\s+থাকে)?)\s*।$"
    )  # fmt: skip
)
BN_SUBJECT = re.compile(nfc(rf"^(?P<term>{BN_WORD}(?:\s+{BN_WORD}){{0,2}})\s+(?:হলো|হল|হচ্ছে)\s+\S"))
PATTERNS = {"en": [("called", EN_CALLED), ("subject", EN_SUBJECT)],
            "bn": [("called", BN_CALLED), ("subject", BN_SUBJECT)]}  # fmt: skip

PROMPT = {
    ("en", "mcq"): "Choose the term that completes the sentence: ",
    ("en", "fill_blank"): "Fill in the blank: ",
    ("bn", "mcq"): "বাক্যটি পূর্ণ করে এমন সঠিক শব্দটি বেছে নাও: ",
    ("bn", "fill_blank"): "শূন্যস্থান পূরণ করো: ",
}
RATIONALE = {
    "en": "Your textbook states this sentence on page {page} with the term “{term}”."
    " See the cited passage.",
    "bn": "তোমার পাঠ্যবইয়ের {page} পৃষ্ঠায় বাক্যটি “{term}” শব্দসহ আছে। উদ্ধৃত অংশটি দেখো।",
}


@dataclass(frozen=True)
class Block:
    id: str
    text: str
    page_label: str = ""
    page_id: str = ""
    citation_id: str = ""


@dataclass(frozen=True)
class Candidate:
    block: Block
    sentence: str
    language: str
    family: str
    term: str
    start: int  # the term's character span in the sentence
    end: int

    @property
    def stem(self) -> str:
        return self.sentence[: self.start] + BLANK + self.sentence[self.end :]


@dataclass(frozen=True)
class Item:
    kind: str  # "mcq" or "fill_blank"
    candidate: Candidate
    options: tuple[str, ...] = ()  # MCQ: the answer and three distractors, in shown order
    checks: tuple[str, ...] = ()

    @property
    def prompt(self) -> str:
        return PROMPT[(self.candidate.language, self.kind)] + self.candidate.stem

    @property
    def rationale(self) -> str:
        c = self.candidate
        return RATIONALE[c.language].format(page=c.block.page_label or "?", term=c.term)


@dataclass
class Report:
    items: list[Item] = field(default_factory=list)
    rejected: Counter = field(default_factory=Counter)
    sentences: int = 0


def digest(*parts: str) -> str:
    return hashlib.sha256("\x1f".join(parts).encode()).hexdigest()


def words(text: str) -> list[str]:
    return [m.group().casefold() for m in TOKEN.finditer(nfc(text))]


def sentences(text: str) -> list[str]:
    text = " ".join(nfc(text).split())
    return [s.strip() for s in re.findall(r"[^.?!।]+[.?!।]", text) if s.strip()]


def script_of(sentence: str) -> str | None:
    letters = [ch for ch in sentence if ch.isalpha() or unicodedata.category(ch) in MARK]
    if not letters:
        return None
    bn = sum(bengali(ch) for ch in letters) / len(letters)
    en = sum(latin(ch) for ch in letters) / len(letters)
    return "bn" if bn >= 0.9 else "en" if en >= 0.95 else None


def problem(sentence: str) -> str | None:
    """Why this sentence cannot be a question, or None."""
    if sentence.endswith("?") or sentence.endswith("!"):
        return "not_statement"
    if any(unicodedata.category(ch) == "Nd" for ch in sentence) or FORMULA & set(sentence):
        return "numeric_or_formula"
    language = script_of(sentence)
    if language is None:
        return "mixed_script"
    tokens = sentence.split()
    if "�" in sentence or any(unicodedata.category(t[0]) in MARK for t in tokens):
        return "ocr_garbled"  # a vowel sign or virama cannot start a word
    odd = sum(
        not (ch.isalpha() or unicodedata.category(ch) in MARK or ch in OK_PUNCT) for ch in sentence
    )
    single = sum(len(t.strip(".,;:।")) == 1 for t in tokens)
    if (
        odd > 0.03 * len(sentence)
        or single > 0.25 * len(tokens)
        or re.search(r"(.)\1{3}", sentence)
    ):
        return "ocr_garbled"
    if language == "en" and any(
        len(w) >= 5 and not re.search(r"[aeiouy]", w) for w in words(sentence)
    ):
        return "ocr_garbled"
    n = len(words(sentence))
    if n < MIN_WORDS:
        return "too_short"
    if n > MAX_WORDS:
        return "too_long"
    return None


def candidate(block: Block, sentence: str) -> tuple[Candidate | None, str | None]:
    reason = problem(sentence)
    if reason:
        return None, reason
    language = script_of(sentence)
    for family, pattern in PATTERNS[language]:
        m = pattern.search(sentence)
        if not m:
            continue
        term = m.group("term").strip()
        tw = words(term)
        if not tw or tw[0] in STOP[language] or any(w in STOP[language] for w in tw):
            return None, "term_invalid"
        if len(term) < 3 or len(tw) >= len(words(sentence)) - 3:
            return None, "term_invalid"
        if occurrences(sentence, term) != 1:
            return None, "term_repeated"  # blanking one would leave the answer in the stem
        return Candidate(block, sentence, language, family, term, *m.span("term")), None
    return None, "not_definitional"


def occurrences(sentence: str, term: str) -> int:
    s, t = words(sentence), words(term)
    return sum(s[i : i + len(t)] == t for i in range(len(s) - len(t) + 1)) if t else 0


def frame(sentence: str, term: str) -> str | None:
    """The sentence with `term` blanked (word-aligned), or None when it does not occur."""
    for m in TOKEN.finditer(sentence):
        if sentence[m.start() :].casefold().startswith(term.casefold()):
            end = m.start() + len(term)
            if end == len(sentence) or not TOKEN.match(sentence[end:]):
                return sentence[: m.start()] + BLANK + sentence[end:]
    return None


def index(chapter: list[str]) -> dict[str, list[str]]:
    """word -> the chapter sentences containing it, so a frame check reads only those."""
    out: dict[str, list[str]] = {}
    for s in chapter:
        for w in set(words(s)):
            out.setdefault(w, []).append(s)
    return out


def fits_frame(stem: str, term: str, chapter: dict[str, list[str]]) -> bool:
    """Does any chapter sentence use `term` in (nearly) this stem's frame? Then filling the
    blank with `term` is something the chapter states: not a safe distractor."""
    key = " ".join(words(stem.replace(BLANK, " ")))
    for s in chapter.get((words(term) or [""])[0], []):
        if occurrences(s, term) == 0:
            continue
        other = frame(s, term)
        if other is None:
            continue
        if SequenceMatcher(None, key, " ".join(words(other.replace(BLANK, " ")))).ratio() >= (
            FRAME_SIMILARITY
        ):
            return True
    return False


def same_type(a: Candidate, b: Candidate) -> bool:
    return (
        a.language == b.language
        and a.family == b.family
        and abs(len(words(a.term)) - len(words(b.term))) <= 1
        and a.term[:1].isupper() == b.term[:1].isupper()
    )


def article_fits(c: Candidate, option: str) -> bool:
    """English "a"/"an" before the blank must not give the answer away."""
    before = words(c.sentence[: c.start])[-1:]
    if c.language != "en" or before not in (["a"], ["an"]):
        return True
    return (option[:1].lower() in "aeiou") == (c.term[:1].lower() in "aeiou")


def generate(blocks: list[Block], kinds: tuple[str, ...] = ("mcq", "fill_blank")) -> Report:
    """Verified items from one chapter's blocks, in block order. Deterministic."""
    report = Report()
    chapter, found = [], []
    for block in blocks:
        if len(block.text) > MAX_BLOCK_CHARS:
            report.rejected["block_too_long"] += 1
            continue
        for s in sentences(block.text):
            report.sentences += 1
            chapter.append(s)
            c, reason = candidate(block, s)
            if c is None:
                report.rejected[reason] += 1
            else:
                found.append(c)
    chapter = index(chapter)
    stems, used = set(), set()
    terms: dict[str, Candidate] = {}
    for c in found:
        terms.setdefault(" ".join(words(c.term)), c)
    for c in found:
        key = " ".join(words(c.term))
        stem_key = " ".join(words(c.stem))
        if stem_key in stems or key in used:
            report.rejected["duplicate"] += 1
            continue
        stems.add(stem_key)
        used.add(key)
        if "fill_blank" in kinds:
            rivals = [t for k, t in terms.items() if k != key and same_type(c, t)]
            if any(fits_frame(c.stem, t.term, chapter) for t in rivals):
                report.rejected["ambiguous_blank"] += 1
            else:
                report.items.append(Item("fill_blank", c, checks=checks()))
        if "mcq" in kinds:
            pool = sorted(
                (
                    t
                    for k, t in terms.items()
                    if k != key
                    and same_type(c, t)
                    and key not in k
                    and k not in key
                    and occurrences(c.sentence, t.term) == 0
                    and not fits_frame(c.stem, t.term, chapter)
                    and article_fits(c, t.term)
                ),
                key=lambda t: digest(GENERATOR, c.term, t.term),
            )
            if len(pool) < 3:
                report.rejected["too_few_distractors"] += 1
                continue
            options = [c.term, *(t.term for t in pool[:3])]
            options.sort(key=lambda o: digest(GENERATOR, c.sentence, o))
            report.items.append(Item("mcq", c, tuple(options), checks(distractors=True)))
    return report


def checks(distractors: bool = False) -> tuple[str, ...]:
    base = ("clean_single_script", "no_numbers_or_formulas", "answer_once_in_evidence",
            "unique_stem_and_term")  # fmt: skip
    return base + (
        ("distractors_same_type", "distractors_absent_from_evidence", "distractors_not_in_frame")
        if distractors
        else ("no_other_term_fits_blank",)
    )


NLI_THRESHOLD = 0.5


def nli_check(items: list[Item], entails, report: Report | None = None) -> list[Item]:
    """Second check with a local NLI model, `entails(premise, hypothesis) -> probability`.
    An item stays only when its evidence sentence entails itself (an unreadable or garbled
    sentence often does not) and, for an MCQ, entails none of the distractor-filled
    sentences. Rejections are counted on `report`."""
    own: dict[str, bool] = {}
    kept = []
    for item in items:
        c = item.candidate
        if c.sentence not in own:
            own[c.sentence] = entails(c.sentence, c.sentence) >= NLI_THRESHOLD
        reason = None if own[c.sentence] else "nli_unclear"
        if reason is None and item.kind == "mcq":
            if any(
                entails(c.sentence, c.stem.replace(BLANK, d)) >= NLI_THRESHOLD
                for d in item.options
                if d != c.term
            ):
                reason = "nli_distractor_entailed"
        if reason:
            if report is not None:
                report.rejected[reason] += 1
            continue
        extra = ("nli_self_entailed",) + (
            ("nli_distractors_not_entailed",) if item.kind == "mcq" else ()
        )
        kept.append(Item(item.kind, c, item.options, item.checks + extra))
    return kept


FORMATS = {"mcq": ("mcq",), "fill_blank": ("fill_blank",), "mixed": ("mcq", "fill_blank")}


def chapter_blocks(db, revision_id: str, chapter_id: str) -> list[Block]:
    """The chapter's blocks in reading order, sliced from the page text locally."""
    from sqlalchemy import select

    from services.api.sources import BlockRow, PageRow

    rows = db.execute(
        select(PageRow, BlockRow)
        .join(BlockRow, BlockRow.page_id == PageRow.id)
        .where(PageRow.revision_id == revision_id, PageRow.chapter_id == chapter_id)
        .order_by(PageRow.pdf_page_index, BlockRow.ordinal)
    ).all()
    return [
        Block(
            b.id,
            p.original_text[b.span_start : b.span_end],
            p.printed_page_label,
            p.id,
            b.citation_id,
        )  # fmt: skip
        for p, b in rows
        if 0 <= b.span_start < b.span_end <= len(p.original_text)
    ]


def question_row(uid: str, revision_id: str, chapter_id: str, item: Item, basis: str):
    from services.api.practice import QuestionRow

    c, mcq = item.candidate, item.kind == "mcq"
    term_key = " ".join(words(c.term))
    return QuestionRow(
        id="gen-" + digest(uid, revision_id, c.block.id, GENERATOR, item.kind, c.sentence)[:48],
        version=1,
        revision_id=revision_id,
        chapter_id=chapter_id,
        block_id=c.block.id,
        concept_id="term-" + digest(revision_id, chapter_id, term_key)[:32],
        # Not calibrated: recognising a term is taken as easier than recalling it.
        difficulty="easy" if mcq else "medium",
        prompt=item.prompt,
        options=[{"id": f"o{i + 1}", "text": t} for i, t in enumerate(item.options)],
        correct_option_id=f"o{item.options.index(c.term) + 1}" if mcq else None,
        kind=item.kind,
        review_status="auto_verified",
        answer=None if mcq else {"accepted": [c.term]},
        rationale=item.rationale,
        authorship="generated_learner_copy",
        owner_uid=uid,
        provenance={
            "generator": GENERATOR,
            "basis": basis,
            "revision_id": revision_id,
            "page_id": c.block.page_id,
            "printed_page": c.block.page_label,
            "block_id": c.block.id,
            "citation_id": c.block.citation_id,
            "sentence_sha256": digest(c.sentence),
            "pattern": f"{c.language}:{c.family}",
            "verification": {
                "method": "deterministic_rules+local_nli"
                if "nli_self_entailed" in item.checks
                else "deterministic_rules",
                "passed": list(item.checks),
            },
        },
    )


def checked(items: list[Item], entails) -> list[Item]:
    return items if entails is None else nli_check(items, entails)


def ensure(db, r, chapter_ids: list[str], uid: str, entails=None, basis="learner_copy") -> None:
    """Stores, for this learner, the verified items of each chapter that has none of this
    generator version yet. The items are deterministic, so nothing is lost by not repeating. With `entails` (the local NLI
    model) items also pass `nli_check`."""
    from sqlalchemy import select

    from services.api.practice import QuestionRow

    done = set(
        db.scalars(
            select(QuestionRow.chapter_id).where(
                QuestionRow.owner_uid == uid,
                QuestionRow.revision_id == r.id,
                QuestionRow.chapter_id.in_(chapter_ids),
                QuestionRow.provenance["generator"].as_string() == GENERATOR,
            )
        )
    )
    # ponytail: a chapter whose every item was rejected is regenerated on each request; store a
    # per-learner "generated" marker if such chapters turn out to be slow.
    rows = [
        question_row(uid, r.id, chapter_id, item, basis)
        for chapter_id in chapter_ids
        if chapter_id not in done
        for item in checked(generate(chapter_blocks(db, r.id, chapter_id)).items, entails)
    ]
    have = set(db.scalars(select(QuestionRow.id).where(QuestionRow.id.in_([q.id for q in rows]))))
    db.add_all(q for q in rows if q.id not in have)
    db.flush()
