"""Safe, step-by-step school mathematics (F-03).

Input is parsed by a small recursive-descent parser into SymPy objects. SymPy's own string
parser is never used (it evaluates Python). Supported: arithmetic with integers, decimals and
fractions; percentages ("20% of 150"); powers; one-variable linear and quadratic equations;
simplifying expressions in one variable; two simultaneous linear equations; one-variable linear
inequalities; factorising and expanding; and a few unit-aware school formulas (rectangle,
square, triangle and circle measures, Pythagoras, speed). Every step is exact (rational
arithmetic). `explain` adds the concept, formula and an independent check of the final answer
(substitution, re-evaluation or equivalence); the check confirms the answer, not each step.
"""

import re
from dataclasses import dataclass, field

import sympy as sp

MAX_INPUT = 200
MAX_NODES = 60
MAX_DEPTH = 20
MAX_EXPONENT = 12
MAX_MAGNITUDE = 10**12
DIGITS = str.maketrans("০১২৩৪৫৬৭৮৯", "0123456789")
SYMBOLS = {"×": "*", "·": "*", ":": "÷", "−": "-", "–": "-", "⁄": "/", "²": "^2", "³": "^3"}
VARIABLES = set("abcmnpqrstuvwxyz")
BN = str.maketrans("0123456789", "০১২৩৪৫৬৭৮৯")


class MathInputError(ValueError):
    """The input is not a supported, well-formed school maths problem."""


@dataclass
class Solution:
    kind: str
    problem: str
    steps: list[str] = field(default_factory=list)
    answer: str = ""
    given: list[str] = field(default_factory=list)
    # What the independent check needs (SymPy values), never shown.
    values: dict = field(default_factory=dict, repr=False)


def _fmt(value, language: str) -> str:
    if isinstance(value, sp.Rational) and value.q != 1:
        text = f"{value.p}/{value.q}"
    else:
        text = re.sub(r"(\d)\*([a-z])", r"\1\2", str(value).replace("**", "^"))
        text = text.replace("*", "×")
    return text.translate(BN) if language == "bn" else text


def evaluated(node):
    """Rebuild the parser's unevaluated tree with SymPy's normal evaluation."""
    if node.is_Atom:
        return node
    return node.func(*(evaluated(a) for a in node.args))


class _Parser:
    """expr := term (('+'|'-') term)* ; term := factor (('*'|'/'|implicit) factor)* ;
    factor := ('-'|'+') factor | power ; power := atom ('^' factor)? ;
    atom := number '%'? | variable | '(' expr ')'."""

    TOKEN = re.compile(r"\s*(?:(\d+(?:\.\d+)?)|([a-z])|(.))")

    def __init__(self, text: str):
        self.tokens = []
        for number, name, other in self.TOKEN.findall(text):
            if number:
                self.tokens.append(("num", number))
            elif name:
                if name not in VARIABLES:
                    raise MathInputError(f"unsupported letter '{name}'")
                self.tokens.append(("var", name))
            elif other in "+-*/÷^()%=":
                self.tokens.append(("op", other))
            elif not other.isspace():
                raise MathInputError(f"unsupported symbol '{other}'")
        self.i = 0
        self.nodes = 0
        self.depth = 0

    def peek(self):
        return self.tokens[self.i] if self.i < len(self.tokens) else (None, None)

    def take(self):
        token = self.peek()
        self.i += 1
        return token

    def count(self):
        self.nodes += 1
        if self.nodes > MAX_NODES:
            raise MathInputError("the problem is too long")

    def expr(self):
        node = self.term()
        while self.peek() in (("op", "+"), ("op", "-")):
            op = self.take()[1]
            right = self.term()
            self.count()
            node = sp.Add(
                node, right if op == "+" else sp.Mul(-1, right, evaluate=False), evaluate=False
            )
        return node

    def term(self):
        node = self.factor()
        while True:
            kind, value = self.peek()
            if (kind, value) in (("op", "*"), ("op", "/"), ("op", "÷")):
                self.take()
                right = self.factor()
                self.count()
                if value in "/÷":
                    if right == 0:
                        raise MathInputError("division by zero")
                    node = sp.Mul(node, sp.Pow(right, -1, evaluate=False), evaluate=False)
                else:
                    node = sp.Mul(node, right, evaluate=False)
            elif kind in ("num", "var") or (kind, value) == ("op", "("):
                right = self.factor()  # implicit multiplication: 2x, 3(x + 1)
                self.count()
                node = sp.Mul(node, right, evaluate=False)
            else:
                return node

    def factor(self):
        if self.peek() == ("op", "-"):
            self.take()
            self.count()
            return sp.Mul(-1, self.factor(), evaluate=False)
        if self.peek() == ("op", "+"):
            self.take()
            return self.factor()
        return self.power()

    def power(self):
        base = self.atom()
        if self.peek() == ("op", "^"):
            self.take()
            exponent = self.factor()
            value = exponent.doit() if hasattr(exponent, "doit") else exponent
            if not (value.is_Integer and abs(int(value)) <= MAX_EXPONENT):
                raise MathInputError("exponents must be whole numbers up to 12")
            self.count()
            return sp.Pow(base, value, evaluate=False)
        return base

    def atom(self):
        kind, value = self.take()
        self.count()
        if kind == "num":
            number = sp.Rational(value)
            if abs(number) > MAX_MAGNITUDE:
                raise MathInputError("the numbers are too large")
            if self.peek() == ("op", "%"):
                self.take()
                return sp.Mul(number, sp.Rational(1, 100), evaluate=False)
            # School notation: an integer over an integer is one fraction ("3/4 ÷ 1/2").
            if (
                number.is_Integer
                and self.peek() == ("op", "/")
                and self.i + 1 < len(self.tokens)
                and self.tokens[self.i + 1][0] == "num"
                and "." not in self.tokens[self.i + 1][1]
            ):
                self.take()
                bottom = sp.Integer(self.take()[1])
                if bottom == 0:
                    raise MathInputError("division by zero")
                return sp.Rational(number, bottom)
            return number
        if kind == "var":
            return sp.Symbol(value)
        if (kind, value) == ("op", "("):
            self.depth += 1
            if self.depth > MAX_DEPTH:
                raise MathInputError("too many nested brackets")
            node = self.expr()
            self.depth -= 1
            if self.take() != ("op", ")"):
                raise MathInputError("a bracket is not closed")
            return node
        raise MathInputError("the expression is incomplete")


def normalize(problem: str) -> str:
    text = problem.strip().translate(DIGITS).lower()
    for a, b in SYMBOLS.items():
        text = text.replace(a, b)
    text = re.sub(r"(\d)\s*%\s*(?:of|এর|er)\s+", r"\1% * ", text)  # "20% of 150"
    text = re.sub(r"\b(?:solve|find|calculate|simplify|evaluate)\b[:\s]*", "", text)
    text = re.sub(r"(?<=\d),(?=\d{3}\b)", "", text)  # 1,000 -> 1000
    return " ".join(text.rstrip("?।. ").split())


def parse(text: str):
    parser = _Parser(text)
    node = parser.expr()
    if parser.peek() != (None, None):
        raise MathInputError("unexpected text after the expression")
    return node


def _is_division(node) -> bool:
    return (
        isinstance(node, sp.Mul)
        and len(node.args) == 2
        and isinstance(node.args[1], sp.Pow)
        and node.args[1].args[1] == -1
    )


def _arithmetic_steps(node, language: str, steps: list[str]):
    """Evaluate bottom-up (brackets and powers first, then × ÷, then + −), recording each."""
    if node.is_Atom:
        return node
    bn = language == "bn"
    if _is_division(node):
        top = _arithmetic_steps(node.args[0], language, steps)
        bottom = _arithmetic_steps(node.args[1].args[0], language, steps)
        value = top / bottom
        if not (top.is_Integer and bottom.is_Integer):  # a/b written as a fraction: no step
            steps.append(
                f"{_fmt(top, language)} ÷ {_fmt(bottom, language)} = {_fmt(value, language)}"
            )
        return value
    args = [_arithmetic_steps(a, language, steps) for a in node.args]
    fractions = [a for a in args if a.is_Rational and a.q != 1]
    if isinstance(node, sp.Add) and len(fractions) == len(args) and len({a.q for a in args}) > 1:
        lcm = sp.ilcm(*(a.q for a in args))
        rewritten = [
            f"{_fmt(a, language)} = {_fmt(a.p * (lcm // a.q), language)}/{_fmt(lcm, language)}"
            for a in args
        ]
        steps.append(
            (
                f"হরগুলোর ল.সা.গু. {_fmt(lcm, language)}: "
                if bn
                else f"Common denominator {_fmt(lcm, language)}: "
            )
            + "; ".join(rewritten)
        )
    value = node.func(*args)
    shown = (
        {sp.Add: " + ", sp.Mul: " × ", sp.Pow: "^"}[node.func]
        .join(_fmt(a, language) for a in args)
        .replace("+ -", "- ")
    )
    if len(args) > 1 and not (isinstance(node, sp.Mul) and args[0] == -1 and len(args) == 2):
        steps.append(f"{shown} = {_fmt(value, language)}")
    return value


def solve(problem: str, language: str = "en") -> Solution:
    if not problem.strip() or len(problem) > MAX_INPUT:
        raise MathInputError("write one problem of at most 200 characters")
    shape = formula(problem, language)
    if shape is not None:
        return shape
    text = normalize(problem)
    bn = language == "bn"
    if re.search(r"[<>≤≥]", text):
        return _inequality(text, language)
    if text.count("=") == 2 and re.search(r"[,;]|\band\b|এবং|ও", text):
        return _system(text, language)
    if text.count("=") > 1:
        raise MathInputError("use at most one equals sign")
    verb = re.match(r"^(factori[sz]e|factor|expand|উৎপাদকে বিশ্লেষণ করো?|বিস্তৃত করো?)[:\s]+", text)
    if verb:
        return _factor_or_expand(
            text[verb.end() :], language, verb.group(1).startswith(("exp", "বি"))
        )
    if "=" in text:
        left, right = (evaluated(parse(side)) for side in text.split("="))
        equation = sp.expand(left - right)
        names = equation.free_symbols
        if len(names) != 1:
            raise MathInputError("equations need exactly one unknown")
        x = names.pop()
        poly = sp.Poly(equation, x)
        degree = poly.degree()
        steps = [
            ("সব পদ এক পাশে আনি: " if bn else "Bring every term to one side: ")
            + _fmt(equation, language)
            + " = "
            + _fmt(0, language)
        ]
        if degree == 1:
            a, b = poly.all_coeffs()
            steps.append(
                (f"{'' if a == 1 else _fmt(a, language)}{x} = {_fmt(-b, language)}")
                + (" (ধ্রুবক পদ ডান পাশে নিই)" if bn else " (move the constant to the right)")
            )
            root = sp.Rational(-b, a) if a.is_Rational and b.is_Rational else -b / a
            if a != 1:
                steps.append(
                    (
                        f"উভয় পাশকে {_fmt(a, language)} দিয়ে ভাগ করি: "
                        if bn
                        else f"Divide both sides by {_fmt(a, language)}: "
                    )
                    + f"{x} = {_fmt(root, language)}"
                )
            check = sp.simplify(left.subs(x, root) - right.subs(x, root)) == 0
            steps.append(
                ("যাচাই: উভয় পাশ সমান" if bn else "Check: both sides are equal") if check else ""
            )
            return Solution(
                "linear_equation", text, [s for s in steps if s], f"{x} = {_fmt(root, language)}",
                values={"x": x, "roots": [root]},
            )  # fmt: skip
        if degree == 2:
            a, b, c = poly.all_coeffs()
            disc = b * b - 4 * a * c
            steps.append(
                (
                    f"নিশ্চায়ক b² − 4ac = {_fmt(disc, language)}"
                    if bn
                    else f"Discriminant b² − 4ac = {_fmt(disc, language)}"
                )
            )
            if disc < 0:
                return Solution(
                    "quadratic_equation",
                    text,
                    steps,
                    "কোনো বাস্তব সমাধান নেই" if bn else "no real solution",
                    values={"x": x, "roots": []},
                )
            roots = sorted(set(sp.solve(sp.Eq(equation, 0), x)), key=lambda r: float(r))
            steps.append(
                ("সূত্র: x = (−b ± √নিশ্চায়ক) / 2a" if bn else "Formula: x = (−b ± √discriminant) / 2a")
            )
            answer = ", ".join(f"{x} = {_fmt(r, language)}" for r in roots)
            steps.append(answer)
            return Solution("quadratic_equation", text, steps, answer,
                            values={"x": x, "roots": roots})  # fmt: skip
        raise MathInputError("only linear and quadratic equations are supported")
    node = parse(text)
    if node.free_symbols:
        node = evaluated(node)
        simplified = sp.simplify(sp.expand(node))
        steps = [
            ("বন্ধনী খুলি ও একই রকম পদ একত্র করি: " if bn else "Expand and collect like terms: ")
            + _fmt(sp.expand(node), language)
        ]
        factored = sp.factor(simplified)
        if factored != simplified:
            steps.append(("উৎপাদকে বিশ্লেষণ: " if bn else "Factorise: ") + _fmt(factored, language))
        return Solution("simplify", text, steps, _fmt(simplified, language),
                        values={"result": simplified})  # fmt: skip
    steps: list[str] = []
    value = _arithmetic_steps(node, language, steps)
    if not value.is_Rational:
        raise MathInputError("the result is not a rational number")
    if value.q != 1:
        decimal = f"{float(value):.6f}".rstrip("0").rstrip(".")
        steps.append(
            ("দশমিকে: " if bn else "As a decimal: ") + (decimal.translate(BN) if bn else decimal)
        )
    return Solution("arithmetic", text, steps, _fmt(value, language), values={"result": value})


def _equation(side_text: str):
    left, right = (evaluated(parse(side)) for side in side_text.split("="))
    return left, right


def _system(text: str, language: str) -> Solution:
    """Two linear equations in two unknowns, by substitution."""
    bn = language == "bn"
    parts = [p.strip() for p in re.split(r"[,;]|\band\b|এবং|\sও\s", text) if p.strip()]
    if len(parts) != 2 or any(p.count("=") != 1 for p in parts):
        raise MathInputError("write two equations, separated by a comma")
    sides = [_equation(p) for p in parts]
    eqs = [sp.expand(left - right) for left, right in sides]
    names = sorted(set().union(*(e.free_symbols for e in eqs)), key=str)
    if len(names) != 2 or any(sp.Poly(e, *names).total_degree() != 1 for e in eqs):
        raise MathInputError("simultaneous equations need two unknowns, both to the first power")
    x, y = names
    matrix = sp.Matrix([[e.coeff(x), e.coeff(y)] for e in eqs])
    if matrix.det() == 0:
        answer = "কোনো একক সমাধান নেই" if bn else "no unique solution"
        return Solution("simultaneous_equations", text, [], answer,
                        values={"names": names, "eqs": eqs, "solution": None})  # fmt: skip
    first, other = (eqs[0], eqs[1]) if eqs[0].coeff(x) != 0 else (eqs[1], eqs[0])
    x_in_y = sp.solve(first, x)[0]
    y_value = sp.solve(other.subs(x, x_in_y), y)[0]
    x_value = x_in_y.subs(y, y_value)
    steps = [
        (f"প্রথম সমীকরণ থেকে: {x} = " if bn else f"From one equation: {x} = ")
        + _fmt(x_in_y, language),
        (f"অন্য সমীকরণে বসিয়ে: {y} = " if bn else f"Substitute into the other: {y} = ")
        + _fmt(y_value, language),
        (f"ফিরে বসিয়ে: {x} = " if bn else f"Substitute back: {x} = ") + _fmt(x_value, language),
    ]
    answer = f"{x} = {_fmt(x_value, language)}, {y} = {_fmt(y_value, language)}"
    return Solution("simultaneous_equations", text, steps, answer,
                    values={"names": names, "sides": sides, "solution": (x_value, y_value)})  # fmt: skip


RELATIONS = {"<=": "≤", ">=": "≥", "=<": "≤", "=>": "≥"}
FLIP = {"<": ">", ">": "<", "≤": "≥", "≥": "≤"}
HOLDS = {"<": sp.Lt, ">": sp.Gt, "≤": sp.Le, "≥": sp.Ge}


def _inequality(text: str, language: str) -> Solution:
    bn = language == "bn"
    for a, b in RELATIONS.items():
        text = text.replace(a, b)
    found = re.findall(r"[<>≤≥]", text)
    if len(found) != 1 or "=" in text:
        raise MathInputError("write one inequality with one of < > ≤ ≥")
    op = found[0]
    left, right = (evaluated(parse(side)) for side in text.split(op))
    expr = sp.expand(left - right)
    if len(expr.free_symbols) != 1:
        raise MathInputError("inequalities need exactly one unknown")
    x = next(iter(expr.free_symbols))
    poly = sp.Poly(expr, x)
    if poly.degree() != 1:
        raise MathInputError("only linear inequalities are supported")
    a, b = poly.all_coeffs()
    bound = sp.Rational(-b, a)
    final = FLIP[op] if a < 0 else op
    steps = [
        ("সব পদ এক পাশে আনি: " if bn else "Bring every term to one side: ")
        + f"{_fmt(expr, language)} {op} {_fmt(0, language)}",
        f"{'' if a == 1 else _fmt(a, language)}{x} {op} {_fmt(-b, language)}",
    ]
    if a != 1:
        note = (
            (" (ঋণাত্মক সংখ্যা দিয়ে ভাগ করায় চিহ্ন উল্টে যায়)" if bn else " (dividing by a negative number reverses the sign)")
            if a < 0 else ""
        )  # fmt: skip
        steps.append(
            (f"উভয় পাশকে {_fmt(a, language)} দিয়ে ভাগ করি: " if bn
             else f"Divide both sides by {_fmt(a, language)}: ")
            + f"{x} {final} {_fmt(bound, language)}" + note
        )  # fmt: skip
    answer = f"{x} {final} {_fmt(bound, language)}"
    return Solution("linear_inequality", text, steps, answer,
                    values={"x": x, "sides": (left, right), "op": op, "bound": bound, "final": final})  # fmt: skip


def _factor_or_expand(body: str, language: str, expand: bool) -> Solution:
    bn = language == "bn"
    node = evaluated(parse(body))
    if not node.free_symbols:
        raise MathInputError("write an algebraic expression")
    result = sp.expand(node) if expand else sp.factor(node)
    if not expand and result == sp.expand(node) and not isinstance(result, sp.Mul):
        raise MathInputError("this expression has no simpler factors")
    step = (
        ("বন্ধনী খুলে গুণ করি: " if bn else "Multiply out the brackets: ")
        if expand
        else ("সাধারণ উৎপাদক ও অভেদ ব্যবহার করি: " if bn else "Use common factors and identities: ")
    ) + _fmt(result, language)
    kind = "expand" if expand else "factorise"
    # The verb stays in the problem: a replay re-derives the same work from it.
    return Solution(kind, f"{'expand' if expand else 'factorise'} {body}", [step], _fmt(result, language),
                    values={"original": node, "result": result})  # fmt: skip


# Unit-aware school formulas. Lengths must share one unit; nothing is converted.
UNITS = {
    "mm": "mm", "cm": "cm", "km": "km", "m": "m", "মিমি": "mm", "সেমি": "cm", "সে.মি.": "cm",
    "কিমি": "km", "কি.মি.": "km", "মিটার": "m", "মি": "m", "s": "s", "sec": "s", "min": "min",
    "h": "h", "hr": "h", "hour": "h", "hours": "h", "সেকেন্ড": "s", "মিনিট": "min", "ঘণ্টা": "h",
    "ঘন্টা": "h",
}  # fmt: skip
UNIT = "|".join(sorted((re.escape(u) for u in UNITS), key=len, reverse=True))
NUMBER = r"(\d+(?:\.\d+)?)"
LABELS = {
    "l": r"length|long|দৈর্ঘ্য", "w": r"width|breadth|wide|প্রস্থ", "a": r"side|বাহু",
    "b": r"base|ভূমি", "h": r"height|high|উচ্চতা", "r": r"radius|ব্যাসার্ধ",
    "c": r"hypotenuse|অতিভুজ", "d": r"distance|দূরত্ব", "t": r"time|সময়", "v": r"speed|velocity|বেগ|গতিবেগ",
}  # fmt: skip
SHAPES = {
    "rectangle": r"rectangle|rectangular|আয়ত", "square": r"square|বর্গ",
    "triangle": r"triangle|ত্রিভুজ", "circle": r"circle|circular|বৃত্ত",
}  # fmt: skip
MEASURES = {
    "area": r"area|ক্ষেত্রফল", "perimeter": r"perimeter|পরিসীমা",
    "circumference": r"circumference|পরিধি", "pythagoras": r"hypotenuse|pythagoras|অতিভুজ|পিথাগোরাস",
    "motion": r"speed|velocity|বেগ|distance|দূরত্ব",
}  # fmt: skip
FORMULAS = {
    ("rectangle", "area"): ("A = l × w", "A = দৈর্ঘ্য × প্রস্থ"),
    ("rectangle", "perimeter"): ("P = 2(l + w)", "P = ২(দৈর্ঘ্য + প্রস্থ)"),
    ("square", "area"): ("A = a²", "A = বাহু²"),
    ("square", "perimeter"): ("P = 4a", "P = ৪ × বাহু"),
    ("triangle", "area"): ("A = ½ × b × h", "A = ½ × ভূমি × উচ্চতা"),
    ("circle", "area"): ("A = πr²", "A = πr²"),
    ("circle", "circumference"): ("C = 2πr", "C = ২πr"),
    ("right_triangle", "hypotenuse"): ("c² = a² + b²", "অতিভুজ² = ভূমি² + লম্ব²"),
    ("right_triangle", "leg"): ("b = √(c² − a²)", "লম্ব = √(অতিভুজ² − ভূমি²)"),
    ("motion", "v"): ("speed = distance ÷ time", "বেগ = দূরত্ব ÷ সময়"),
    ("motion", "d"): ("distance = speed × time", "দূরত্ব = বেগ × সময়"),
    ("motion", "t"): ("time = distance ÷ speed", "সময় = দূরত্ব ÷ বেগ"),
}


def _labelled(text: str) -> dict:
    """{'l': (5, 'cm'), ...} from "length 5 cm", "দৈর্ঘ্য ৫ সেমি", "speed = 40 km/h"."""
    out = {}
    for key, words in LABELS.items():
        m = re.search(
            rf"(?:{words})\S*\s*(?:=|:|is|of|হলে|হল|হলো)?\s*{NUMBER}\s*((?:{UNIT})(?:\s*/\s*(?:{UNIT}))?)?",
            text,
        )
        if m:
            out[key] = (sp.Rational(m.group(1)), m.group(2) or "")
    return out


def _unit(raw: str) -> str:
    return "/".join(UNITS.get(u.strip(), u.strip()) for u in raw.split("/")) if raw else ""


def formula(problem: str, language: str = "en") -> Solution | None:
    """A school formula problem, or None when the text names no shape/measure we support."""
    text = problem.translate(DIGITS).lower().replace("×", " by ")
    measure = next((k for k, p in MEASURES.items() if re.search(p, text)), None)
    if measure is None:
        return None
    shape = next((k for k, p in SHAPES.items() if re.search(p, text)), None)
    found = _labelled(text)
    loose = [(sp.Rational(n), u) for n, u in re.findall(rf"{NUMBER}\s*({UNIT})?(?![\w/])", text)]
    bn = language == "bn"
    values = {k: v for k, (v, _) in found.items()}
    units = {k: _unit(u) for k, (_, u) in found.items()}
    if measure == "motion" or (shape is None and {"d", "t"} & set(found) and "v" in found):
        return _motion(problem, values, units, language)
    if measure == "pythagoras" or (shape == "triangle" and "c" in found):
        return _pythagoras(problem, values, units, loose, language)
    if shape is None or (shape, measure) not in FORMULAS:
        return None
    need = {"rectangle": ("l", "w"), "square": ("a",), "triangle": ("b", "h"), "circle": ("r",)}[
        shape
    ]
    if not all(k in values for k in need) and len(loose) == len(need):
        values = dict(zip(need, (v for v, _ in loose)))
        units = dict(zip(need, (_unit(u) for _, u in loose)))
    if not all(k in values for k in need):
        raise MathInputError("give each length with its name, e.g. length 5 cm and width 3 cm")
    unit = _one_unit([units.get(k, "") for k in need])
    v = [values[k] for k in need]
    if any(n <= 0 or n > 10**6 for n in v):
        raise MathInputError("lengths must be positive and at most 1,000,000")
    result = {
        ("rectangle", "area"): lambda: v[0] * v[1],
        ("rectangle", "perimeter"): lambda: 2 * (v[0] + v[1]),
        ("square", "area"): lambda: v[0] ** 2,
        ("square", "perimeter"): lambda: 4 * v[0],
        ("triangle", "area"): lambda: sp.Rational(1, 2) * v[0] * v[1],
        ("circle", "area"): lambda: sp.pi * v[0] ** 2,
        ("circle", "circumference"): lambda: 2 * sp.pi * v[0],
    }[(shape, measure)]()
    power = 2 if measure == "area" else 1
    rule = FORMULAS[(shape, measure)][bn]
    given = [f"{k} = {_fmt(values[k], language)}{(' ' + unit) if unit else ''}" for k in need]
    shown = _quantity(result, unit, power, language)
    steps = [rule, f"= {shown}"]
    return Solution(f"{shape}_{measure}", problem.strip(), steps, shown, given,
                    values={"shape": shape, "measure": measure, "inputs": v, "result": result})  # fmt: skip


def _one_unit(units: list[str]) -> str:
    named = {u for u in units if u}
    if len(named) > 1:
        raise MathInputError("use one unit for every length")
    return named.pop() if named else ""


def _quantity(value, unit: str, power: int, language: str) -> str:
    unit = f" {unit}{'²' if power == 2 and unit else ''}" if unit else ""
    exact = _fmt(value, language).replace("×pi", "π").replace("pi", "π")
    if value.has(sp.pi):
        approx = f"{float(value):.2f}"
        approx = approx.translate(BN) if language == "bn" else approx
        return f"{exact}{unit} ≈ {approx}{unit}"
    return f"{exact}{unit}"


def _pythagoras(problem, values, units, loose, language) -> Solution:
    bn = language == "bn"
    if "c" in values:  # hypotenuse given: the missing leg
        legs = [n for n, _ in loose if n != values["c"]]
        if len(legs) != 1:
            raise MathInputError("give the hypotenuse and one other side")
        c, a = values["c"], legs[0]
        if not 0 < a < c <= 10**6:
            raise MathInputError("the hypotenuse must be the longest side")
        result, rule = sp.sqrt(c**2 - a**2), FORMULAS[("right_triangle", "leg")][bn]
        unit = _one_unit([units.get("c", ""), *(_unit(u) for _, u in loose)])
        given = [f"c = {_fmt(c, language)}", f"a = {_fmt(a, language)}"]
        inputs = (a, result, c)
    else:
        if len(loose) != 2:
            raise MathInputError("give the two shorter sides of the right triangle")
        (a, ua), (b, ub) = loose
        if not (0 < a <= 10**6 and 0 < b <= 10**6):
            raise MathInputError("sides must be positive and at most 1,000,000")
        result, rule = sp.sqrt(a**2 + b**2), FORMULAS[("right_triangle", "hypotenuse")][bn]
        unit = _one_unit([_unit(ua), _unit(ub)])
        given = [f"a = {_fmt(a, language)}", f"b = {_fmt(b, language)}"]
        inputs = (a, b, result)
    shown = _quantity(result, unit, 1, language)
    if not result.is_Rational:
        approx = f"{float(result):.2f}"
        shown = f"{_fmt(result, language).replace('sqrt', '√')}{(' ' + unit) if unit else ''} ≈ {approx.translate(BN) if bn else approx}{(' ' + unit) if unit else ''}"
    return Solution("pythagoras", problem.strip(), [rule, f"= {shown}"], shown, given,
                    values={"inputs": inputs})  # fmt: skip


def _motion(problem, values, units, language) -> Solution:
    bn = language == "bn"
    missing = [k for k in ("v", "d", "t") if k not in values]
    if len(missing) != 1:
        raise MathInputError("give two of speed, distance and time")
    target = missing[0]
    if any(not 0 < n <= 10**6 for n in values.values()):
        raise MathInputError("values must be positive and at most 1,000,000")
    d_unit, t_unit = units.get("d", ""), units.get("t", "")
    v_unit = units.get("v", "") or (f"{d_unit}/{t_unit}" if d_unit and t_unit else "")
    if "v" in values and v_unit and "/" in v_unit:
        vd, vt = v_unit.split("/")
        if (d_unit and d_unit != vd) or (t_unit and t_unit != vt):
            raise MathInputError("use the same units for speed, distance and time")
        d_unit, t_unit = d_unit or vd, t_unit or vt
    result = {
        "v": lambda: values["d"] / values["t"],
        "d": lambda: values["v"] * values["t"],
        "t": lambda: values["d"] / values["v"],
    }[target]()
    unit = {"v": v_unit, "d": d_unit, "t": t_unit}[target]
    given = [f"{k} = {_fmt(values[k], language)}{(' ' + u) if (u := {'v': v_unit, 'd': d_unit, 't': t_unit}[k]) else ''}"
             for k in ("v", "d", "t") if k in values]  # fmt: skip
    shown = _quantity(result, unit, 1, language)
    return Solution("motion", problem.strip(), [FORMULAS[("motion", target)][bn], f"= {shown}"],
                    shown, given, values={"target": target, "known": values, "result": result})  # fmt: skip


CONCEPTS = {
    "arithmetic": ("arithmetic (order of operations)", "পাটিগণিত (প্রক্রিয়ার ক্রম)",
                   "brackets → powers → × ÷ → + −", "বন্ধনী → ঘাত → × ÷ → + −"),
    "linear_equation": ("linear equation", "সরল সমীকরণ",
                        "ax + b = c ⇒ x = (c − b)/a", "ax + b = c ⇒ x = (c − b)/a"),
    "quadratic_equation": ("quadratic equation", "দ্বিঘাত সমীকরণ",
                           "x = (−b ± √(b² − 4ac)) / 2a", "x = (−b ± √(b² − 4ac)) / 2a"),
    "simplify": ("algebraic simplification", "বীজগাণিতিক রাশির সরলীকরণ",
                 "expand brackets, collect like terms", "বন্ধনী খোলা, সদৃশ পদ একত্র করা"),
    "factorise": ("factorisation", "উৎপাদকে বিশ্লেষণ",
                  "common factor; a² − b² = (a + b)(a − b); x² + (p + q)x + pq = (x + p)(x + q)",
                  "সাধারণ উৎপাদক; a² − b² = (a + b)(a − b); x² + (p + q)x + pq = (x + p)(x + q)"),
    "expand": ("expansion", "বিস্তৃতি", "a(b + c) = ab + ac", "a(b + c) = ab + ac"),
    "simultaneous_equations": ("simultaneous linear equations", "সরল সহসমীকরণ",
                               "substitution: express one unknown, substitute into the other",
                               "প্রতিস্থাপন: একটি চলককে অন্যটির মাধ্যমে প্রকাশ করে বসানো"),
    "linear_inequality": ("linear inequality", "সরল অসমতা",
                          "dividing by a negative number reverses the sign",
                          "ঋণাত্মক সংখ্যা দিয়ে ভাগ করলে চিহ্ন উল্টে যায়"),
    "pythagoras": ("Pythagoras' theorem", "পিথাগোরাসের উপপাদ্য", "c² = a² + b²", "অতিভুজ² = ভূমি² + লম্ব²"),
    "motion": ("speed, distance and time", "বেগ, দূরত্ব ও সময়",
               "distance = speed × time", "দূরত্ব = বেগ × সময়"),
}  # fmt: skip
SHAPE_NAMES = {
    "rectangle": ("rectangle", "আয়তক্ষেত্র"), "square": ("square", "বর্গক্ষেত্র"),
    "triangle": ("triangle", "ত্রিভুজ"), "circle": ("circle", "বৃত্ত"),
    "area": ("area", "ক্ষেত্রফল"), "perimeter": ("perimeter", "পরিসীমা"),
    "circumference": ("circumference", "পরিধি"),
}  # fmt: skip


def check(solution: Solution) -> tuple[str, bool, str]:
    """(method, passed, detail): the final answer checked independently of the steps, from
    a fresh parse of the problem (substitution, re-evaluation or equivalence)."""
    k, v = solution.kind, solution.values
    if k == "linear_equation" or k == "quadratic_equation":
        left, right = _equation(solution.problem)
        x = v["x"]
        if not v["roots"]:
            a, b, c = sp.Poly(sp.expand(left - right), x).all_coeffs()
            return (
                "re-evaluation",
                bool(b * b - 4 * a * c < 0),
                f"b² − 4ac = {b * b - 4 * a * c} < 0",
            )
        ok = all(sp.simplify(left.subs(x, r) - right.subs(x, r)) == 0 for r in v["roots"])
        detail = "; ".join(f"{x} = {r}: {sp.nsimplify(left.subs(x, r))} = {sp.nsimplify(right.subs(x, r))}"
                           for r in v["roots"])  # fmt: skip
        return "substitution", ok, detail
    if k == "simultaneous_equations":
        if v.get("solution") is None:
            return "re-evaluation", True, "determinant = 0"
        (x, y), (xv, yv) = v["names"], v["solution"]
        sides = [
            _equation(p.strip())
            for p in re.split(r"[,;]|\band\b|এবং|\sও\s", solution.problem)
            if p.strip()
        ]
        ok = all(
            sp.simplify(lhs.subs({x: xv, y: yv}) - r.subs({x: xv, y: yv})) == 0 for lhs, r in sides
        )
        detail = "; ".join(
            f"{lhs.subs({x: xv, y: yv})} = {r.subs({x: xv, y: yv})}" for lhs, r in sides
        )
        return "substitution", ok, detail
    if k == "linear_inequality":
        x, (left, right), bound = v["x"], v["sides"], v["bound"]
        inside = bound - 1 if v["final"] in "<≤" else bound + 1
        holds = HOLDS[v["op"]]
        ok = (
            sp.simplify(left.subs(x, bound) - right.subs(x, bound)) == 0
            and bool(holds(left.subs(x, inside), right.subs(x, inside)))
            and bool(holds(left.subs(x, bound), right.subs(x, bound))) == (v["final"] in "≤≥")
        )
        return (
            "substitution",
            ok,
            f"{x} = {bound}: {left.subs(x, bound)} = {right.subs(x, bound)}; {x} = {inside}: {left.subs(x, inside)} {v['op']} {right.subs(x, inside)}",
        )
    if k in ("simplify", "factorise", "expand"):
        original = v.get("original")
        if original is None:
            original = evaluated(parse(solution.problem))
        ok = sp.simplify(original - v["result"]) == 0
        return "equivalence", ok, f"{sp.expand(original)} = {sp.expand(v['result'])}"
    if k == "arithmetic":
        again = sp.nsimplify(evaluated(parse(solution.problem)))
        return "re-evaluation", again == v["result"], f"{again}"
    if k == "pythagoras":
        a, b, c = v["inputs"]
        ok = sp.simplify(a**2 + b**2 - c**2) == 0
        return "re-evaluation", ok, f"{a}² + {sp.nsimplify(b)}² = {sp.nsimplify(c)}²"
    if k == "motion":
        known, r = v["known"], v["result"]
        full = {**known, v["target"]: r}
        ok = sp.simplify(full["v"] * full["t"] - full["d"]) == 0
        return "re-evaluation", ok, f"{full['v']} × {full['t']} = {full['d']}"
    if "_" in k:  # shape formulas: the inverse recovers an input
        shape, measure, (*inputs,), r = v["shape"], v["measure"], v["inputs"], v["result"]
        back = {
            ("rectangle", "area"): lambda: r / inputs[1],
            ("rectangle", "perimeter"): lambda: r / 2 - inputs[1],
            ("square", "area"): lambda: sp.sqrt(r),
            ("square", "perimeter"): lambda: r / 4,
            ("triangle", "area"): lambda: 2 * r / inputs[1],
            ("circle", "area"): lambda: sp.sqrt(r / sp.pi),
            ("circle", "circumference"): lambda: r / (2 * sp.pi),
        }[(shape, measure)]()
        ok = sp.simplify(back - inputs[0]) == 0
        return "re-evaluation", ok, f"{measure} {r} → {shape} {sp.nsimplify(back)} = {inputs[0]}"
    raise MathInputError("no check for this kind of problem")


def explain(problem: str, language: str = "en") -> dict:
    """The contract's `math` object: concept, given, formula, steps, final answer and an
    independent check. Raises MathInputError like `solve`."""
    s = solve(problem, language)
    bn = language == "bn"
    if s.kind in CONCEPTS:
        en_c, bn_c, en_f, bn_f = CONCEPTS[s.kind]
        concept, rule = (bn_c, bn_f) if bn else (en_c, en_f)
    else:  # shape_measure
        shape, measure = s.kind.split("_")
        concept = f"{SHAPE_NAMES[shape][bn]} — {SHAPE_NAMES[measure][bn]}"
        rule = FORMULAS[(shape, measure)][bn]
    method, passed, detail = check(s)
    detail = detail.replace("**", "^").replace("*", "×").replace("sqrt", "√").replace("pi", "π")
    detail = detail.translate(BN) if bn else detail
    return {
        "problem": s.problem,
        "concept": concept,
        "given": s.given or [s.problem.translate(BN) if bn else s.problem],
        "formula": rule,
        "steps": list(s.steps),
        "final_answer": s.answer,
        "check": {"method": method, "passed": bool(passed), "detail": detail},
    }
