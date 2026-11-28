"""OCR evidence quality: which chunks may back a verified answer, and which stay unverified.

Built from the manual OCR audit (docs/rag/CORPUS-COST-REPORT.md §4). Each risk names a
specific way OCR corrupts meaning, shown there on real pages:

- mixed_digit_scripts: Bangla and Latin digits on one line. Tesseract swaps ৪ (four) and 8,
  so "৪০ মিটার" became "80 মিটার" and "8টি" became "৪টি".
- lost_superscript: an exponent dropped or replaced ("2x?", "(m+n)®", "10°", "x 107").
- possible_exponent_or_subscript: a letter immediately followed by digits ("x2", "H2O"). The
  superscript or subscript formatting is gone, so "x2" may mean x² and "H2SO4" cannot be
  checked against the page.
- detached_numbers: lines holding only numbers in mathematical text. Stacked fractions
  (numerator or denominator alone on a line) and superscripts both end up there: rendered
  "2x² + 3y² = 50" is read as a line "2 2" above "2x +3y =50".
- lost_subscript: element symbols run together with punctuation ("H,SO," for H₂SO₄), where
  subscripts were read as commas. A lone "CO," cannot be told from ordinary text and is missed.
- latin_noise_in_bangla: short capitalised Latin tokens inside Bangla text ("CIA", "PAPA"),
  where Tesseract read Bangla words as Latin garbage.
- diagram_labels: many short label-like lines. Labels are read, but which part each one points
  to is lost.
- latin_digit_in_bangla_digit_book: a Latin digit in a book that prints only Bangla digits
  (bangla-digit-books.json: the books the audit found to print no Latin script). Tesseract
  misreads ৪ as 8 and ০ as 0, so such a digit is almost always an OCR error.
- danda_between_digits: "৩।৫": a decimal point read as a danda.
- table_values: four or more lines carrying two or more numbers each. Column alignment is lost.
- numeric_unreviewed: in mathematics, physics, chemistry and accounting books, any line with a
  number and an operator, or three or more numbers in the chunk. A wrong digit there changes
  the answer, and machine checks cannot prove a digit right, so a person must review it first.
- equation_unreviewed: an equation-like line ("x = 5", "v = u + at") in any book.

A flagged chunk is still searchable (so "page 10 problem 2" finds its page), but it is never
verified evidence: answers built on it must send the learner to the original page.
"""

import json
import re
import unicodedata
from pathlib import Path

LOW_CONFIDENCE = 60.0
# Official scan too coarse for OCR (72 ppi on 109 of 114 pages; the Google Drive mirror is the
# byte-identical file). Excluded until a better source exists.
SOURCE_LIMITED = {"HjIjv0lM02ZfHv7": "Class 7 Pali: 72 ppi scan"}

BANGLA_DIGIT_BOOKS = frozenset(
    json.loads((Path(__file__).parent / "bangla-digit-books.json").read_text())
)
# Book categories by title, most specific first ("উচ্চতর গণিত" before "গণিত").
CATEGORIES = [
    ("mathematics", ["গণিত", "Mathematics", "উচ্চতর গণিত", "Higher Mathematics"]),
    ("physics", ["পদার্থবিজ্ঞান", "Physics"]),
    ("chemistry", ["রসায়ন", "Chemistry"]),
    ("biology", ["জীববিজ্ঞান", "Biology"]),
    ("science", ["বিজ্ঞান", "Science"]),
    ("arabic", ["আরবি"]),
    ("pali", ["পালি"]),
    ("sanskrit", ["সংস্কৃত"]),
    ("accounting_finance", ["হিসাববিজ্ঞান", "Accounting", "ফিন্যান্স", "Finance"]),
    ("language", ["বাংলা", "English", "আনন্দপাঠ", "চারুপাঠ", "সপ্তবর্ণা", "সাহিত্য-কণিকা"]),
]
NUMERIC_SUBJECTS = {"mathematics", "physics", "chemistry", "accounting_finance"}


def category(title: str) -> str:
    # NFC: "য়" is one code point in some titles and য + nukta in others.
    title = unicodedata.normalize("NFC", title)
    for name, keys in CATEGORIES:
        for k in sorted((unicodedata.normalize("NFC", k) for k in keys), key=len, reverse=True):
            if k in title and not (
                name == "science"
                and any(x in title for x in ("পদার্থ", "জীব", "গার্হস্থ্য", "হিসাব", "Home", "Political"))
            ):
                return name
    return "humanities"


BN_DIGIT = re.compile(r"[০-৯]")
LATIN_DIGIT = re.compile(r"[0-9]")
# A variable or point label carrying a mangled exponent ("x?", "AB? =", "(m+n)®"), or powers of
# ten ("10°", "x 107"). Not a word before "?": "Is it correct?" is a question, not x².
LOST_SUPERSCRIPT = re.compile(
    r"(?<![A-Za-z])(?:[a-z]|[A-Z]{1,2})[?®°*¢]|\)[®°*¢]|\)\?(?=\s*[-—–+=×÷]|\s*$)"
    r"|10\s?[°?*'\"]|[x×X]\s?10\d{1,2}\b"
)
LETTER_DIGITS = re.compile(r"(?<![A-Za-z0-9])[A-Za-z]{1,2}\d+(?:[A-Za-z]{1,2}\d*)*(?![A-Za-z0-9])")
NUMBER_LINE = re.compile(r"^[\s0-9০-৯.,_=+\-–—]*[0-9০-৯][\s0-9০-৯.,_=+\-–—]*$")
MATH_OPERATOR = re.compile(r"[=+×÷−]")
LOST_SUBSCRIPT = re.compile(r"(?<![A-Za-z])[A-Z][a-z]?[,.'`][A-Z]")
NUMBER = re.compile(r"[0-9০-৯]+(?:[.,][0-9০-৯]+)*")
DANDA_DIGITS = re.compile(r"[0-9০-৯]\s?।\s?[0-9০-৯]")
EQUATION = re.compile(r"[\w)\]]\s*=\s*[-\w(√]")
LATIN_CAPS = re.compile(r"(?<![A-Za-z])[A-Z]{2,7}(?![A-Za-z])")
# Real Latin in Bangla books: acronyms, and geometry point labels (distinct letters A-H).
ACRONYMS = set(
    "DNA RNA ICT CPU USB ATM GPS SMS HIV AIDS BCG UN UNO WHO UNESCO UNICEF SAARC OIC GDP IT AC "
    "DC LED LCD RAM ROM PC TV BBC CNG LPG ATP ADP UV BMI".split()
)


def is_noise(token: str) -> bool:
    geometry = set(token) <= set("ABCDEFGH") and len(set(token)) == len(token) <= 4
    return not geometry and token not in ACRONYMS


BANGLA_LETTERS = re.compile(r"[অ-হড়-য়]")
SENTENCE_END = re.compile(r"[.?!।]\s*$")


def risks(text: str) -> list[str]:
    """Named reasons this OCR text cannot be trusted verbatim (empty when none apply)."""
    found = set()
    lines = [line for line in text.splitlines() if line.strip()]
    for line in lines:
        if BN_DIGIT.search(line) and LATIN_DIGIT.search(line):
            found.add("mixed_digit_scripts")
        if LOST_SUPERSCRIPT.search(line):
            found.add("lost_superscript")
        if LETTER_DIGITS.search(line):
            found.add("possible_exponent_or_subscript")
        if LOST_SUBSCRIPT.search(line):
            found.add("lost_subscript")
        if BANGLA_LETTERS.search(line) and any(map(is_noise, LATIN_CAPS.findall(line))):
            found.add("latin_noise_in_bangla")
        if DANDA_DIGITS.search(line):
            found.add("danda_between_digits")
        if EQUATION.search(line):
            found.add("equation_unreviewed")
    if sum(1 for line in lines if len(NUMBER.findall(line)) >= 2) >= 4:
        found.add("table_values")
    numbers_only = sum(1 for line in lines if NUMBER_LINE.match(line))
    if numbers_only >= 2 or (numbers_only and MATH_OPERATOR.search(text)):
        found.add("detached_numbers")
    labels = [
        line for line in lines if 1 <= len(line.split()) <= 3 and not SENTENCE_END.search(line)
    ]
    if len(labels) >= 6 and len(labels) >= len(lines) / 2:
        found.add("diagram_labels")
    return sorted(found)


def numeric_unreviewed(text: str) -> bool:
    lines = [line for line in text.splitlines() if line.strip()]
    with_operator = any(NUMBER.search(line) and MATH_OPERATOR.search(line) for line in lines)
    return with_operator or len(NUMBER.findall(text)) >= 3


def gate(
    token: str, page_confidence: float | None, ocr_lang: str, text: str, title: str = ""
) -> dict:
    """Quality flags for one chunk, and whether it may be verified evidence."""
    flags = risks(text)
    if token in BANGLA_DIGIT_BOOKS and LATIN_DIGIT.search(text):
        flags.append("latin_digit_in_bangla_digit_book")
    if category(title) in NUMERIC_SUBJECTS and numeric_unreviewed(text):
        flags.append("numeric_unreviewed")
    if page_confidence is None or page_confidence < LOW_CONFIDENCE:
        flags.append("low_confidence_page")
    if token in SOURCE_LIMITED:
        flags.append("source_limited")
    if "ara" in ocr_lang.split("+"):
        flags.append("arabic_ocr_partial")  # Tesseract misses much vowelled Arabic (audit)
    return {"quality_flags": flags, "verified_eligible": not flags}
