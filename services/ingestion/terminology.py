"""Build a bilingual terminology index from the parallel self-authored demo books.

    python -m services.ingestion.terminology [--out FILE]

No translation is invented: every English-Bangla pair must be evidenced inside an aligned
page and sentence pair of the two books. Evidence kinds, strongest first:

- title:       aligned page headings ("Area and perimeter" / "ক্ষেত্রফল ও পরিসীমা", by order)
- definition:  "called X" / "this is X" against "X বলে" in the same aligned sentence pair,
               only when both sides define the same number of terms
- loanword:    the English spelling matches the romanized Bangla word (অক্সিজেন / oxygen)
- statistical: competitive linking over aligned sentences, Dice >= .8, >= 2 co-occurrences,
               no tie for either word

Everything weaker (single co-occurrence, ties, conflicting evidence) is kept as "review" and
is never used by retrieval. Pages are paired by topic only when their content agrees
(numbers and loanwords); sentences by a length-based dynamic program (1:1, 1:2, 2:1).
"""

import argparse
import json
import math
import re
from collections import Counter, defaultdict
from difflib import SequenceMatcher
from functools import lru_cache
from pathlib import Path

from services.api.banglish import (
    BANGLA_WORD,
    BN_FRAME,
    ENGLISH_WORDS,
    en_lemma,
    phonetic,
    romanize,
    skeleton,
    source_stems,
)
from services.ingestion.demo_books import pages_for

OUT = Path(__file__).parents[1] / "api/fixtures/terminology-demo.json"
EN_STOP = ENGLISH_WORDS | set(
    "also such about each every other into through than more most many very then when while "
    "because so but if until first its out up down around away back off over all both any no "
    "nor only own same some few just one two make makes made use used using called known "
    "usually often about per together another".split()
)
BN_STOP = BN_FRAME | set(
    "এই একটি হয় হলে করে করতে থাকে থাকা যায় এবং ও বা আর তবে কিন্তু যা যে সে এটি এদের এর "
    "তাই ফলে মতো জন্য সময় থেকে দিয়ে একে এভাবে যেখানে সেখানে আমরা আমাদের তার তা কোনো "
    "খুব অনেক প্রায় সাধারণত আবার নিচে উপরে মধ্যে ভেতরে দুটি".split()
)
BN_DIGITS = str.maketrans("০১২৩৪৫৬৭৮৯", "0123456789")


def en_words(text: str) -> list[str]:
    return [w for w in re.findall(r"[A-Za-z]+", text)]


def en_content(text: str) -> list[str]:
    return [en_lemma(w) for w in en_words(text) if len(w) >= 3 and w.lower() not in EN_STOP]


class Bangla:
    """Canonical Bangla forms: the shortest stem that is itself attested in the book."""

    def __init__(self, texts):
        self.attested = {w for t in texts for w in BANGLA_WORD.findall(t)}
        # A stem shared by two attested inflections counts as attested (ভূপৃষ্ঠে, ভূপৃষ্ঠের).
        shared = Counter(s for w in self.attested for s in source_stems(w) if s != w)
        self.attested |= {s for s, n in shared.items() if n >= 2}

    def canon(self, word: str) -> str:
        stems = sorted((s for s in source_stems(word) if s in self.attested), key=len)
        return stems[0] if stems else word

    def content(self, text: str) -> list[str]:
        out = []
        for w in BANGLA_WORD.findall(text):
            c = self.canon(w)
            if w not in BN_STOP and c not in BN_STOP and len(c) >= 2:
                out.append(c)
        return out


def sentences(text: str, lang: str) -> list[str]:
    body = text.split("\n\n", 1)[-1]
    pattern = r"(?<=[।!?])\s+" if lang == "bn" else r"(?<=[.!?])\s+(?=[A-Z])"
    return [s.strip() for s in re.split(pattern, body) if s.strip()]


def align_sentences(en: list[str], bn: list[str], ratio: float) -> list[tuple[list, list]]:
    """Gale-Church style: minimise |log(length ratio)| over 1:1, 1:2 and 2:1 beads."""

    def cost(a, b):
        la, lb = sum(len(x) for x in a), sum(len(x) for x in b)
        return abs(math.log((lb + 1) / ((la + 1) * ratio)))

    inf = float("inf")
    best = {(0, 0): (0.0, None)}
    for i in range(len(en) + 1):
        for j in range(len(bn) + 1):
            if (i, j) not in best:
                continue
            base = best[(i, j)][0]
            for di, dj, penalty in ((1, 1, 0.0), (1, 2, 0.4), (2, 1, 0.4)):
                ni, nj = i + di, j + dj
                if ni > len(en) or nj > len(bn):
                    continue
                c = base + cost(en[i:ni], bn[j:nj]) + penalty
                if c < best.get((ni, nj), (inf, None))[0]:
                    best[(ni, nj)] = (c, (i, j))
    if (len(en), len(bn)) not in best:
        return []
    beads, at = [], (len(en), len(bn))
    while at != (0, 0):
        prev = best[at][1]
        beads.append((list(range(prev[0], at[0])), list(range(prev[1], at[1]))))
        at = prev
    return beads[::-1]


@lru_cache(maxsize=None)
def loan_score(en: str, bn: str) -> float:
    e = phonetic(en.lower())
    e = re.sub(r"(?<=[^aeiou])y(?=[^aeiou]|$)", "i", e)  # chlorophyll -> -il
    e = re.sub(r"^c(?=[lr])", "k", e)
    e = re.sub(r"g(?=[eiy])", "j", e)  # oxygen
    b = phonetic(romanize(bn))
    return SequenceMatcher(None, e, b).ratio()


def loan_skeletons(en: str, bn: str) -> tuple[str, str]:
    e = re.sub(
        r"g(?=[eiy])", "j", re.sub(r"(?<=[^aeiou])y(?=[^aeiou]|$)", "i", phonetic(en.lower()))
    )
    return skeleton(re.sub(r"^c(?=[lr])", "k", e)), skeleton(phonetic(romanize(bn)))


DEF_EN = re.compile(
    r"(?:\bcalled|\bthis (?:change |process |shaking |spreading )?is(?: called)?)"
    r"\s+(?:the |an |a )?([a-z]+(?: [a-z]+)?)",
    re.I,
)
DEF_BN = re.compile(r"([ঀ-৿]+)\s+বলে(?![ঀ-৿])")


@lru_cache(maxsize=None)
def is_loan(en: str, bn: str) -> float:
    """Loanword score, or 0. Spelling similarity alone collides (change/আনে, past/পাশ), so
    the consonant skeletons must also agree on at least three consonants, unless near-exact."""
    s = loan_score(en, bn)
    ke, kb = loan_skeletons(en, bn)
    return s if s >= 0.95 or (s >= 0.8 and ke == kb and len(ke) >= 3) else 0.0


def extract(pages, bangla):
    """Return (entries, statistical review rows, beads) for confirmed page pairs."""
    en_chars = sum(len(e["text"]) for e, _ in pages) or 1
    ratio = sum(len(b["text"]) for _, b in pages) / en_chars
    beads = []  # (topic, en sentence indexes, bn sentence indexes, en text, bn text)
    for e, b in pages:
        es, bs = sentences(e["text"], "en"), sentences(b["text"], "bn")
        for ei, bi in align_sentences(es, bs, ratio):
            beads.append(
                (e["topic"], ei, bi, " ".join(es[i] for i in ei), " ".join(bs[i] for i in bi))
            )
    entries: dict[tuple[str, str], dict] = {}

    def add(en_term, bn_word, kind, conf, source):
        key = (en_term, bangla.canon(bn_word))
        row = entries.setdefault(
            key, {"en": key[0], "bn": key[1], "evidence": [], "sources": [], "confidence": 0.0}
        )
        if kind not in row["evidence"]:
            row["evidence"].append(kind)
        if source not in row["sources"]:
            row["sources"].append(source)
        row["confidence"] = max(row["confidence"], conf)

    # Titles, split on "and" / "ও" and paired by order when the part counts agree.
    for e, b in pages:
        et = re.sub(r"^the\s+", "", e["title"], flags=re.I).split(" and ")
        bt = b["title"].split(" ও ")
        if len(et) == len(bt):
            for x, y in zip(et, bt, strict=True):
                bn_words = BANGLA_WORD.findall(y)
                if len(bn_words) == 1:
                    term = " ".join(en_lemma(w) for w in en_words(x))
                    add(term, bn_words[0], "title", 0.95, {"topic": e["topic"], "part": "title"})

    # Definitions inside one bead, equal counts on both sides.
    for topic, ei, bi, et, bt in beads:
        ed = [" ".join(en_lemma(w) for w in m.split()) for m in DEF_EN.findall(et)]
        ed = [d for d in ed if d.split()[0] not in EN_STOP]
        bd = [w for w in DEF_BN.findall(bt) if w not in BN_STOP]
        if ed and len(ed) == len(bd):
            for x, y in zip(ed, bd, strict=True):
                add(x, y, "definition", 0.9, {"topic": topic, "en_sentence": ei, "bn_sentence": bi})

    # Loanwords inside one bead: mutual best spelling match.
    for topic, ei, bi, et, bt in beads:
        ew = {w.lower() for w in en_words(et) if len(w) >= 3 and w.lower() not in EN_STOP}
        bw = {bangla.canon(w) for w in BANGLA_WORD.findall(bt)} - BN_STOP
        for e in ew:
            if not bw:
                break
            b = max(bw, key=lambda x: loan_score(e, x))
            back = max(ew, key=lambda x: loan_score(x, b))
            if (score := is_loan(e, b)) and back == e:
                add(
                    en_lemma(e), b, "loanword", round(score, 3), {"topic": topic, "en_sentence": ei}
                )

    # Competitive linking on Dice over beads.
    en_bags = [set(en_content(et)) for _, _, _, et, _ in beads]
    bn_bags = [set(bangla.content(bt)) for _, _, _, _, bt in beads]
    ce, cb, cj = Counter(), Counter(), Counter()
    where = defaultdict(list)
    for n, (es, bs) in enumerate(zip(en_bags, bn_bags, strict=True)):
        ce.update(es)
        cb.update(bs)
        for e in es:
            for b in bs:
                cj[(e, b)] += 1
                where[(e, b)].append(n)
    dice = {p: 2 * c / (ce[p[0]] + cb[p[1]]) for p, c in cj.items()}
    review, linked_e, linked_b = [], set(), set()
    for (e, b), d in sorted(dice.items(), key=lambda x: (-x[1], -cj[x[0]], x[0])):
        if e in linked_e or b in linked_b or d < 0.8:
            continue
        rivals = [
            p
            for p, dd in dice.items()
            if dd == d
            and p != (e, b)
            and (p[0] == e or p[1] == b)
            and p[0] not in linked_e
            and p[1] not in linked_b
        ]
        srcs = [{"topic": beads[n][0], "en_sentence": beads[n][1]} for n in where[(e, b)]]
        # Two co-occurrences can be coincidence (stress "builds up" / চাপ twice): need three,
        # or two with perfect Dice, and no tie.
        if not rivals and (cj[(e, b)] >= 3 or (cj[(e, b)] >= 2 and d == 1.0)):
            linked_e.add(e)
            linked_b.add(b)
            for src in srcs:
                add(e, b, "statistical", round(d * min(1.0, cj[(e, b)] / 3), 3), src)
        else:
            reason = "tie" if rivals else f"{cj[(e, b)]} co-occurrence(s)"
            review.append(
                {
                    "en": e,
                    "bn": b,
                    "dice": round(d, 3),
                    "co": cj[(e, b)],
                    "reason": reason,
                    "sources": srcs,
                }
            )
    return entries, review, beads


def verify(entries) -> list[dict]:
    """One term against several Bangla words (or the reverse) is ambiguous unless a title or
    definition settles it; a weaker pair contradicted by such a source is rejected."""
    by_en, by_bn = defaultdict(list), defaultdict(list)
    for row in entries.values():
        by_en[row["en"]].append(row)
        by_bn[row["bn"]].append(row)
    strong = {"title", "definition"}
    out = []
    for row in entries.values():
        # A sub-phrase is not a rival reading (plate / tectonic plate -> প্লেট).
        clash = [
            r
            for r in by_en[row["en"]] + by_bn[row["bn"]]
            if r is not row
            and not set(r["en"].split()) <= set(row["en"].split())
            and not set(row["en"].split()) <= set(r["en"].split())
        ]
        mine = strong & set(row["evidence"])
        if clash and not mine and any(strong & set(r["evidence"]) for r in clash):
            row["status"], row["reason"] = "rejected", "contradicted by a title/definition pair"
        elif clash and not mine:
            row["status"], row["reason"] = "review", "competing alignments"
        else:
            row["status"] = "verified"
        forms = {phonetic(romanize(row["bn"]))}
        forms |= {f + "o" for f in forms if f[-1] not in "aeiou"}
        row["banglish_derived"] = sorted(forms)
        out.append(row)
    return out


def build() -> dict:
    en_pages, bn_pages = pages_for("en"), pages_for("bn")
    bangla = Bangla(p["text"] for p in bn_pages)

    def numbers(text):
        return set(re.findall(r"\d+", text.translate(BN_DIGITS)))

    bn_sets = {b["topic"]: set(bangla.content(b["text"])) for b in bn_pages}
    bn_raw = {b["topic"]: set(BANGLA_WORD.findall(b["text"])) for b in bn_pages}
    bn_nums = {b["topic"]: numbers(b["text"]) for b in bn_pages}
    df = Counter(w for words in bn_sets.values() for w in words)
    df.update(n for nums in bn_nums.values() for n in nums)

    def anchors(e_text, topic, lexicon):
        """Anchor evidence that this Bangla page renders this English page. Each anchor is
        weighted by rarity (1 / pages containing it), so common words cannot tie pages."""
        ew = {w.lower() for w in en_words(e_text) if len(w) >= 4}
        score = sum(1 / df[n] for n in numbers(e_text) & bn_nums[topic])
        for e in ew:
            hits = [b for b in bn_raw[topic] if is_loan(e, b)]
            if hits:
                score += 1 / max(1, df[bangla.canon(hits[0])])
        for e in set(en_content(e_text)):
            hit = lexicon.get(e, set()) & bn_sets[topic]
            if hit:
                score += 1 / min(df[b] for b in hit)
        return score

    def compatible(e, b):
        """Same chapter and position, plausible length ratio and sentence count."""
        es, bs = sentences(e["text"], "en"), sentences(b["text"], "bn")
        r = len(b["text"]) / len(e["text"])
        return (
            e["index"] == b["index"]
            and e["chapter"] == b["chapter"]
            and 0.6 <= r <= 1.25
            and abs(len(es) - len(bs)) <= 2
        )

    # Pages pair by topic id only when content agrees. "content" = the Bangla page is the
    # unique best anchor match among all Bangla pages; "structure" = same chapter and position,
    # compatible length and sentence count, and at least one agreeing anchor, but a rival page
    # scores as high (cross-page loans such as acid/এসিড vs the digestion page's অম্ল).
    # A page with no agreeing anchor is never used. Anchors: numbers, loanwords and terms
    # verified on already-paired pages. Iterate to a fixed point.
    lexicon: dict[str, set[str]] = {}
    for _ in range(6):
        pages, page_pairs = [], []
        for e in en_pages:
            b = next(p for p in bn_pages if p["topic"] == e["topic"])
            scores = {x["topic"]: anchors(e["text"], x["topic"], lexicon) for x in bn_pages}
            own, top = scores[e["topic"]], max(scores.values())
            rival = max((t for t in scores if t != e["topic"]), key=scores.get)
            if own == top and own > 0 and scores[rival] < own:
                status = "content-confirmed"
            elif own > 0 and compatible(e, b):
                status = "structure-confirmed"
            else:
                status = "rejected"
            page_pairs.append(
                {
                    "topic": e["topic"],
                    "status": status,
                    "anchor": round(own, 3),
                    "best_rival": rival,
                    "rival_anchor": round(scores[rival], 3),
                }
            )
            if status != "rejected":
                pages.append((e, b))
        entries, review, beads = extract(pages, bangla)
        rows = verify(entries)
        new = defaultdict(set)
        for r in rows:
            if r["status"] == "verified":
                new[r["en"]].add(r["bn"])
        if new == lexicon:
            break
        lexicon = new
    rows.sort(key=lambda r: (r["status"], r["en"]))
    rows += [{**r, "status": "review", "evidence": ["statistical"]} for r in review]
    return {
        "source": {
            "en_book": "demo-selfauthored-en",
            "bn_book": "demo-selfauthored-bn",
            "page_pairs": page_pairs,
            "pages_paired": dict(Counter(p["status"] for p in page_pairs)),
            "sentence_beads": len(beads),
        },
        "counts": dict(Counter(r["status"] for r in rows)),
        "entries": rows,
    }


def main(argv=None) -> None:
    p = argparse.ArgumentParser(prog="services.ingestion.terminology")
    p.add_argument("--out", type=Path, default=OUT)
    a = p.parse_args(argv)
    index = build()
    a.out.write_text(json.dumps(index, ensure_ascii=False, indent=1) + "\n")
    print(json.dumps({**index["source"], "counts": index["counts"]}, ensure_ascii=False))


if __name__ == "__main__":
    main()
