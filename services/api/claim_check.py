"""Claim-level support check for generated (`model_cited`) claims (QA-01 M02; R3 revision).

A conservative, rule-based check: it is NOT semantic entailment and not hallucination
prevention. It works clause by clause, in English, Bangla and romanised Bangla (Banglish), and
otherwise fails safe:

- normalisation: number words to digits (four/চারটি/charti = 4), °C and %, spelling variants
  (বিদ্যুৎ/বিদ্যুত), then `numeric.check`: an unattested number, formula or unit contradicts.
- clauses: evidence and claim are split at contrast and ", and" boundaries ("but", "while",
  "কিন্তু", "kintu" …). Each claim clause is judged against its best-matching evidence clause; an
  elliptical clause ("… but sand does not") keeps the previous predicate and a subject-less one
  ("… but does not attract copper") the previous subject. Words from a sibling clause of the
  same sentence do not count as support.
- contradicted: negation differing from the matched clause; an opposite term
  (faster/slower, বেশি/কম …); a comparison or order in time reversed, judged by what the
  marker attaches to ("than X", "after X", "X-এর চেয়ে"), so restating a fronted phrase is not a
  reversal while "B lighter than A" for "A heavier than B" is a valid converse; subject and
  object swapped around a middle (a reordered list or a passive restatement is not a swap).
- insufficient: a universal quantifier, cause or condition the evidence does not state; the
  evidence's condition restated as a fact; words the evidence does not contain (an opposite-list
  word counts unless its partner is in the evidence). Unknown vocabulary is never assumed to be
  a synonym, so paraphrases that change wording are rejected: safe, but strict.
- supported: none of the above, and the lexical-overlap floor is met.

Everything that is not `supported` is rejected by `verify_answer`.
"""

import re
import unicodedata
from collections.abc import Sequence
from dataclasses import dataclass
from enum import Enum


class Verdict(str, Enum):
    SUPPORTED = "supported"
    CONTRADICTED = "contradicted"
    INSUFFICIENT = "insufficient"
    OUT_OF_SCOPE = "out_of_scope"


@dataclass(frozen=True)
class Assessment:
    verdict: Verdict
    reason: str


def _nfc(s: str) -> str:
    return unicodedata.normalize("NFC", s)


WORD = re.compile(r"[\wঀ-৿]+")
SENTENCE = re.compile(r"(?<=[.!?।])\s+|\n+")

# Words that carry no claim content (articles, auxiliaries, prepositions, particles).
STOP = {
    _nfc(w)
    for w in (
        "a an the is are was were be been being am do does did has have had of to in on at by "
        "for with from into onto during near over under as it its it's this that these those "
        "there their they them he she his her we our you your i and or but also very well than "
        "then so which who whom whose what where when while out up down off about across through "
        "one same such can could may might will would shall should must just too "
        "হয় হয়ে হলো হল হবে ছিল আছে থাকে থাকলে এবং ও বা যে যা এই সেই একটি একটা টি এক "
        "করে করা হয়েছে এর তার তাদের থেকে দিয়ে জন্য চেয়ে মধ্যে সঙ্গে সাথে "
        "er e te ke theke ar ba o ek ti"
    ).split()
}
NEGATION_EN = re.compile(r"\b(not|no|never|none|nothing|neither|nor|without|cannot)\b|n't\b")
NEGATION_TOKENS = {_nfc(w) for w in "না নয় নেই নাই নি na noy nai nei".split()}
UNIVERSAL = {
    _nfc(w)
    for w in "all every always only entire each everyone everything never সব সকল সবসময় সর্বদা "
    "কেবল শুধু প্রতিটি সবাই shob sobshomoy shudhu".split()
}
CAUSAL = {
    _nfc(w)
    for w in "because therefore hence thus cause causes caused due lead leads result results "
    "if unless কারণ ফলে তাই যেহেতু সুতরাং যদি karon tai jodi".split()
}
CONDITION_EVIDENCE = CAUSAL | {"when", "whenever", "after", "once"}

_EN_SUFFIXES = ("ingly", "edly", "ing", "ies", "ed", "ly", "es", "er", "or", "s")
_BN_SUFFIXES = tuple(
    _nfc(s)
    for s in (
        "গুলোকে",
        "গুলো",
        "দের",
        "েরা",
        "য়ের",
        "রা",
        "কে",
        "তে",
        "য়ে",
        "য়",
        "টি",
        "টা",
        "ের",
        "র",
        "ে",
    )
)


def stem(token: str) -> str:
    t = _nfc(token.casefold())
    if re.fullmatch(r"[a-z]+", t):
        if t.endswith("ies") and len(t) > 4:
            return t[:-3] + "y"
        for s in _EN_SUFFIXES:
            if t.endswith(s) and len(t) - len(s) >= 3:
                t = t[: -len(s)]
                break
        return t[:-1] if t.endswith("e") and len(t) > 4 else t  # dissolve/dissolves
    for s in _BN_SUFFIXES:
        if t.endswith(s) and len(t) - len(s) >= 2:
            return t[: -len(s)]
    return t


def _pairs(*words: tuple[str, str]) -> dict[str, set[str]]:
    out: dict[str, set[str]] = {}
    for a, b in words:
        sa, sb = stem(a), stem(b)
        out.setdefault(sa, set()).add(sb)
        out.setdefault(sb, set()).add(sa)
    return out


# Opposite terms. A flip is counted when the claim uses one side and the evidence the other.
OPPOSITES = _pairs(
    ("faster", "slower"), ("fast", "slow"), ("quickly", "slowly"), ("more", "less"),
    ("more", "fewer"), ("increases", "decreases"), ("increases", "reduces"),
    ("rises", "falls"), ("higher", "lower"), ("high", "low"), ("larger", "smaller"),
    ("bigger", "smaller"), ("heavier", "lighter"), ("longer", "shorter"), ("long", "short"),
    ("hot", "cold"), ("warm", "cool"), ("absorbs", "releases"), ("gains", "loses"),
    ("open", "closed"), ("on", "off"), ("before", "after"), ("above", "below"),
    ("inside", "outside"), ("strong", "weak"), ("expands", "contracts"), ("north", "south"),
    ("east", "west"), ("liquid", "gas"), ("liquid", "solid"), ("solid", "gas"),
    ("melting", "freezing"), ("evaporation", "condensation"), ("attracts", "repels"),
    ("conductor", "insulator"), ("accepts", "rejects"), ("adds", "subtracts"),
    ("দ্রুত", "ধীরে"), ("বেশি", "কম"), ("বাড়ে", "কমে"), ("বড়", "ছোট"), ("উপরে", "নিচে"),
    ("গরম", "ঠান্ডা"), ("শোষণ", "ত্যাগ"), ("গ্রহণ", "ত্যাগ"), ("বন্ধ", "খোলা"),
    ("লম্বা", "খাটো"), ("দীর্ঘ", "খাটো"), ("ভারী", "হালকা"), ("বাষ্পীভবন", "ঘনীভবন"),
    ("গলন", "হিমায়ন"), ("তরল", "বায়বীয়"), ("তরল", "কঠিন"),
    ("druto", "dhire"), ("beshi", "kom"), ("bare", "kome"), ("boro", "choto"), ("bondho", "khola"),
    # R-01 development set: attract/repel in Bangla and romanized Bangla.
    ("আকর্ষণ", "বিকর্ষণ"), ("akorshon", "bikorshon"),
)  # fmt: skip
COMPARATIVE = {_nfc(w) for w in ("than", "চেয়ে", "চাইতে", "cheye")}

# Synonyms, drawn ONLY from the development set and the existing test suite (never held-out): each maps to
# the stem used in the evidence. Small on purpose: unknown wording fails safe.
SYNONYMS = {stem(a): stem(b) for a, b in (
    ("give", "release"), ("produce", "make"), ("poorly", "poor"), ("conducts", "conductor"),
    ("turns", "changes"),  # from the existing grounding suite (test_rag), not held-out
    ("ছাড়ে", "ত্যাগ"), ("দ্রবণীয়", "দ্রবীভূত"),
)}  # fmt: skip


def _tokens(text: str) -> list[str]:
    return [_nfc(t.casefold()) for t in WORD.findall(_nfc(text))]


def _stems(text: str) -> list[str]:
    out = []
    for t in _tokens(text):
        if t in STOP:
            continue
        s = stem(t)
        out.append(SYNONYMS.get(s, s))
    return out


def _negated(text: str) -> bool:
    lowered = _nfc(text.casefold())
    return bool(NEGATION_EN.search(lowered)) or any(t in NEGATION_TOKENS for t in _tokens(text))


def _first_order(stems: list[str], keep: set[str]) -> list[str]:
    seen, out = set(), []
    for s in stems:
        if s in keep and s not in seen:
            seen.add(s)
            out.append(s)
    return out


def _block_swapped(e: list[str], c: list[str]) -> bool:
    """c is e with two blocks exchanged around a non-empty middle: P X M Y S -> P Y M X S."""
    n = len(e)
    if n < 3 or len(c) != n or e == c:
        return False
    for i in range(n):
        for j in range(i + 1, n):
            for k in range(j + 1, n):
                for m in range(k + 1, n + 1):
                    p, x, mid, y, s = e[:i], e[i:j], e[j:k], e[k:m], e[m:]
                    if mid and p + y + mid + x + s == c:
                        return True
    return False


# --- QA-01-R3: clause-level checking and normalisation -------------------------------------
# Number words become digits (so "four", "চারটি", "charti" and "4" agree). Bare নয় / noy are
# negations, never "nine"; "one" is a pronoun too often to map.
def prepare(text: str) -> str:
    """Spelling, number and unit normalisation applied to claim and evidence alike (R4: the
    canonical quantities of `quantities.normalise`)."""
    from services.api.quantities import normalise

    return normalise(_nfc(text).replace("ৎ", "ত"))  # বিদ্যুৎ = বিদ্যুত


# Clause boundaries: contrast, ", and", ";" (English, Bangla, Banglish).
CLAUSE = re.compile(
    r",?\s+(?:but|while|whereas|although|though|however|yet)\s+|;\s+|,\s+and\s+"
    r"|\s+and\s+(?=(?:does|do|did|is|are|was|were|can|cannot|could|has|have|had|will|would|not|never)\b)"
    r"|\s*,?\s*(?:কিন্তু|অথচ|তবে)\s+|,\s*(?:আর|এবং)\s+|,?\s+kintu\s+|,\s+(?:ar|ebong)\s+"
)
_AUX = {
    _nfc(w)
    for w in "does do did is are was were can cannot has have had will would should not".split()
}
LIST_JOIN = {_nfc(w) for w in "and or এবং ও বা আর ar ebong ba o".split()}
PASSIVE = {_nfc(w) for w in ("by", "দ্বারা", "diye", "dara")}
ORDER_MARKERS = COMPARATIVE | {_nfc(w) for w in ("before", "after", "আগে", "পরে", "age", "pore")}
# Bangla and Banglish markers follow what they mark ("বাতাসের চেয়ে", "যুদ্ধের পরে").
POSTPOSITIONS = {_nfc(w) for w in ("চেয়ে", "চাইতে", "cheye", "আগে", "পরে", "age", "pore")}


def _marked(text: str) -> set[str]:
    """Content stems attached to the first order marker: what follows "than/before/after", or
    what precedes a Bangla postposition, within the same comma-delimited phrase."""
    for phrase in re.split(r"[,;:]", _nfc(text)):
        tokens = _tokens(phrase)
        for i, t in enumerate(tokens):
            if t in ORDER_MARKERS:
                span = tokens[max(0, i - 1) : i] if t in POSTPOSITIONS else tokens[i + 1 : i + 6]
                return {stem(x) for x in span if x not in STOP and x not in ORDER_MARKERS}
    return set()


_UNIT_TOKENS = {"metre", "gram", "second", "degreescelsius", "metrepersecond",
                "metrepersecondsquared", "grampercubiccentimetre", "squaremetre",
                "squarecentimetre", "cubicmetre", "cubiccentimetre", "percent"}  # fmt: skip


def _sov(text: str) -> bool:
    """Bangla or Banglish word order (verb after its objects)."""
    from services.api.banglish import is_banglish

    return bool(re.search(r"[ঀ-৿]", text)) or is_banglish(text)


def _bindings(text: str) -> list[tuple[str, str | None]]:
    """(number, the word it belongs to): the counted thing right after it ("two ventricles");
    otherwise, when a unit or nothing follows, its predicate: the nearest content word before it
    in English, after the unit in Bangla and Banglish ("100 °C-এ জমে")."""
    tokens = [t.casefold() for t in re.findall(r"\d+(?:\.\d+)?|[\wঀ-৿]+", _nfc(text))]

    def content(t: str) -> str | None:
        number = bool(re.fullmatch(r"\d+(?:\.\d+)?", t))
        skip = t in STOP or number or t in _UNIT_TOKENS or _is_negation(t)
        return None if skip else stem(t)

    sov, out = _sov(text), []
    for i, t in enumerate(tokens):
        if not re.fullmatch(r"\d+(?:\.\d+)?", t):
            continue
        following = [x for x in tokens[i + 1 :] if x not in STOP and not _is_negation(x)]
        if following and content(following[0]):
            out.append((t, content(following[0])))
            continue
        span = tokens[i + 1 :] if sov else reversed(tokens[:i])
        out.append((t, next((c for c in map(content, span) if c), None)))
    return out


def _norm_sentence(text: str) -> str:
    return " ".join(_nfc(text).casefold().split()).rstrip(".!?।").strip()


def _is_negation(token: str) -> bool:
    return bool(NEGATION_EN.fullmatch(token)) or token in NEGATION_TOKENS


@dataclass
class _Clause:
    text: str
    stems: list[str]
    negated: bool
    sentence: int


def _clauses(sentences: list[str]) -> list[_Clause]:
    out: list[_Clause] = []
    for i, sentence in enumerate(sentences):
        parts = [p for p in CLAUSE.split(sentence) if p and p.strip()]
        prev: _Clause | None = None
        for part in parts:
            stems = _stems(part)
            neg = _negated(part)
            if prev is not None:
                tokens = _tokens(part)
                # "…, but does not attract copper": a clause without its own subject keeps the
                # previous one's.
                if tokens and tokens[0] in _AUX and prev.stems and prev.stems[0] not in stems:
                    stems = [prev.stems[0], *stems]
                # "…, but sand does not": an elliptical clause keeps the previous predicate.
                if len([x for x in stems if not _is_negation(x)]) <= 1:
                    stems = stems + [s for s in prev.stems[1:] if s not in stems]
            clause = _Clause(part, stems, neg, i)
            out.append(clause)
            prev = clause
    return out


def _list_items(text: str) -> set[str]:
    """Stems that appear as items of a coordinated list ("water, air and warmth")."""
    tokens = _tokens(text)
    items: set[str] = set()
    for i, t in enumerate(tokens):
        if t in LIST_JOIN and 0 < i < len(tokens) - 1:
            items.update({stem(tokens[i - 1]), stem(tokens[i + 1])})
    for m in re.finditer(r"([\wঀ-৿]+)\s*,\s*([\wঀ-৿]+)", _nfc(text.casefold())):
        items.update({stem(m.group(1)), stem(m.group(2))})
    return items


def assess(claim: str, quotes: Sequence[str]) -> Assessment:
    from services.api.numeric import check, normalize, numbers

    if not quotes or not claim.strip():
        return Assessment(Verdict.INSUFFICIENT, "no cited evidence")
    # Layer C (R4): a claim that is exactly one whole sentence of its cited excerpt is supported
    # by that excerpt. Which excerpt may be cited, and whether it is authorised, are checked
    # elsewhere (verify_citation, rights); a fragment of a sentence never takes this path.
    cited = {_norm_sentence(s) for q in quotes for s in SENTENCE.split(q) if s.strip()}
    said = [_norm_sentence(s) for s in SENTENCE.split(claim) if s.strip()]
    if said and all(s in cited for s in said):
        return Assessment(Verdict.SUPPORTED, "exact whole sentences of the cited excerpt")
    claim_p, quotes_p = prepare(claim), [prepare(q) for q in quotes]
    # "It is not true that X" and "It is false that X" both mean "not X".
    claim_p = re.sub(r"(?i)\bit is (?:not true|false) that\b", "not", claim_p)
    if not check(claim_p, quotes_p).ok:
        return Assessment(Verdict.CONTRADICTED, "a number, formula or unit is not attested")
    sentences = [s for q in quotes_p for s in SENTENCE.split(normalize(q)) if s.strip()]
    claim_norm = normalize(claim_p)
    words = {x for x in _stems(claim_norm) if not re.fullmatch(r"\d+", x)}
    if not words:
        return (
            Assessment(Verdict.SUPPORTED, "numbers only, all attested")
            if numbers(claim_norm)
            else Assessment(Verdict.OUT_OF_SCOPE, "no checkable content")
        )
    # A worked example with at most one word ("So, 1/5 + 2/5 = 3/5") is judged by its numbers,
    # which numeric.check has already verified (the Phase A false-rejection fix).
    if numbers(claim_norm) and len(words) <= 1:
        return Assessment(Verdict.SUPPORTED, "worked example; numbers verified")
    evidence = _clauses(sentences)
    worst = None
    for part in [p for p in CLAUSE.split(claim_norm) if p and p.strip()]:
        if not _stems(part):
            continue
        a = _assess_clause(part, evidence, sentences)
        if a.verdict is Verdict.CONTRADICTED:
            return a
        if a.verdict is not Verdict.SUPPORTED and worst is None:
            worst = a
    return worst or Assessment(Verdict.SUPPORTED, "consistent with the cited evidence")


def _assess_clause(claim: str, evidence: list[_Clause], sentences: list[str]) -> Assessment:
    c_stems = _stems(claim)
    c_set = set(c_stems)

    def score(e: _Clause) -> tuple[float, int]:
        overlap = len(set(e.stems) & c_set)
        return overlap - 0.01 * len(set(e.stems) - c_set), -e.sentence

    best = max(evidence, key=score)
    e_stems, e_set = best.stems, set(best.stems)
    # Words may come from the matched clause or from other cited sentences, but not from a
    # sibling clause of the same sentence (that clause is about something else).
    allowed = e_set | {s for e in evidence if e.sentence != best.sentence for s in e.stems}

    if _negated(claim) != best.negated:
        return Assessment(Verdict.CONTRADICTED, "negation differs from the evidence")
    # R4: a number belongs to its predicate. "freezes at 100" contradicts "freezes at 0 ... and
    # boils at 100" even though 100 appears in the sentence.
    evidence_numbers = _bindings(sentences[best.sentence])
    claim_words = set(_stems(claim))
    claim_numbers = _bindings(claim)
    # Only single-quantity claims: word-order binding is not reliable enough for several.
    for number, word in claim_numbers if len(claim_numbers) == 1 else []:
        tied = {n for n, w in evidence_numbers if w == word}
        if tied & {n for n, w in claim_numbers if w == word}:
            continue  # the claim also states the evidence's value for this word
        # ... and in the evidence this number belongs only to words the claim does not use.
        elsewhere = {w for n, w in evidence_numbers if n == number}
        if word and tied and number not in tied and not elsewhere & claim_words:
            return Assessment(Verdict.CONTRADICTED, f"{number} is tied to another quantity")

    claim_tokens = set(_tokens(claim))
    best_tokens = set(_tokens(best.text)) | set(best.stems)
    c_all = c_set | {stem(t) for t in claim_tokens}
    e_all = e_set | {stem(t) for t in best_tokens}
    flips = sum(1 for s in c_all if s in OPPOSITES and s not in e_all and OPPOSITES[s] & e_all)
    ordered = bool(claim_tokens & ORDER_MARKERS) and bool(best_tokens & ORDER_MARKERS)
    converse = False
    if flips or ordered:
        if ordered:
            # The order flips when the thing attached to the marker changes ("faster in water
            # than in air" -> "faster in air than in water"); "after the war" stays after the
            # war however the sentence is arranged.
            em, cm = _marked(best.text) & c_set, _marked(claim) & e_set
            order_flip = int(bool(em or cm) and em != cm)
            if (flips + order_flip) % 2:
                return Assessment(Verdict.CONTRADICTED, "comparison or order in time reversed")
            converse = bool(flips)  # "A heavier than B" restated as "B lighter than A"
        else:
            return Assessment(Verdict.CONTRADICTED, "an opposite term replaces the evidence's")

    shared = c_set & e_set
    passive = bool(claim_tokens & PASSIVE) != bool(best_tokens & PASSIVE)
    if not converse and not passive:
        eo, co = _first_order(e_stems, shared), _first_order(c_stems, shared)
        listed = _list_items(best.text)
        if _block_swapped(eo, co):
            moved = {a for a, b in zip(eo, co) if a != b}
            if not moved <= listed:
                return Assessment(Verdict.CONTRADICTED, "subject and object swapped")

    # "If a plant gets no sunlight, it cannot make food" does not say that a plant gets no
    # sunlight: a claim made only of the condition, without a condition word, overreaches.
    condition = re.match(r"(?i)\s*(?:if|when|whenever|unless|যদি|jodi)\b(.*?),", best.text)
    if condition and not claim_tokens & CONDITION_EVIDENCE:
        cond = set(_stems(condition.group(1)))
        if {s for s in c_set if not _is_negation(s)} <= cond:
            return Assessment(Verdict.INSUFFICIENT, "states the evidence's condition as a fact")
    # R4 (English word order only): a claim whose subject is only an object in the matched
    # clause ("Deer are carnivores" from "tigers are carnivores that eat deer") is not supported.
    if not _sov(claim) and not passive and c_stems and e_stems:
        lead = {stem(w) for w in CONDITION_EVIDENCE | UNIVERSAL} | {"not", "no"}
        c0 = next((x for x in c_stems if x not in lead), "")
        e0 = next((x for x in e_stems if x not in lead), "")
        others = [e_stems.index(x) for x in (c_set & e_set) - {c0} - lead]
        late = c0 in e_set and others and all(k < e_stems.index(c0) for k in others)
        if c0 != e0 and late and e0 not in c_set:
            return Assessment(Verdict.INSUFFICIENT, "the subject has another role in the evidence")
    if (claim_tokens & UNIVERSAL) - best_tokens:
        return Assessment(Verdict.INSUFFICIENT, "adds a universal claim the evidence does not make")
    evidence_tokens = {t for s in sentences for t in _tokens(s)}
    conditional_evidence = bool(evidence_tokens & CONDITION_EVIDENCE) or any(
        t.endswith(_nfc("লে")) for t in evidence_tokens
    )
    if claim_tokens & CAUSAL and not conditional_evidence:
        return Assessment(
            Verdict.INSUFFICIENT, "adds a cause or condition the evidence does not state"
        )

    # An opposite-list word is new vocabulary unless its partner is in the evidence (then it
    # was judged as a flip above).
    novel = {s for s in c_set - allowed if not (s in OPPOSITES and OPPOSITES[s] & e_all)} - {
        stem(t) for t in NEGATION_TOKENS
    }
    missing = e_set - c_set - set(OPPOSITES)
    if len(novel) == 1 and len(missing) == 1:
        return Assessment(
            Verdict.CONTRADICTED, f"term substituted: {missing.pop()} -> {novel.pop()}"
        )
    if novel:
        return Assessment(Verdict.INSUFFICIENT, f"words not in the evidence: {sorted(novel)[:4]}")
    if len(c_set & allowed) / len(c_set) < 0.5:
        return Assessment(Verdict.INSUFFICIENT, "too little overlap with the evidence")
    return Assessment(Verdict.SUPPORTED, "consistent with the cited evidence")
