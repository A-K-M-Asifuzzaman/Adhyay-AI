"""R-01 query understanding: split a question into the parts that each need their own evidence,
and recognise questions that cannot be answered without more context. Deterministic, no model
call: a plain single-concept question costs nothing extra.

- Clauses joined by and/এবং/আর/ar, when both sides ask something ("What is a lever and what is
  a pulley?", "লিভার কী এবং কপিকল কী?"), become separate parts.
- A comparison ("compare A and B", "difference between A and B", "A ও B-এর পার্থক্য") becomes
  one part per compared concept; a bare "compare them" clause adds nothing to retrieve.
- At most MAX_PARTS parts: retrieval rounds and reranking stay bounded.
"""

import re

MAX_PARTS = 3
QW = (
    r"what|which|where|how|why|who|when|name|explain|describe|define|give|list|tell|compare"
    r"|কী|কি|কেন|কীভাবে|কিভাবে|কোথায়|কোন|কোনটি|কয়টি|কত|লেখো|বলো|ব্যাখ্যা|কাকে|কারা|কাদের"
    r"|ki|keno|kivabe|kibhabe|kothay|kon|koto|bolo|lekho|kake|kara|kader"
)
QWORD = re.compile(rf"(?:^|[\s,])(?:{QW})(?=[\s?,।.!]|$)", re.I)
CONJ = re.compile(r"\s*,?\s+(?:and|also|এবং|আর|ar|ebong)\s+", re.I)
SPLIT = re.compile(r";|\?(?=\s*\S)")
CUE = re.compile(
    r"\b(?:compare[sd]?|comparison|differences?|differ|different|versus|vs\.?)\b"
    r"|পার্থক্য|তুলনা|parthokko|parthoko|tulona",
    re.I,
)
PAIR = re.compile(r"(?:\s+(?:and|এবং|আর|ar|ebong|ও|o)\s+)", re.I)
FILLER = re.compile(
    r"\b(?:what|is|are|the|a|an|of|between|how|do|does|did|jobs?|work|works|explain|compare[sd]?"
    r"|their|them|its|in|to|differences?|differ|different|comparison|versus|vs)\b"
    r"|পার্থক্য|তুলনা|কী|কি|parthokko|parthoko|tulona|\bki\b|\ber\b|[?।.!,]",
    re.I,
)
# Words that name no topic: a question made only of these needs context to be answered.
GENERIC = {
    "process", "thing", "things", "topic", "this", "that", "it", "more", "about", "tell", "me",
    "explain", "describe", "details", "detail", "again", "why", "how", "simply", "simple",
    "simpler", "example", "another", "happen", "happens", "mean", "means", "point", "second",
    "first", "them", "they", "difference", "give", "please", "প্রক্রিয়া", "বিষয়", "বিষয়টা",
    "ব্যাপারটা", "আরও", "আরো", "সহজভাবে", "উদাহরণ", "কেন", "eta", "eita", "aro", "shohoje",
    "udahoron",
    # R-02: how to say it, not what about ("in simple words", "বুঝিয়ে বলো", "bujhiye bolo").
    "words", "word", "terms", "language", "way", "easy", "easier", "short", "shorter",
    "briefly", "brief", "differently", "slowly", "বুঝিয়ে", "বোঝাও", "বুঝাও", "বলো", "বলুন",
    "দাও", "দিন", "করো", "সহজ", "সহজে", "সংক্ষেপে", "বিস্তারিত", "ভাষায়", "আবার", "আরেকটি",
    "অন্য", "bujhiye", "bujhao", "bojhao", "bolo", "bolun", "dao", "din", "koro", "sohoj",
    "shohoj", "sohoje", "songkhepe", "bistarito", "bhashay", "abar", "arekta", "onno",
    "in", "of", "with", "a", "an", "the", "to", "for", "and", "e", "te",
}  # fmt: skip


def _concepts(part: str) -> list[str]:
    """For a comparison clause, the compared concepts ("a lever and a pulley" -> two)."""
    pieces = PAIR.split(part, maxsplit=1)
    if len(pieces) != 2:
        return [part]
    left = FILLER.sub(" ", pieces[0]).split()[-3:]
    right = FILLER.sub(" ", pieces[1]).split()[:3]
    if not left or not right:
        return [part]
    return [" ".join(left), " ".join(right)]


def split_parts(question: str) -> list[str]:
    """The independently retrievable parts of a question, in order, at most MAX_PARTS."""
    parts = []
    for chunk in SPLIT.split(question):
        pieces = [p.strip(" ,?") for p in CONJ.split(chunk)]
        # Join pieces back unless both sides of a conjunction ask something.
        clauses = [pieces[0]]
        for piece in pieces[1:]:
            if QWORD.search(" " + piece) and QWORD.search(" " + clauses[-1]):
                clauses.append(piece)
            else:
                clauses[-1] = f"{clauses[-1]} and {piece}"
        parts += [c for c in clauses if c]
    if CUE.search(question):
        expanded = []
        for part in parts:
            if PAIR.search(part):
                expanded += _concepts(part)
            elif FILLER.sub(" ", part).strip():  # "compare their differences" adds no topic
                expanded.append(part)
        parts = expanded
    parts = [p for p in (p.strip(" ,?।") for p in parts) if p]
    return list(dict.fromkeys(parts))[:MAX_PARTS] or [question.strip()]


def generic_only(words) -> bool:
    """True when the question's content words name no topic ("Explain the process.")."""
    return all(w.lower() in GENERIC for w in words)
