"""Banglish (Bangla written in Latin letters) -> Bangla words of the learner's own book.

Students type "salokshongshleshon kivabe hoy?" for "সালোকসংশ্লেষণ কীভাবে হয়?". Spellings vary
(sh/s/ষ, bh/v, ph/f, o/a, doubled letters), so words are compared by their consonant skeleton:
each Bangla word in scope is romanized deterministically, both sides are reduced to
consonants, and a Latin query word is expanded with the in-scope Bangla words that share its
skeleton. Free and local: no model, no network.

Safeguards: only Latin words of Banglish questions are expanded; question words ("ki",
"keno", "kivabe") never are; at most MAX_EXPANSIONS per word, exact skeletons first; the
original query is always kept; expansions come only from the scope's own vocabulary.
"""

import json
import math
import os
import re
import unicodedata
from collections import Counter
from collections.abc import Sequence
from difflib import SequenceMatcher, get_close_matches
from functools import lru_cache
from pathlib import Path

# Bangla letters -> Latin. Inherent vowel "o" is added after a consonant unless a vowel sign,
# a virama (্) or the end of the word follows.
CONSONANTS = {
    "ক": "k",
    "খ": "kh",
    "গ": "g",
    "ঘ": "gh",
    "ঙ": "ng",
    "চ": "ch",
    "ছ": "chh",
    "জ": "j",
    "ঝ": "jh",
    "ঞ": "n",
    "ট": "t",
    "ঠ": "th",
    "ড": "d",
    "ঢ": "dh",
    "ণ": "n",
    "ত": "t",
    "থ": "th",
    "দ": "d",
    "ধ": "dh",
    "ন": "n",
    "প": "p",
    "ফ": "ph",
    "ব": "b",
    "ভ": "bh",
    "ম": "m",
    "য": "j",
    "র": "r",
    "ল": "l",
    "শ": "sh",
    "ষ": "sh",
    "স": "s",
    "হ": "h",
    "ড়": "r",
    "ঢ়": "rh",
    "য়": "y",
    "ৎ": "t",
}
VOWELS = {
    "অ": "o",
    "আ": "a",
    "ই": "i",
    "ঈ": "i",
    "উ": "u",
    "ঊ": "u",
    "ঋ": "ri",
    "এ": "e",
    "ঐ": "oi",
    "ও": "o",
    "ঔ": "ou",
}
SIGNS = {
    "া": "a",
    "ি": "i",
    "ী": "i",
    "ু": "u",
    "ূ": "u",
    "ৃ": "ri",
    "ে": "e",
    "ৈ": "oi",
    "ো": "o",
    "ৌ": "ou",
}
VIRAMA, ANUSVARA, VISARGA, CHANDRABINDU = "্", "ং", "ঃ", "ঁ"
# ড় ঢ় য় may be stored precomposed or as base + nukta; fold both to one private letter each.
NUKTA = {
    "\u09dc": "\ue001",
    "\u09dd": "\ue002",
    "\u09df": "\ue003",
    "\u09a1\u09bc": "\ue001",
    "\u09a2\u09bc": "\ue002",
    "\u09af\u09bc": "\ue003",
}
CONSONANTS.update({"\ue001": "r", "\ue002": "rh", "\ue003": "y"})

MAX_EXPANSIONS = 3
QUESTION_WORDS = set(
    "ki kii kee keno kno kivabe kibhabe kibabe kemon kemne kothay kotha kobe kon kon kara ke "
    "kake kar koto koyta koita ache achhe hoy hoi hoye kore kora kori korte korbo jay jai dey "
    "dei bolo bolen bol er ar o e te theke diye niye ba na ta ti gula gulo shob sob dorkar "
    "lage lagbe pare jodi tahole "
    # pronouns, time and filler words: structure, not topic
    "ami amar amake amra amader amio tumi tomar tomake tomra apni apnar apnader se tar take "
    "tara tader eta eti ota oita ei oi ekhon ekhane aj ajke ajker kal kalke porshu ekta ekti "
    "kichu kichhu".split()
)


def romanize(word: str) -> str:
    """Deterministic Latin spelling of a Bangla word (for matching, not for display)."""
    word = unicodedata.normalize("NFC", word)
    for a, b in NUKTA.items():
        word = word.replace(a, b)
    out, i = [], 0
    while i < len(word):
        ch = word[i]
        nxt = word[i + 1] if i + 1 < len(word) else ""
        if ch == "ক" and word[i + 1 : i + 3] == VIRAMA + "ষ":  # ক্ষ is read "kh"
            out.append("kh")
            i += 3
            if i < len(word) and word[i] in SIGNS:
                out.append(SIGNS[word[i]])
                i += 1
            continue
        if ch in CONSONANTS:
            prev_virama = i > 0 and word[i - 1] == VIRAMA
            # ব-ফলা and য-ফলা only double the consonant before them (জ্বলে, ম্যাগমা),
            # except ম্ব, where ব is spoken (আলম্ব). Their vowel sign still counts.
            # After a reph (র্) the consonant is the spoken one, not a ফলা: উর্বর "urbor".
            reph = word[i - 2 : i - 1] == "র"
            if (
                prev_virama
                and not reph
                and (ch == "য" or (ch == "ব" and word[i - 2 : i - 1] != "ম"))
            ):
                i += 1
                if i < len(word) and word[i] in SIGNS:
                    out.append(SIGNS[word[i]])
                    i += 1
                elif i < len(word) and word[i] not in (VIRAMA, ANUSVARA, VISARGA, CHANDRABINDU):
                    out.append("o")  # its inherent vowel is still spoken: ধ্বনি "dhoni" (R-03)
                continue
            out.append(CONSONANTS[ch])
            if nxt in SIGNS:
                out.append(SIGNS[nxt])
                i += 2
                continue
            if nxt != VIRAMA and i + 1 < len(word) and nxt not in (ANUSVARA, VISARGA, CHANDRABINDU):
                out.append("o")
            i += 1
            continue
        if ch in VOWELS:
            out.append(VOWELS[ch])
        elif ch == ANUSVARA:
            out.append("ng")
        elif ch == VISARGA:
            out.append("h")
        i += 1  # virama, chandrabindu and anything else add nothing
    return "".join(out)


def phonetic(latin: str) -> str:
    """Fold common consonant spellings without discarding vowel evidence."""
    s = latin.lower()
    s = s.replace("chh", "C").replace("ch", "C")
    s = re.sub(r"c(?=[iey])", "s", s)  # "acid" -> "asid"
    s = s.replace("c", "k").replace("C", "c")
    for a, b in (
        ("kh", "k"),
        ("gh", "g"),
        ("jh", "j"),
        ("th", "t"),
        ("dh", "d"),
        ("ph", "p"),
        ("bh", "b"),
        ("sh", "s"),
        ("rh", "r"),
        ("ng", "n"),
        ("f", "p"),
        ("v", "b"),
        ("z", "j"),
        ("q", "k"),
        ("x", "ks"),
    ):
        s = s.replace(a, b)
    s = re.sub(r"[^a-z]", "", s)
    return re.sub(r"(.)\1+", r"\1", s.replace("w", "y"))


def skeleton(latin: str) -> str:
    """Consonant skeleton for candidate discovery, never sufficient relevance by itself."""
    return re.sub(r"(.)\1+", r"\1", re.sub(r"[aeiouy]", "", phonetic(latin)))


def spelling_score(latin: str, bangla: str) -> float:
    return SequenceMatcher(None, phonetic(latin), phonetic(romanize(bangla))).ratio()


LATIN_WORD = re.compile(r"[A-Za-z]+")
BANGLA_WORD = re.compile(r"[ঀ-৿]+")

# Common Banglish structure words with one standard Bangla spelling. Content words are never
# listed here: they are matched against the authorized source's own vocabulary instead.
PIVOT_FUNCTION_WORDS = {
    "ki": "কী",
    "kii": "কী",
    "keno": "কেন",
    "kivabe": "কীভাবে",
    "kibhabe": "কীভাবে",
    "koto": "কত",
    "koyta": "কয়টি",
    "koita": "কয়টি",
    "koyti": "কয়টি",
    "kon": "কোন",
    "kothay": "কোথায়",
    "ar": "আর",
    "theke": "থেকে",
    "hoy": "হয়",
    "na": "না",
}
PIVOT_MATCH = 0.75


@lru_cache(maxsize=65536)
def _bangla_phonetic(word: str) -> str:
    return phonetic(romanize(word))


def bangla_pivot(question: str, vocabulary: Sequence[str]) -> str:
    """A Bangla-script reading of a Banglish question for cross-lingual scoring.

    Each Latin word becomes the closest Bangla word of the authorized source when the spelling
    match is close enough; otherwise it stays as written. Used only to score candidate passages,
    never shown to the learner or treated as the learner's words.
    """
    # An ordered vocabulary (most frequent first) decides ties between words that sound alike;
    # an unordered one is sorted, so ties still resolve the same way every time.
    ordered = isinstance(vocabulary, (list, tuple))
    index = _phonetic_index(
        tuple(dict.fromkeys(vocabulary)) if ordered else tuple(sorted(set(vocabulary)))
    )

    def substitute(match):
        word = match[0].lower()
        if word in PIVOT_FUNCTION_WORDS:
            return PIVOT_FUNCTION_WORDS[word]
        if len(word) < 3 or not index:
            return match[0]
        close = get_close_matches(phonetic(word), index, n=1, cutoff=PIVOT_MATCH)
        return index[close[0]] if close else match[0]

    return LATIN_WORD.sub(substitute, question)


@lru_cache(maxsize=32)
def _phonetic_index(words: tuple[str, ...]) -> dict[str, str]:
    index: dict[str, str] = {}
    for word in words:  # the first word for a sound wins (see bangla_pivot)
        index.setdefault(_bangla_phonetic(word), word)
    return index


ENGLISH_WORDS = set(
    "the a an is are was were be been what why how which who whom whose when where does do did "
    "of to in on for with from by at as and or not this that these those it its can could should "
    "would will shall may might must has have had there their they them you your we our".split()
)


def is_banglish(question: str) -> bool:
    """Latin script only, and reads as Bangla: a Banglish particle ("ki", "keno", "er"), or no
    English function words. "What does water do?" stays English and is never expanded."""
    if BANGLA_WORD.search(question):
        return False
    words = [w.lower() for w in LATIN_WORD.findall(question)]
    if not words:
        return False
    return any(w in QUESTION_WORDS for w in words) or not any(w in ENGLISH_WORDS for w in words)


class Vocabulary:
    """Skeleton index of the Bangla words in one scope."""

    def __init__(self, texts: list[str]):
        counts = Counter(w for t in texts for w in BANGLA_WORD.findall(t))
        self.by_skeleton: dict[str, list[tuple[int, str]]] = {}
        for word, n in counts.items():
            key = skeleton(romanize(word))
            if len(key) >= 2:
                self.by_skeleton.setdefault(key, []).append((n, word))

    def strong(self, latin_word: str) -> list[str]:
        """In-scope Bangla words that spell this word exactly (3+ consonants): strong enough to
        count as evidence that the question is about this scope."""
        key = skeleton(latin_word)
        if latin_word.lower() in QUESTION_WORDS or len(key) < 3:
            return []
        return [w for _, w in self.by_skeleton.get(key, [])]

    def expand(self, latin_word: str) -> list[str]:
        if latin_word.lower() in QUESTION_WORDS:
            return []
        key = skeleton(latin_word)
        if len(key) < 2:
            return []
        exact = sorted(self.by_skeleton.get(key, []), reverse=True)
        found = [w for _, w in exact]
        if len(found) < MAX_EXPANSIONS and len(key) >= 4:
            # Inflected forms: হৃৎপিণ্ডে vs "hritpinde"; one extra or missing final consonant.
            near = sorted(
                (n, w)
                for k, words in self.by_skeleton.items()
                if k != key
                and (k.startswith(key) or key.startswith(k))
                and abs(len(k) - len(key)) <= 1
                for n, w in words
            )
            found += [w for _, w in reversed(near) if w not in found]
        # Skeletons collide (phone/pani, team/tama). Rank full spellings before the cap,
        # otherwise frequent incidental words can hide the actual topic word.
        found = sorted(set(found), key=lambda w: (-spelling_score(latin_word, w), w))
        return [w for w in found if spelling_score(latin_word, w) >= 0.8][:MAX_EXPANSIONS]


def expansions(question: str, vocabulary: Vocabulary) -> dict[str, list[str]]:
    """{latin word: [in-scope Bangla words]} for a Banglish question, else {}."""
    if not is_banglish(question):
        return {}
    out = {}
    for word in LATIN_WORD.findall(question):
        found = vocabulary.expand(word)
        if found:
            out[word.lower()] = found
    return out


def skeleton_tokens(text: str) -> list[str]:
    """Every Bangla or Latin word of a text as its consonant skeleton (for skeleton BM25)."""
    out = []
    for word in re.findall(r"[\w\u0980-\u09FF]+", text.casefold()):
        if BANGLA_WORD.fullmatch(word):
            key = skeleton(romanize(word))
        elif LATIN_WORD.fullmatch(word):
            key = "" if word in QUESTION_WORDS else skeleton(word)
        else:
            key = word
        if len(key) >= 2:
            out.append(key)
    return out


# Generic request predicates, selected on the pre-existing development set. Unknown topic
# words stay in the denominator: a familiar country plus an unsupported relation must fail.
REQUEST_WORDS = set(
    "jinish niyom ber korar kaj gurutto purno valo upokari pawa toiri shuru chorai".split()
)


def evidence_coverage(question: str, passages: list[str]) -> float:
    """Require the original query's topics to agree within one passage. Never fuse weak
    spelling matches from unrelated passages into a confident evidence decision.
    Thresholds: full spelling >= .8; >= .75 topic coverage and a specific anchor.
    Tuned only on phase-b1/dev-questions.json and dev-negatives.json.
    """
    asked = {w.lower() for w in LATIN_WORD.findall(question) if len(w) >= 3}
    asked -= QUESTION_WORDS | REQUEST_WORDS
    if not asked or asked <= UNIT_WORDS:
        return 0.0
    best = 0.0
    for text in passages:
        matches = expansions(question, Vocabulary([text]))
        covered = asked & matches.keys()
        anchor = any(
            len(skeleton(w)) >= 3 or any(phonetic(w) == phonetic(romanize(b)) for b in matches[w])
            for w in covered
        )
        if anchor:
            best = max(best, len(covered) / len(asked))
    return best if best >= 0.75 else 0.0


# The comparison operator is structural, but still demands two distinct grounded terms.
COMPARISON = {"parthokko", "parthokya", "tafat", "farak", "পার্থক্য", "তফাত"}
# Transparent lexical aliases for common code-switches. Each must appear in the passage.
CODE_SWITCH = {
    "bar": "দণ্ড",
    "brake": "ব্রেক",
    "circuit": "বর্তনী",
    "force": "বল",
    "gravity": "মহাকর্ষ",
    "led": "এলইডি",
    "light": "আলো",
    "magnet": "চুম্বক",
    "numerator": "লব",
    "oxygen": "অক্সিজেন",
    "pole": "মেরু",
    "same": "একই",
    "dui": "দুটি",
    "surface": "ভূপৃষ্ঠ",
    "chlorophyll": "ক্লোরোফিল",
    # Added from remediation development failures only (phase-b3c/development.json).
    "acid": "এসিড",
    "earthquake": "ভূমিকম্প",
    "fixed": "স্থির",
    "litmus": "লিটমাস",
    "moon": "চাঁদ",
    "pulley": "কপিকল",
    "use": "ব্যবহার",
}
BN_FRAME = set(
    "কী কি কেন কোথায় কীভাবে কিভাবে কীসের হয় করে করি যায় এ এর আর এবং ও বলো "
    # postpositions, determiners and request nouns: structure, like QUESTION_WORDS/REQUEST_WORDS
    "কোন কোনটি কোনো কে জন্য থেকে দিয়ে সাথে সঙ্গে মধ্যে নিয়ে গিয়ে হলে কাজ নিয়ম".split()
)
UNIT_WORDS = {"second", "minute", "meter", "metre", "kg", "সেকেন্ড", "মিনিট", "মিটার"}


@lru_cache(maxsize=8192)
def source_stems(word: str) -> frozenset[str]:
    # The word plus every reading with one attested Bangla inflection stripped. Endings are
    # ambiguous (ছাত্রদের = ছাত্র+দের, চাঁদের = চাঁদ+ের), so keep each candidate stem.
    suffixes = ("দের", "গুলো", "রা", "কে", "তে", "য়ের", "ের", "ালে", "ানো", "র", "ে")
    return frozenset(
        {word}
        | {word.removesuffix(x) for x in suffixes if word.endswith(x) and len(word) - len(x) >= 3}
    )


def en_lemma(word: str) -> str:
    w = word.lower()
    if len(w) > 4 and w.endswith("ies"):
        return w[:-3] + "y"
    if len(w) > 4 and re.search(r"(?:ss|x|ch|sh|o)es$", w):
        return w[:-2]
    if len(w) > 3 and w.endswith("s") and not re.search(r"(?:ss|is|us)$", w):
        return w[:-1]
    return w


TERMINOLOGY = Path(__file__).parent / "fixtures/terminology-demo.json"


TERMINOLOGY_AUDIT = Path(__file__).parent / "fixtures/terminology-audit.json"
# Evidence that names the pair in the source itself. Co-occurrence statistics alone were
# wrong in 6 of 62 audited pairs, so they stay disabled until a teacher reviews them.
SOURCE_EVIDENCE = {"title", "definition", "loanword"}


@lru_cache(maxsize=1)
def terms() -> dict[str, frozenset[str]]:
    """English -> Bangla pairs from services/ingestion/terminology.py that retrieval may use:
    machine status "verified", at least one source-naming evidence kind (title, definition or
    loanword), and not disabled by the audit overlay. Statistical-only, "review" and
    "rejected" rows never reach retrieval. ADHYAY_TERMINOLOGY_STATISTICAL=1 re-enables
    statistical-only pairs for evaluation; audited bad pairs stay disabled regardless."""
    if not TERMINOLOGY.exists():
        return {}
    statistical = os.environ.get("ADHYAY_TERMINOLOGY_STATISTICAL") == "1"
    disabled = set()
    if TERMINOLOGY_AUDIT.exists():
        audit = json.loads(TERMINOLOGY_AUDIT.read_text())
        disabled = {(r["en"], r["bn"]) for r in audit["disabled"]}
        approved = audit.get("teacher_approved", [])
    out: dict[str, set[str]] = {}
    for r in approved if TERMINOLOGY_AUDIT.exists() else []:
        out.setdefault(r["en"], set()).add(r["bn"])  # human-reviewed, any machine status
    for row in json.loads(TERMINOLOGY.read_text())["entries"]:
        if row["status"] != "verified" or (row["en"], row["bn"]) in disabled:
            continue
        if statistical or SOURCE_EVIDENCE & set(row["evidence"]):
            out.setdefault(row["en"], set()).add(row["bn"])
    return {k: frozenset(v) for k, v in out.items()}


@lru_cache(maxsize=8192)
def aliases(term: str) -> frozenset[str]:
    key = term.replace("_", " ")
    found = terms().get(key) or terms().get(" ".join(en_lemma(w) for w in key.split()))
    return found or frozenset()


@lru_cache(maxsize=1)
def multiword() -> list[tuple[re.Pattern, str]]:
    keys = sorted((k for k in terms() if " " in k), key=len, reverse=True)
    return [(re.compile(rf"\b{k.replace(' ', r's? ')}s?\b"), k.replace(" ", "_")) for k in keys]


@lru_cache(maxsize=4096)
def recovery_terms(question: str) -> tuple[tuple[str, ...], bool]:
    text = unicodedata.normalize("NFC", question.casefold())
    # Verified multiword English terms stay one topic ("solar system", "tectonic plates").
    for pattern, joined in multiword():
        text = pattern.sub(joined, text)
    words = re.findall(r"[a-z_]+|[ঀ-৿]+", text)
    comparison = bool(set(words) & COMPARISON)
    frame = QUESTION_WORDS | REQUEST_WORDS | BN_FRAME | COMPARISON | {"ra", "jonno", "modhye"}
    return tuple(dict.fromkeys(w for w in words if w not in frame and len(w) >= 2)), comparison


@lru_cache(maxsize=8192)
def roman_forms(word: str) -> frozenset[str]:
    # Chandrabindu is often typed as "n" (চাঁদ -> chand).
    sources = source_stems(word) | {word.replace("ঁ", "ন্")}
    forms = {phonetic(romanize(w)) for w in sources}
    # ঙ্গ romanizes as "ngg", which learners write "ng" (and phonetic folds to "n").
    forms |= {f.replace("ng", "n") for f in forms}
    # Learners usually write the final inherent vowel that romanize omits (গ্রহ -> groho).
    forms |= {f + "o" for f in forms if f and f[-1] not in "aeiou"}
    # Romanization inserts inherent 'o' inside conjuncts that a learner may omit.
    variants = {
        form[:i] + form[i + 1 :]
        for form in forms
        if len(skeleton(form)) >= 3
        for i in range(1, len(form) - 1)
        if form[i] == "o" and form[i - 1] not in "aeiou" and form[i + 1] not in "aeiou"
    }
    return frozenset({glide(f) for f in forms | variants} | forms | variants)


def glide(form: str) -> str:
    """The য় glide between vowels is often written as a vowel or dropped (jouar, joar)."""
    return re.sub(r"(?<=[aeiou])[yuw](?=[aeiou])", "", form)


def inherent_o_dropped(form: str) -> set[str]:
    """A learner may add the inherent 'o' that the romanizer omits (shunnosthane)."""
    return {
        form[:i] + form[i + 1 :]
        for i in range(1, len(form) - 1)
        if form[i] == "o" and form[i - 1] not in "aeiou" and form[i + 1] not in "aeiou"
    }


@lru_cache(maxsize=1 << 17)
def recovery_match(term: str, word: str) -> bool:
    if term == word:
        return True
    if BANGLA_WORD.fullmatch(term):
        return bool(source_stems(term) & source_stems(word))
    if CODE_SWITCH.get(term) in source_stems(word):
        return True
    # Source-verified terminology: the Bangla equivalent must itself occur in this passage.
    if any(a in source_stems(word) for a in aliases(term)):
        return True
    if not BANGLA_WORD.fullmatch(word):
        return False
    return bool(term_variants(term) & roman_forms(word))


@lru_cache(maxsize=8192)
def term_variants(term: str) -> frozenset[str]:
    form = phonetic(term)
    # A trailing possessive 'r' in Latin transliteration is independent of source inflection.
    # Keep vowel evidence: this is exact folded matching, not another skeleton-only pass.
    variants = {form}
    for suffix in ("er", "r", "e"):
        if form.endswith(suffix):
            variants.add(form.removesuffix(suffix))
    variants |= {glide(f) for f in variants}
    if len(skeleton(form)) >= 3:
        variants |= {v for f in list(variants) for v in inherent_o_dropped(f)}
    # Exact folded spelling with vowels: two consonants, or four letters (upay, chaya, ovabe).
    return frozenset(f for f in variants if len(f) >= 3 and (len(skeleton(f)) >= 2 or len(f) >= 4))


def recovery_candidates(question: str, passages: list[str]) -> list[list[str]]:
    """Return one set of matching scope words per original topic for an alternate BM25 query."""
    terms, _ = recovery_terms(question)
    words = sorted({w for text in passages for w in BANGLA_WORD.findall(text)})
    if not 2 <= len(terms) <= 12 or len(words) > 12000:
        return []
    return [
        sorted({w for w in words if recovery_match(term, w)})[:MAX_EXPANSIONS] for term in terms
    ]


def enough_topics(found: int, total: int, comparison: bool = False) -> bool:
    """The evidence_coverage rule (>= .75 of original topics), applied within one passage.
    Two- and three-topic questions still need every topic; comparisons always need all.
    """
    return found >= 2 and found >= (total if comparison else math.ceil(0.75 * total))


def recovery_support(question: str, text: str) -> bool:
    terms, comparison = recovery_terms(question)
    if not 2 <= len(terms) <= 12:
        return False
    # A comparison needs both entities together. For other questions allow one passage,
    # since an explanation often introduces a subject before naming its action.
    passages = re.split(r"[।!?]|(?<!\d)\.(?!\d)", text) if comparison else [text]
    # In mixed text, an explicit possessive before "gravity" names the actor.
    # A passage merely mentioning that actor elsewhere is insufficient.
    actor = re.search(r"([ঀ-৿]+(?:ের|র))\s+gravity\b", question.casefold())
    for passage in passages:
        if actor and not re.search(rf"{re.escape(actor[1])}\s+মহাকর্ষ", passage):
            continue
        words = set(re.findall(r"[a-z]+|[ঀ-৿]+", passage.casefold()))
        matches = [{w for w in words if recovery_match(term, w)} for term in terms]
        hit = [m for m in matches if m]
        if enough_topics(len(hit), len(terms), comparison) and len(set().union(*hit)) >= len(hit):
            return True
    return False
