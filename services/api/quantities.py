"""Quantity normalisation for claim verification (QA-01-R4, Layer B).

Rewrites numbers and units into one canonical form, so that equal quantities compare equal
and unequal ones do not:

- scientific notation: "3 × 10^8" -> "300000000";
- number words: "two hundred and six" -> "206", "ত্রিশ" -> "30", "chhoyti" -> "6ti";
- units, including abbreviations and compound units, in English, Bangla and Banglish, to SI
  base units: "4.8 km", "4,800 metres" and "৪৮০০ মিটার" all become "4800 metre";
  "72 km/h" and "20 metres per second" both become "20 metre per second".

Applied identically to claims and evidence. It never decides support by itself; numeric.check
and the clause rules do.
"""

import re
from decimal import Decimal, InvalidOperation
from fractions import Fraction

BN_DIGITS = str.maketrans("০১২৩৪৫৬৭৮৯", "0123456789")
NUM = r"\d+(?:\.\d+)?"

# --- number words -----------------------------------------------------------------------------
_UNITS = {"zero": 0, "two": 2, "three": 3, "four": 4, "five": 5, "six": 6, "seven": 7,
          "eight": 8, "nine": 9, "ten": 10, "eleven": 11, "twelve": 12, "thirteen": 13,
          "fourteen": 14, "fifteen": 15, "sixteen": 16, "seventeen": 17, "eighteen": 18,
          "nineteen": 19, "twenty": 20, "thirty": 30, "forty": 40, "fifty": 50, "sixty": 60,
          "seventy": 70, "eighty": 80, "ninety": 90}  # fmt: skip
_SCALES = {"hundred": 100, "thousand": 1000, "million": 1_000_000}
# "one" alone is too often a pronoun; it counts only inside a compound ("one hundred").
_EN_SEQ = re.compile(
    r"\b(?:(?:one|"
    + "|".join(_UNITS)
    + "|"
    + "|".join(_SCALES)
    + r")(?:[\s-]+(?:and[\s-]+)?)?)+\b",
    re.I,
)
# Bangla and Banglish: single words (Bangla numerals are mostly unique words, so only the
# common ones are listed). Bare নয় / noy mean "not", never nine; they count only with টি/ti.
_BN = {"দুই": 2, "তিন": 3, "চার": 4, "পাঁচ": 5, "ছয়": 6, "সাত": 7, "আট": 8, "দশ": 10,
       "বিশ": 20, "ত্রিশ": 30, "চল্লিশ": 40, "পঞ্চাশ": 50, "ষাট": 60, "সত্তর": 70, "আশি": 80,
       "নব্বই": 90, "একশ": 100, "dui": 2, "tin": 3, "char": 4, "pach": 5, "chhoy": 6,
       "choy": 6, "shat": 7, "dosh": 10, "bish": 20, "trish": 30}  # fmt: skip
_BN_SUFFIXED_ONLY = {"নয়": 9, "noy": 9, "at": 8, "sat": 7, "দু": 2, "du": 2}  # only with টি/টা/ti/ta
_SUFFIX = ("টি", "টা", "ti", "ta")
_ENGLISH_HOMOGRAPHS = {"at", "sat", "tin", "char"}


def _english_number(words: str) -> int | None:
    total, current, seen = 0, 0, False
    for w in re.split(r"[\s-]+", words.lower()):
        if w in ("", "and"):
            continue
        if w == "one":
            current += 1
        elif w in _UNITS:
            current += _UNITS[w]
        elif w in _SCALES:
            current = max(current, 1) * _SCALES[w]
            if _SCALES[w] >= 1000:
                total, current = total + current, 0
        else:
            return None
        seen = True
    return total + current if seen else None


def number_words(text: str) -> str:
    def en(m: re.Match) -> str:
        phrase = m.group(0)
        stripped = phrase.strip(" -")
        if stripped.lower() in ("one", "and"):  # a lone "one" stays a word
            return phrase
        value = _english_number(stripped)
        return phrase if value is None else phrase.replace(stripped, str(value))

    text = _EN_SEQ.sub(en, text)

    def bn(m: re.Match) -> str:
        w = m.group(0)
        low = w.lower()
        for suf in _SUFFIX:
            base = low[: -len(suf)]
            if low.endswith(suf) and (base in _BN or base in _BN_SUFFIXED_ONLY):
                return f"{_BN.get(base, _BN_SUFFIXED_ONLY.get(base))}{suf}"
        if low in _BN and low not in _ENGLISH_HOMOGRAPHS:
            return str(_BN[low])
        return w

    return re.sub(r"[\wঀ-৿]+", bn, text)


# --- scientific notation ----------------------------------------------------------------------
def scientific(text: str) -> str:
    def sub(m: re.Match) -> str:
        try:
            value = Decimal(m.group(1)) * (Decimal(10) ** int(m.group(2)))
        except InvalidOperation:
            return m.group(0)
        return format(value.normalize(), "f")

    text = re.sub(rf"({NUM})\s*[×xX*·]\s*10\s*\^\s*(-?\d+)", sub, text)
    return re.sub(rf"\b({NUM})[eE]([+-]?\d+)\b", sub, text)


# --- units ------------------------------------------------------------------------------------
# name -> (dimension, factor to the base unit)
_LENGTH = {"km": 1000, "kilometre": 1000, "kilometer": 1000, "কিলোমিটার": 1000, "কিমি": 1000,
           "kilometres": 1000, "kilometers": 1000,
           "m": 1, "metre": 1, "meter": 1, "metres": 1, "meters": 1, "মিটার": 1, "মি": 1,
           "cm": Fraction(1, 100), "centimetre": Fraction(1, 100), "centimeter": Fraction(1, 100),
           "centimetres": Fraction(1, 100), "centimeters": Fraction(1, 100),
           "সেন্টিমিটার": Fraction(1, 100), "সেমি": Fraction(1, 100),
           "mm": Fraction(1, 1000), "millimetre": Fraction(1, 1000), "millimetres": Fraction(1, 1000),
           "মিলিমিটার": Fraction(1, 1000)}  # fmt: skip
_MASS = {"kg": 1000, "kilogram": 1000, "kilograms": 1000, "কিলোগ্রাম": 1000, "কেজি": 1000,
         "g": 1, "gram": 1, "grams": 1, "গ্রাম": 1, "tonne": 1_000_000, "tonnes": 1_000_000,
         "ton": 1_000_000, "tons": 1_000_000, "টন": 1_000_000}  # fmt: skip
_TIME = {"s": 1, "sec": 1, "second": 1, "seconds": 1, "সেকেন্ড": 1,
         "min": 60, "minute": 60, "minutes": 60, "মিনিট": 60,
         "h": 3600, "hr": 3600, "hour": 3600, "hours": 3600, "ঘণ্টা": 3600}  # fmt: skip
_BN_PER = {"সেকেন্ডে": 1, "মিনিটে": 60, "ঘণ্টায়": 3600}  # "ঘণ্টায় 15 কিলোমিটার" = per hour
BASE = {"length": "metre", "mass": "gram", "time": "second"}


def _fmt(value: Fraction) -> str:
    if value.denominator == 1:
        return str(value.numerator)
    return (
        format(Decimal(value.numerator) / Decimal(value.denominator), "f").rstrip("0").rstrip(".")
    )


def _lookup(name: str):
    key = name.lower().rstrip(".")
    for dim, table in (("length", _LENGTH), ("mass", _MASS), ("time", _TIME)):
        if key in table:
            return dim, Fraction(table[key])
    return None


_UNIT_WORD = r"[A-Za-zঀ-৿]+\.?"


def units(text: str) -> str:
    # Compound speed written with a slash or "per"/"every"/"প্রতি": N length / time.
    def speed(m: re.Match) -> str:
        a, b = _lookup(m.group(2)), _lookup(m.group(3))
        if not a or not b or a[0] != "length" or b[0] != "time":
            return m.group(0)
        return f"{_fmt(Fraction(m.group(1)) * a[1] / b[1])} metre per second"

    text = re.sub(
        rf"({NUM})\s*({_UNIT_WORD})\s*(?:/|\s+per\s+|\s+every\s+|\s+প্রতি\s+)({_UNIT_WORD})(?!\s*[²2]|\s+squared)",
        speed,
        text,
    )

    # Bangla "ঘণ্টায় N কিলোমিটার" / "প্রতি সেকেন্ডে N মিটার": per-time before the quantity.
    def bn_speed(m: re.Match) -> str:
        a = _lookup(m.group(3))
        if not a or a[0] != "length":
            return m.group(0)
        return f"{_fmt(Fraction(m.group(2)) * a[1] / _BN_PER[m.group(1)])} metre per second"

    text = re.sub(
        rf"(?:প্রতি\s+)?({'|'.join(_BN_PER)})\s*(?:(?:প্রায়|about|prai)\s*)?({NUM})\s*({_UNIT_WORD})",
        bn_speed,
        text,
    )

    # English "N metres per second" written out is handled above; a remaining "per second" after a
    # converted length is left as it is.
    def plain(m: re.Match) -> str:
        found = _lookup(m.group(2))
        if not found:
            return m.group(0)
        dim, factor = found
        return f"{_fmt(Fraction(m.group(1)) * factor)} {BASE[dim]}"

    return re.sub(rf"({NUM})\s*({_UNIT_WORD})(?![²³2/]|\w)", plain, text)


def normalise(text: str) -> str:
    """Canonical numbers and units, for claim and evidence alike."""
    text = text.translate(BN_DIGITS)
    text = re.sub(r"(?<=\d),(?=\d{3}\b)", "", text)  # 300,000 -> 300000
    text = scientific(number_words(text))
    text = re.sub(r"\s*°\s*C\b|\s*℃|\s*ডিগ্রি\s+সেলসিয়াস(?:ে)?", " degreescelsius", text)
    text = re.sub(r"\bdegrees? celsius\b", "degreescelsius", text, flags=re.I)
    text = re.sub(r"(\d)\s*%", r"\1 percent", text)
    full = {"cm": "centimetre", "m": "metre"}
    text = re.sub(
        r"\b(cm|m)\s*²|\b(cm|m)\^?2\b", lambda m: f"square {full[m.group(1) or m.group(2)]}", text
    )
    text = re.sub(
        r"\b(cm|m)\s*³|\b(cm|m)\^?3\b", lambda m: f"cubic {full[m.group(1) or m.group(2)]}", text
    )
    text = re.sub(
        r"\b(square|cubic) (centi)?met(?:re|er)s?\b",
        lambda m: f"{m.group(1)} {m.group(2) or ''}metre",
        text,
    )
    text = re.sub(r"\bg\s*/\s*cubic centimetre\b", "grams per cubic centimetre", text)
    text = re.sub(
        r"\bm\s*/\s*s\s*(?:²|\^?2)|metres? per second squared", "metre per second squared", text
    )
    text = units(text)
    # Compound units as single letter-only tokens (numeric.check reads letters after a number), so
    # "15 squaremetre" can never match "15 squarecentimetre"
    # on a shared first word.
    for compound in ("metre per second squared", "metre per second", "gram per cubic centimetre"):
        text = text.replace(compound, compound.replace(" ", ""))
    return re.sub(r"\b(square|cubic) (centimetre|metre)\b", r"\1\2", text)
