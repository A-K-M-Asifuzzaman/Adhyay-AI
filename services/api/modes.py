"""R-02 learning modes: different teaching behaviour over the same verified textbook evidence.

No text is generated. A mode selects and arranges what the cited excerpts already say, or
uses fixed, localized teaching templates whose one variable part (a term, a page, a sentence
with a blank) is taken from those excerpts, or shows the deterministic maths engine's steps.
`verify_study` re-derives all of it on every answer and every replay, so a study block can
never carry wording the book (or the maths engine) does not support.

    explain_simply          the simplest defining sentence and an example sentence
    deep_dive               every informative sentence of the evidence and its page
                            neighbours, causes and effects labelled
    step_by_step            the maths engine's steps; for text, the excerpt's own ordered steps
    guide_me                page, term and fill-in-the-blank hints; the excerpt only on request
    summarize               one key sentence per source, for revision
    test_me                 a fill-in-the-blank question; the next turn's reply is graded
    correct_understanding   the book's verdict on the learner's statement, with the sentence
"""

import re
import unicodedata
from collections.abc import Sequence
from difflib import SequenceMatcher

from services.api.claim_check import SENTENCE, Verdict, assess
from services.api.schemas import Answer, Study, StudyItem

QUOTED = {"definition", "example", "point", "cause", "effect", "step", "summary", "correction",
          "support", "related"}  # fmt: skip
BLANK = "____"
TEMPLATES = {
    "hint_page": ("Hint: the answer is on page {slot}.", "সংকেত: উত্তরটি {slot} পৃষ্ঠায় আছে।"),
    "hint_term": (
        "Hint: what does the book say about “{slot}”?",
        "সংকেত: “{slot}” সম্পর্কে বইয়ে কী বলা আছে?",
    ),
    "hint_cloze": ("Hint: complete the sentence: {slot}", "সংকেত: বাক্যটি পূর্ণ করো: {slot}"),
    "question": ("Fill in the blank: {slot}", "শূন্যস্থান পূরণ করো: {slot}"),
    "no_question": (
        "This passage has no clear term to test. Ask about a named topic.",
        "এই অংশে পরীক্ষা করার মতো স্পষ্ট শব্দ নেই। একটি নির্দিষ্ট বিষয়ের নাম লিখে প্রশ্ন করো।",
    ),
    "correct": ("Correct! The book says “{slot}”.", "ঠিক! বইয়ে আছে “{slot}”।"),
    "incorrect": ("Not quite. The book's answer is “{slot}”.", "হয়নি। বইয়ের উত্তর “{slot}”।"),
    "disagree": (
        "The book disagrees with this idea. It says:",
        "বইয়ের কথা এই ধারণার সাথে মেলে না। বইয়ে আছে:",
    ),
    "agree": ("The book supports this idea:", "বইয়ের কথা এই ধারণাকে সমর্থন করে:"),
    "unclear": (
        "The book does not say this directly. Here is what it says:",
        "বইয়ে এটি সরাসরি বলা নেই। বইয়ে যা আছে:",
    ),
    "math_answer": ("Answer: {slot}", "উত্তর: {slot}"),
}
# What each template's slot must be: part of a cited excerpt, a cited excerpt's sentence
# with one blank, a cited page label, the maths engine's answer, or nothing.
SLOT = {"hint_page": "page", "hint_term": "quote", "hint_cloze": "cloze", "question": "cloze",
        "correct": "quote", "incorrect": "quote", "math_answer": "math"}  # fmt: skip

DEFINES = re.compile(
    r"\b(?:is|are|was|were)\s+(?:called|known\s+as|defined\s+as|named)\b|\bmeans\b"
    r"|\brefers\s+to\b|\b(?:is|are)\s+(?:a|an|the)\b|বলে|বলা\s+হয়|হলো|হল(?=\s|$)|হচ্ছে",
    re.I,
)
EXAMPLE = re.compile(
    r"\bfor\s+example\b|\bsuch\s+as\b|\bfor\s+instance\b|\be\.g\.|যেমন|উদাহরণ", re.I
)
CAUSE = re.compile(r"\bbecause\b|\bdue\s+to\b|\bcaused\s+by\b|\bsince\b|কারণ|জন্য", re.I)
EFFECT = re.compile(
    r"\btherefore\b|\bas\s+a\s+result\b|\bresults?\s+in\b|\bleads?\s+to\b|\bthus\b|\bso\s+that\b"
    r"|ফলে|তাই|সুতরাং|ফলস্বরূপ",
    re.I,
)
ORDERED = re.compile(
    r"^\s*(?:\(?\d+[.)]|\(?[১-৯][০-৯]*[.)।]|first(?:ly)?\b|second(?:ly)?\b|then\b|next\b"
    r"|finally\b|after\s+that\b|step\s+\d+|প্রথমে|তারপর|এরপর|শেষে|ধাপ)",
    re.I,
)
# "X is called Y." / "Y is the ..." / Bangla "X-কে Y বলে" / "Y হলো ...": the defined term.
TERM = (
    re.compile(r"\b(?:is|are)\s+(?:called|known\s+as|named)\s+(?:an?\s+|the\s+)?([^.,;]{2,40}?)[.,;]", re.I),
    re.compile(r"^(?:The\s+|An?\s+)?([A-Za-z][\w\- ]{1,38}?)\s+(?:is|are|means|refers\s+to)\s", re.I),
    re.compile(r"(?:কে|কেই)\s+([^\s,।]+(?:\s[^\s,।]+)?)\s+(?:বলে|বলা\s+হয়)"),
    re.compile(r"^([^\s,।]+(?:\s[^\s,।]+)?)\s+(?:হলো|হল|হচ্ছে)(?=\s)"),
)  # fmt: skip
SELF = re.compile(
    r"^\s*(?:i\s+think|i\s+believe|i\s+thought|is\s+it\s+true\s+that|my\s+idea\s+is)\s*,?\s*"
    r"|^\s*(?:আমার\s+মনে\s+হয়|আমি\s+মনে\s+করি|আমার\s+ধারণা)\s*,?\s*",
    re.I,
)


def template(name: str, language: str, slot: str = "") -> str:
    return TEMPLATES[name][language == "bn"].replace("{slot}", slot)


def sentences(quote: str) -> list[str]:
    return [s.strip() for s in SENTENCE.split(quote) if len(s.strip()) >= 8]


def simplicity(sentence: str) -> tuple[int, int]:
    """Fewer long words, then fewer words: a reasonable stand-in for 'easier to read'."""
    words = sentence.split()
    return sum(len(w) > 9 for w in words), len(words)


def key_term(sentence: str, topics: Sequence[str] = ()) -> str | None:
    """The term a sentence defines, else the longest question word it contains."""
    for pattern in TERM:
        m = pattern.search(sentence)
        if m and m.group(1).strip() and m.group(1).strip() in sentence:
            return m.group(1).strip()
    found = [t for t in topics if len(t) >= 4 and t.casefold() in sentence.casefold()]
    if not found:
        return None
    best = max(found, key=len)
    i = sentence.casefold().index(best.casefold())
    return sentence[i : i + len(best)]


def cloze(sentence: str, term: str) -> str:
    return sentence.replace(term, BLANK, 1)


def item(kind, text, citation_ids=(), name=None) -> StudyItem:
    return StudyItem(kind=kind, text=text, citation_ids=list(citation_ids), template=name)


def phrase(text: str) -> str:
    text = unicodedata.normalize("NFC", text).casefold()
    return " ".join(re.sub(r"[^\w\sঀ-৿]", " ", text).split())


def graded(given: str, expected: str) -> bool:
    """The blank holds one textbook term: exact after normalization, or one small slip in a
    longer word (spelling, not meaning). A correct paraphrase is marked wrong."""
    a, b = phrase(given), phrase(expected)
    return a == b or (len(b) >= 5 and SequenceMatcher(None, a, b).ratio() >= 0.85)


def _sources(answer: Answer):
    return [(c.id, c.printed_page_label, sentences(c.quote)) for c in answer.citations]


def explain_simply(answer, language, topics):
    out = []
    for cid, _, ss in _sources(answer)[:2]:
        defining = [s for s in ss if DEFINES.search(s)] or ss
        out.append(item("definition", min(defining, key=simplicity), [cid]))
        examples = [s for s in ss if EXAMPLE.search(s) and s != out[-1].text]
        if examples:
            out.append(item("example", min(examples, key=simplicity), [cid]))
    return out


ROLE = ("definition", "cause", "effect", "example", "point", "related")


def informative(sentence: str) -> bool:
    """A real sentence, not a heading, caption, page number or OCR fragment."""
    words = re.findall(r"[\w\u0980-\u09ff]+", sentence)
    letters = sum(ch.isalpha() for ch in sentence)
    return len(words) >= 5 and letters >= 0.6 * len(sentence.replace(" ", ""))


def deep_dive(answer, language, topics):
    """The concept from several sides, in teaching order: what it is, why (causes), what
    follows (effects), examples, the rest of the page, then related passages from other pages
    of the scope. Headings and fragments are left out."""
    sources = _sources(answer)
    home = sources[0][1] if sources else None
    out, seen = [], set()
    for cid, label, ss in sources:
        for s in ss:
            if not informative(s) or phrase(s) in seen:
                continue
            seen.add(phrase(s))
            kind = (
                "related" if label != home
                else "cause" if CAUSE.search(s)
                else "effect" if EFFECT.search(s)
                else "definition" if DEFINES.search(s)
                else "example" if EXAMPLE.search(s)
                else "point"
            )  # fmt: skip
            out.append(item(kind, s, [cid]))
    out.sort(key=lambda i: ROLE.index(i.kind))  # stable: book order within each role
    return out[:12]


def text_steps(answer, language, topics):
    for cid, _, ss in _sources(answer):
        ordered = [s for s in ss if ORDERED.match(s)]
        if len(ordered) >= 2:
            return [item("step", s, [cid]) for s in ordered[:8]]
    # No marked steps: the excerpt's own sentences, in the book's order.
    return [item("step", s, [cid]) for cid, _, ss in _sources(answer)[:1] for s in ss[:6]]


def guide_me(answer, language, topics, level: int = 2, reveal: bool = False):
    """Progressive hints, never the answer first: the first turn gives the page and a guiding
    question; "another hint" adds a fill-in-the-blank sentence; "show the answer" (or a level
    past the last hint) adds the sentence itself."""
    if not answer.citations:
        return []
    cid, label, ss = _sources(answer)[0]
    hints, answer_sentence = [], None
    if label:
        hints.append(item("hint", template("hint_page", language, label), [cid], "hint_page"))
    defining = [s for s in ss if DEFINES.search(s)] or ss
    for s in defining:
        term = key_term(s, topics)
        if term:
            hints.append(item("hint", template("hint_term", language, term), [cid], "hint_term"))
            hints.append(item("hint", template("hint_cloze", language, cloze(s, term)), [cid],
                              "hint_cloze"))  # fmt: skip
            answer_sentence = s
            break
    if not reveal:  # never the answer unless asked for it, however few hints the page allows
        return hints[:level]
    return hints + [item("support", answer_sentence or defining[0], [cid])]


def summarize(answer, language, topics):
    out, seen = [], set()
    for cid, _, ss in _sources(answer):
        ranked = sorted(ss, key=lambda s: (not DEFINES.search(s), ss.index(s)))
        for s in ranked[:2] if len(answer.citations) <= 2 else ranked[:1]:
            if phrase(s) not in seen:
                seen.add(phrase(s))
                out.append(item("summary", s, [cid]))
    return out[:5]


def test_me(answer, language, topics, asked: frozenset = frozenset()):
    """A fill-in-the-blank question from the evidence; `asked` (questions already put in this
    conversation) are not repeated while another sentence can be used."""
    for cid, _, ss in _sources(answer):
        for s in sorted(ss, key=lambda s: not DEFINES.search(s)):
            term = key_term(s, topics)
            if (
                term
                and len(phrase(term)) >= 2
                and template("question", language, cloze(s, term)) not in asked
            ):
                return [item("question", template("question", language, cloze(s, term)), [cid],
                             "question")]  # fmt: skip
    return [item("question", template("no_question", language), [], "no_question")]


def grade(answer, language, reply: str, prior: Answer):
    """Feedback on a reply to the prior turn's Test Me question, from that question's own
    cited sentence. `answer` is the prior evidence again, so the sentence is citable."""
    question = next((i for i in prior.study.items if i.template == "question"), None)
    if question is None:
        return []
    cid = question.citation_ids[0]
    quote = next(c.quote for c in answer.citations if c.id == cid)
    blanked = _slot(question, language)
    expected, sentence = _fill(blanked, quote)
    name = "correct" if graded(reply, expected) else "incorrect"
    return [
        item("feedback", template(name, language, expected), [cid], name),
        item("support", sentence, [cid]),
    ]


def correct_understanding(answer, language, topics, statement: str, misconception: bool):
    if not answer.citations:
        return []
    claim = SELF.sub("", statement).strip(" ?।")
    cid, _, ss = _sources(answer)[0]
    quotes = [c.quote for c in answer.citations]
    verdict = Verdict.CONTRADICTED if misconception else assess(claim, quotes).verdict
    if verdict == Verdict.CONTRADICTED:
        name, kind = "disagree", "correction"
    elif verdict == Verdict.SUPPORTED:
        name, kind = "agree", "support"
    else:
        name, kind = "unclear", "support"
    words = {w.casefold() for w in re.findall(r"[\wঀ-৿]+", claim) if len(w) > 3}
    best = max(ss, key=lambda s: len(words & {w.casefold() for w in re.findall(r"[\wঀ-৿]+", s)}))
    return [item("verdict", template(name, language), [cid], name), item(kind, best, [cid])]


def math_items(problem: str, language: str):
    from services.api.math_solver import MathInputError, solve

    try:
        solution = solve(problem, language)
    except MathInputError:
        return None
    return [item("math_step", s) for s in solution.steps] + [
        item("math_answer", template("math_answer", language, solution.answer), (), "math_answer")
    ]


REVEAL = {"guide_me": "on_request", "test_me": "after_attempt"}


def answering(question: str, prior) -> bool:
    """Is this turn a reply to the previous turn's Test Me question (not "test me again")?"""
    from services.api.followups import intent

    asked = getattr(getattr(prior, "study", None), "items", None) or []
    return any(i.template == "question" for i in asked) and (intent(question) or ("",))[0] != "test"


def hint_level(question: str, prior) -> tuple[int, bool]:
    """(how many Guide Me hints, whether to reveal the answer): two hints at first, one more
    per "hint" follow-up, and the answer only on "show the answer" or once a "hint"
    follow-up finds no hint left."""
    from services.api.followups import intent

    asked = intent(question)
    if asked and asked[0] == "reveal":
        return 99, True
    study = getattr(prior, "study", None)
    if study is not None and study.mode == "guide_me" and asked and asked[0] == "hint":
        given = sum(i.kind == "hint" for i in study.items)
        return given + 1, False
    return 2, False


def study(mode, answer: Answer, question: str, language: str, topics=(), *,
          misconception: bool = False, prior: Answer | None = None) -> Answer:  # fmt: skip
    """The answer with its mode's study block (unchanged in explain mode)."""
    if mode == "explain" or mode is None:
        return answer
    problem = None
    maths = math_items(question, language) if mode == "step_by_step" else None
    if answer.answer_status in ("not_found", "unsupported") and maths is None:
        return answer  # nothing to teach from: the abstention stands as it is
    if mode == "step_by_step":
        if maths is not None:
            problem, items = question, maths
        else:
            items = text_steps(answer, language, topics)
    elif mode == "test_me" and answering(question, prior):
        items = grade(answer, language, question, prior)
    elif mode == "test_me":
        asked = frozenset(
            i.text
            for i in getattr(getattr(prior, "study", None), "items", [])
            if i.kind == "question"
        )
        items = test_me(answer, language, topics, asked)
    elif mode == "guide_me":
        # A follow-up ("another hint") keeps the term the previous hints were about.
        earlier = getattr(getattr(prior, "study", None), "items", None) or []
        topics = (*topics, *(_slot(i) for i in earlier if i.template == "hint_term"))
        level, reveal = hint_level(question, prior)
        items = guide_me(answer, language, topics, level, reveal)
        if (
            prior is not None
            and not reveal
            and items
            and len(items)
            <= sum(
                i.kind == "hint"
                for i in getattr(getattr(prior, "study", None), "items", None) or []
            )
        ):
            items = guide_me(answer, language, topics, level, True)  # hints used up: answer
    elif mode == "correct_understanding":
        items = correct_understanding(answer, language, topics, question, misconception)
    else:
        builder = {"explain_simply": explain_simply, "deep_dive": deep_dive,
                   "summarize": summarize}[mode]  # fmt: skip
        items = builder(answer, language, topics)
    if not items:
        return answer
    reveal = REVEAL.get(mode, "immediate")
    if mode == "test_me" and items[0].kind == "feedback":
        reveal = "immediate"  # graded: the answer may be shown now
    if mode == "guide_me" and items[-1].kind == "support":
        reveal = "immediate"  # the learner asked for the answer
    return answer.model_copy(
        update={"study": Study(mode=mode, items=items, reveal=reveal, problem=problem)}
    )


def _slot(i: StudyItem, language: str | None = None) -> str:
    """The variable part of a template item (either language when `language` is None)."""
    for k, variant in enumerate(TEMPLATES[i.template]):
        if language is not None and k != (language == "bn"):
            continue
        before, _, after = variant.partition("{slot}")
        if i.text.startswith(before) and i.text.endswith(after):
            return (
                i.text[len(before) : len(i.text) - len(after)] if after else i.text[len(before) :]
            )
    raise ValueError("study item does not match its template")


def _fill(blanked: str, quote: str) -> tuple[str, str]:
    """The term a blank stands for, and the whole sentence it was cut from."""
    before, sep, after = blanked.partition(BLANK)
    if not sep or BLANK in after:
        raise ValueError("a question needs exactly one blank")
    m = re.search(re.escape(before) + r"(.{1,60}?)" + re.escape(after), quote)
    if not m:
        raise ValueError("question is not cut from its cited excerpt")
    return m.group(1), m.group(0)


def verify_study(answer: Answer) -> None:
    """Every study item is an exact cited sentence, a checked template, or the maths engine's
    own output. Raises ValueError otherwise."""
    s = answer.study
    if s is None:
        return
    quotes = {c.id: c.quote for c in answer.citations}
    labels = {c.id: c.printed_page_label for c in answer.citations}
    maths = [i for i in s.items if i.kind in ("math_step", "math_answer")]
    if maths:
        shown = [i.model_dump() for i in maths]
        if s.mode != "step_by_step" or not any(
            (expected := math_items(s.problem or "", lang)) is not None
            and shown == [i.model_dump() for i in expected]
            for lang in ("en", "bn")
        ):
            raise ValueError("maths steps do not match the maths engine")
    for i in s.items:
        if i.kind in ("math_step", "math_answer"):
            continue
        if not set(i.citation_ids) <= set(quotes):
            raise ValueError("study item cites evidence the answer does not")
        cited = [quotes[c] for c in i.citation_ids]
        if i.template is None:
            if i.kind not in QUOTED or not cited or not any(i.text in q for q in cited):
                raise ValueError("study text is not an exact cited sentence")
            continue
        if i.template not in TEMPLATES:
            raise ValueError("unknown study template")
        kind = SLOT.get(i.template)
        if kind is None:
            if i.text not in TEMPLATES[i.template]:
                raise ValueError("study item does not match its template")
            continue
        value = _slot(i)
        ok = (
            (kind == "page" and value in {labels[c] for c in i.citation_ids})
            or (kind == "quote" and bool(value) and any(value in q for q in cited))
            or (kind == "cloze" and any(_safe_fill(value, q) for q in cited))
        )
        if not ok:
            raise ValueError("study template slot is not supported by its citation")


def _safe_fill(blanked: str, quote: str) -> bool:
    try:
        _fill(blanked, quote)
    except ValueError:
        return False
    return True
