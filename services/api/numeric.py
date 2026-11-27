"""Numbers in generated answers: source facts versus derived results.

A claim's numbers are of two kinds:

- **Derived**: the result of arithmetic written in the claim ("8 × 5 = 40", "1/2 + 1/4 = 3/4",
  "2² + 3² = 13", "20% of 150 = 30"). The arithmetic is evaluated exactly (fractions); the
  inputs must come from the cited excerpts, the result need not appear anywhere.
- **Facts**: every other number. It must appear in a cited sentence that shares a content word
  with the claim ("365 days" in a sentence about the Earth, not just anywhere in the passage),
  and with the same unit when the claim gives one (365 days is not 365 hours).

Chemical formulas (H₂O, CO2, H2SO4) are whole tokens that must appear in the excerpts; their
digits are not numbers. Bangla and Latin digits, superscripts and subscripts are normalised
first. Only excerpts count as sources: a turn is re-verified on replay without the question.
"""

import ast
import re
import unicodedata
from dataclasses import dataclass, field
from fractions import Fraction

BN_DIGITS = str.maketrans("০১২৩৪৫৬৭৮৯", "0123456789")
SUPERSCRIPT = str.maketrans("⁰¹²³⁴⁵⁶⁷⁸⁹", "0123456789")
SUBSCRIPT = str.maketrans("₀₁₂₃₄₅₆₇₈₉", "0123456789")

FORMULA = re.compile(
    r"(?<![A-Za-z0-9])(?:[A-Z][a-z]?\d*){2,}(?![A-Za-z0-9])|(?<![A-Za-z0-9])[A-Z][a-z]?\d+(?![A-Za-z0-9])"
)
NUMBER = re.compile(r"(?<![\w.])\d+(?:\.\d+)?(?:/\d+)?")
EXPRESSION = re.compile(r"[\d.\s()+\-*/^%]+")
WORD = re.compile(r"[a-zঀ-৿]{3,}")
UNIT = re.compile(r"\s*%?\s*([a-zঀ-৿]+)")
STOP = set(
    "the and for with that this are was were has have from into its their there which what "
    "then than also each per of to so is it as at be by an or".split()
)


def normalize(text: str) -> str:
    text = unicodedata.normalize("NFC", text).translate(BN_DIGITS)
    text = re.sub(r"[⁰¹²³⁴⁵⁶⁷⁸⁹]+", lambda m: "^" + m.group().translate(SUPERSCRIPT), text)
    text = text.translate(SUBSCRIPT)
    for a, b in (("×", "*"), ("÷", "/"), ("−", "-"), ("–", "-"), ("—", "-"), ("·", "*")):
        text = text.replace(a, b)
    text = re.sub(r"(?<=\d),(?=\d{3}\b)", "", text)  # 1,000 -> 1000
    text = re.sub(r"(\d)\s*x\s*(?=\d)", r"\1*", text)  # "8 x 5" written with a letter x
    text = re.sub(r"%\s*of\s*", "%*", text)  # "20% of 150"
    text = re.sub(r"(\d+(?:\.\d+)?)\s*এর\s*(\d+(?:\.\d+)?)\s*%", r"\2%*\1", text)
    # A numerical equality may be written as prose instead of '=' in either language.
    text = re.sub(r"(?<=[\d%)])\s+(?:is|equals|হলো|হয়|সমান)\s+(?=[\d(])", " = ", text)
    return text


def formulas(text: str) -> set[str]:
    return {f for f in FORMULA.findall(text) if re.search(r"\d", f) or len(f) >= 3}


def evaluate(expression: str) -> Fraction | None:
    """Exact value of plain arithmetic (+ - * / ^ % and brackets), or None if it is not that."""
    expr = expression.strip()
    if not expr or not EXPRESSION.fullmatch(expr) or not re.search(r"\d", expr):
        return None
    expr = re.sub(r"(\d+(?:\.\d+)?)\s*%", r"(\1/100)", expr).replace("^", "**")
    try:
        tree = ast.parse(expr, mode="eval")
    except SyntaxError:
        return None

    def value(node) -> Fraction:
        if isinstance(node, ast.Expression):
            return value(node.body)
        if isinstance(node, ast.Constant) and isinstance(node.value, (int, float)):
            return Fraction(str(node.value))
        if isinstance(node, ast.UnaryOp) and isinstance(node.op, (ast.USub, ast.UAdd)):
            v = value(node.operand)
            return -v if isinstance(node.op, ast.USub) else v
        if isinstance(node, ast.BinOp):
            a, b = value(node.left), value(node.right)
            if isinstance(node.op, ast.Add):
                return a + b
            if isinstance(node.op, ast.Sub):
                return a - b
            if isinstance(node.op, ast.Mult):
                return a * b
            if isinstance(node.op, ast.Div):
                return a / b
            if isinstance(node.op, ast.Pow) and b.denominator == 1 and 0 <= b <= 12:
                return a ** int(b)
        raise ValueError("not plain arithmetic")

    try:
        return value(tree)
    except (ValueError, ZeroDivisionError):
        return None


def close(a: Fraction, b: Fraction, written: str) -> bool:
    """Equal, allowing the rounding a written decimal implies ("283.4" ~ 700/2.47)."""
    if a == b:
        return True
    m = re.fullmatch(r"\s*\d+\.(\d+)\s*", written)
    if not m:  # only a written decimal ("283.4") implies rounding; "4/5." does not
        return False
    return abs(a - b) <= Fraction(1, 2 * 10 ** len(m.group(1)))


def numbers(text: str) -> list[str]:
    return NUMBER.findall(text)


def canonical(number: str) -> Fraction:
    return Fraction(number)


def unit_after(text: str, end: int) -> str | None:
    m = UNIT.match(text, end)
    if not m:
        return None
    unit = m.group(1).lower()
    return None if unit in STOP else re.sub(r"(?<=[a-z]{3})s$", "", unit.replace("meter", "metre"))


@dataclass
class NumberCheck:
    ok: bool
    reason: str | None = None
    derived: list[str] = field(default_factory=list)
    facts: list[str] = field(default_factory=list)


def check(claim: str, quotes: list[str]) -> NumberCheck:
    """Whether every number and formula in a claim is computed correctly or attested."""
    raw_claim = normalize(claim)
    sources = [normalize(q) for q in quotes]
    claim_formulas = formulas(raw_claim)
    source_formulas = set().union(*(formulas(s) for s in sources)) if sources else set()
    missing = {f for f in claim_formulas if f not in source_formulas and re.search(r"\d", f)}
    if missing:
        return NumberCheck(False, f"formula not in excerpts: {sorted(missing)[0]}")
    text = FORMULA.sub(" ", raw_claim)
    source_text = [FORMULA.sub(" ", s) for s in sources]
    attested = {canonical(n) for s in source_text for n in numbers(s)}

    derived, used = [], set()
    # Arithmetic chains: "a = b = c", each side plain arithmetic.
    for chain in re.finditer(r"[\d.\s()+\-*/^%]+(?:=[\d.\s()+\-*/^%]+)+", text):
        # A sentence's closing full stop is not a decimal point: "= 4/5." means 4/5.
        parts = [p.strip().rstrip(".").strip() for p in chain.group().split("=")]
        values = [evaluate(p) for p in parts]
        if any(v is None for v in values):
            continue
        for index, (left, right, written) in enumerate(zip(values, values[1:], parts[1:])):
            # A worked percentage formula writes its converted number with a % label:
            # "3/12 * 100 = 25%". Only the explicit ratio-to-percent conversion gets this
            # convention; "20% of 150 = 30%" must still fail.
            if (
                re.fullmatch(r"\d+(?:\.\d+)?%", written)
                and "/" in parts[index]
                and re.search(r"\*\s*100\b", parts[index])
            ):
                right = evaluate(written[:-1])
            if not close(left, right, written.strip()):
                return NumberCheck(False, f"arithmetic does not hold: {chain.group().strip()}")
        inputs = numbers(re.sub(r"\^\s*\d+", "", parts[0]))  # an exponent is the operation
        if not all(canonical(n) in attested for n in inputs):
            return NumberCheck(False, f"input not in excerpts: {chain.group().strip()}")
        derived += [n for p in parts[1:] for n in numbers(p)]
        used.add((chain.start(), chain.end()))

    facts = []
    words = set(WORD.findall(text.lower())) - STOP
    sentences = [s for src in source_text for s in re.split(r"(?<=[.!?।])\s+", src)]
    for m in NUMBER.finditer(text):
        if any(a <= m.start() < b for a, b in used):
            continue
        n, unit = canonical(m.group()), unit_after(text, m.end())
        homes = [
            s
            for s in sentences
            if any(
                canonical(x.group()) == n
                and (unit is None or unit_after(s, x.end()) in (None, unit))
                for x in NUMBER.finditer(s)
            )
        ]
        on_topic = [s for s in homes if words & (set(WORD.findall(s.lower())) - STOP)]
        if not on_topic:
            return NumberCheck(False, f"number not attested in context: {m.group()}")
        facts.append(m.group())
    return NumberCheck(True, None, derived, facts)
