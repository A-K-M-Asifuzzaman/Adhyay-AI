"""R-03 context engineering: follow-ups that refer to the previous answer.

"Explain that more simply", "explain the second point", "give another example", "compare
them", "continue", "test me on this": a follow-up that names no new topic is answered from the
previous answer's own verified evidence (and, for an example or a continuation, the nearby
passages of the same pages), chosen by what the learner asked for. No search runs, and nothing
of the earlier conversation is sent anywhere: only evidence IDs carry over, never the learner's
earlier text or the earlier answer's prose, so a prior message cannot steer the next answer.
"""

import re
from collections.abc import Sequence

from services.api.query_parts import generic_only

EXAMPLE = re.compile(
    r"\bfor\s+example\b|\bsuch\s+as\b|\bfor\s+instance\b|\be\.g\.|যেমন|উদাহরণ", re.I
)
ORDINALS = {
    "first": 1, "1st": 1, "second": 2, "2nd": 2, "third": 3, "3rd": 3, "fourth": 4, "4th": 4,
    "last": -1, "প্রথম": 1, "দ্বিতীয়": 2, "তৃতীয়": 3, "চতুর্থ": 4, "শেষ": -1, "prothom": 1,
    "ditiyo": 2, "dwitiyo": 2, "tritiyo": 3, "choturtho": 4, "shesh": -1,
}  # fmt: skip
INTENTS = (
    ("reveal", re.compile(
        r"\bshow\s+(?:me\s+)?the\s+answer\b|\breveal\b|\bgive\s+up\b|উত্তর(?:টা|টি)?\s+(?:দেখাও|বলো)"
        r"|uttor\s*(?:ta)?\s+(?:dekhao|bolo)", re.I)),
    ("hint", re.compile(r"\bhint\b|\bclue\b|সংকেত|ইঙ্গিত|songket|ingit", re.I)),
    ("test", re.compile(r"\b(?:test|quiz)\s+me\b|পরীক্ষা\s+(?:নাও|করো|নিন)|porikkha\s+(?:nao|koro)", re.I)),
    ("compare", re.compile(r"\bcompare\b|\bdifference\b|তুলনা|পার্থক্য|tulona|parthokko", re.I)),
    ("example", re.compile(r"\bexample\b|উদাহরণ|udahoron", re.I)),
    ("continue", re.compile(
        r"\bcontinue\b|\bgo\s+on\b|\bkeep\s+going\b|\bwhat\s+next\b|\btell\s+me\s+more\b"
        r"|তারপর|এরপর|আরও\s+বলো|চালিয়ে|tarpor|erpor|aro\s+bolo|chaliye", re.I)),
    ("point", re.compile(r"\bpoint\b|\bpart\b|পয়েন্ট|অংশ|\bongsho\b", re.I)),
    ("simpler", re.compile(
        r"\bsimpl(?:e|er|y)\b|\beasier\b|\bin\s+(?:other|easy)\s+words\b|সহজ|sohoj|shohoj", re.I)),
)  # fmt: skip
EXTRA = {"hint", "clue", "another", "show", "answer", "reveal", "give", "up", "সংকেত",
         "উত্তর", "উত্তরটা", "দেখাও", "songket", "uttor", "dekhao", "test", "quiz", "me", "on", "topic", "this", "compare", "point", "part", "continue",
         "go", "keep", "going", "next", "পরীক্ষা", "নাও", "করো", "তুলনা", "পয়েন্ট", "অংশ",
         "চালিয়ে", "যাও", "porikkha", "nao", "tulona", "ongsho", "chaliye", "jao", *ORDINALS}  # fmt: skip


def intent(question: str) -> tuple[str, int | None] | None:
    """What a follow-up asks of the previous answer, if it names no new topic."""
    from services.api.multilingual_rag import topical

    words = [w for w in topical(question) if w.lower() not in EXTRA]
    if words and not generic_only(words):
        return None  # a new topic: search as usual
    for name, pattern in INTENTS:
        if pattern.search(question):
            n = next((ORDINALS[w] for w in re.findall(r"[\wঀ-৿]+", question.lower())
                      if w in ORDINALS), None)  # fmt: skip
            return name, n
    return None


def bind(question: str, prior: Sequence, records: Sequence, prior_answer=None):
    """(evidence, mode for this turn) for a follow-up to the previous answer, or None to
    retrieve as usual. `prior` is the previous answer's evidence; `records` the scope."""
    found = intent(question)
    if not found or not prior:
        return None
    name, n = found
    order = {c.source_chunk_id: i for i, c in enumerate(getattr(prior_answer, "citations", []))}
    prior = sorted(prior, key=lambda e: order.get(e.block.id, len(order)))
    reading = sorted(records, key=lambda e: (e.page.pdf_page_index, e.block.span_start))
    if name in ("hint", "reveal"):
        return list(prior), "guide_me"
    if name == "test":
        return list(prior), "test_me"
    if name == "simpler":
        return list(prior), "explain_simply"
    if name == "compare":
        return (list(prior), None) if len(prior) >= 2 else None
    if name == "point":
        if n is None or not -len(prior) <= (n - 1 if n > 0 else n) < len(prior):
            return None
        return [prior[n - 1 if n > 0 else n]], None
    shown = {e.block.id for e in prior}
    pages = {e.page.id for e in prior}
    if name == "example":
        nearby = [e for e in reading if e.page.id in pages and e.block.id not in shown]
        examples = [e for e in nearby if EXAMPLE.search(_text(e))]
        return (examples[:2], None) if examples else None
    if name == "continue":
        last = max(reading.index(e) for e in prior if e in reading) if prior else -1
        following = [e for e in reading[last + 1 :] if e.block.id not in shown][:2]
        return (following, None) if following else None
    return None


def _text(e) -> str:
    return e.page.original_text[e.block.span_start : e.block.span_end]
