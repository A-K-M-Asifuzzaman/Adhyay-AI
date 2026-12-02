"""Claim-level support check for generated (`model_cited`) claims (QA-01 finding M02).

A conservative, rule-based check: it is NOT semantic entailment. It detects these specific
contradiction and over-claim classes, in English, Bangla and romanised Bangla (Banglish),
and otherwise fails safe:

- contradicted: a number, formula or unit not attested by the excerpt (`numeric.check`);
  negation that differs from the evidence sentence; an antonym or opposite term
  (faster/slower, increases/decreases, open/closed, বেশি/কম …), where swapping both
  the comparison word and the compared things ("A heavier than B" → "B lighter than A")
  keeps the meaning; and swapped subject and object around a shared verb ("A reflects B"
  → "B reflects A").
- insufficient: the claim adds a universal quantifier (all, always, only, সব …), a cause or
  condition (because, if, কারণ, যদি …) the evidence does not state, or words the evidence
  does not contain (beyond a small synonym list). Unknown vocabulary is never assumed to
  be a synonym, so valid paraphrases that change wording are rejected: safe, but strict.
- supported: none of the above, and the existing lexical-overlap floor is met.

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
                return t[: -len(s)]
        return t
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
        if t in STOP or t.isdigit():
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


def assess(claim: str, quotes: Sequence[str]) -> Assessment:
    from services.api.numeric import check, normalize, numbers

    if not quotes or not claim.strip():
        return Assessment(Verdict.INSUFFICIENT, "no cited evidence")
    if not check(claim, list(quotes)).ok:
        return Assessment(Verdict.CONTRADICTED, "a number, formula or unit is not attested")
    sentences = [s for q in quotes for s in SENTENCE.split(normalize(q)) if s.strip()]
    claim_norm = normalize(claim)
    c_stems = _stems(claim_norm)
    if not c_stems:
        return (
            Assessment(Verdict.SUPPORTED, "numbers only, all attested")
            if numbers(claim_norm)
            else Assessment(Verdict.OUT_OF_SCOPE, "no checkable content")
        )
    best = max(sentences, key=lambda s: len(set(_stems(s)) & set(c_stems)))
    e_stems = _stems(best)
    all_e = {s for q in sentences for s in _stems(q)}
    c_set, e_set = set(c_stems), set(e_stems)

    if _negated(claim_norm) != _negated(best):
        return Assessment(Verdict.CONTRADICTED, "negation differs from the evidence")
    # A worked example with at most one word ("So, 1/5 + 2/5 = 3/5") is judged by its numbers,
    # which numeric.check has already verified (the Phase A false-rejection fix).
    if numbers(claim_norm) and len(set(c_stems)) <= 1:
        return Assessment(Verdict.SUPPORTED, "worked example; numbers verified")

    converse = False
    claim_tokens = set(_tokens(claim_norm))
    # Opposites are looked up over every token, including stop words such as on/off.
    c_all = c_set | {stem(t) for t in claim_tokens}
    e_all = e_set | {stem(t) for t in _tokens(best)}
    flips = sum(1 for s in c_all if s in OPPOSITES and s not in e_all and OPPOSITES[s] & e_all)
    comparative = bool(claim_tokens & COMPARATIVE) and bool(set(_tokens(best)) & COMPARATIVE)
    if flips:
        if comparative:
            ignore = set(OPPOSITES) | {stem("more"), stem("less")}
            shared = (c_set & e_set) - ignore
            order_flip = int(
                _first_order(e_stems, shared) != _first_order(c_stems, shared)
                and sorted(_first_order(e_stems, shared)) == sorted(_first_order(c_stems, shared))
            )
            if (flips + order_flip) % 2:
                return Assessment(Verdict.CONTRADICTED, "comparison reversed")
            converse = True  # "A heavier than B" restated as "B lighter than A"
        else:
            return Assessment(Verdict.CONTRADICTED, "an opposite term replaces the evidence's")

    shared = c_set & e_set
    if not converse and _block_swapped(
        _first_order(e_stems, shared), _first_order(c_stems, shared)
    ):
        return Assessment(Verdict.CONTRADICTED, "subject and object swapped")

    if (claim_tokens & UNIVERSAL) - set(_tokens(best)):
        return Assessment(Verdict.INSUFFICIENT, "adds a universal claim the evidence does not make")
    evidence_tokens = {t for s in sentences for t in _tokens(s)}
    conditional_evidence = bool(evidence_tokens & CONDITION_EVIDENCE) or any(
        t.endswith(_nfc("লে")) for t in evidence_tokens
    )
    if claim_tokens & CAUSAL and not conditional_evidence:
        return Assessment(
            Verdict.INSUFFICIENT, "adds a cause or condition the evidence does not state"
        )

    novel = c_set - all_e - set(OPPOSITES) - {stem(t) for t in NEGATION_TOKENS}
    missing = e_set - c_set - set(OPPOSITES)
    if len(novel) == 1 and len(missing) == 1:
        return Assessment(
            Verdict.CONTRADICTED, f"term substituted: {missing.pop()} -> {novel.pop()}"
        )
    if novel:
        return Assessment(Verdict.INSUFFICIENT, f"words not in the evidence: {sorted(novel)[:4]}")
    if len(c_set & all_e) / len(c_set) < 0.5:
        return Assessment(Verdict.INSUFFICIENT, "too little overlap with the evidence")
    return Assessment(Verdict.SUPPORTED, "consistent with the cited evidence")
