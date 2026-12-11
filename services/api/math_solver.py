"""Safe, step-by-step school mathematics (F-03).

Input is parsed by a small recursive-descent parser into SymPy objects. SymPy's own string
parser is never used (it evaluates Python). Supported: arithmetic with integers, decimals and
fractions; percentages ("20% of 150"); powers; one-variable linear and quadratic equations;
simplifying expressions in one variable. Every step is exact (rational arithmetic).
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
    text = normalize(problem)
    if text.count("=") > 1:
        raise MathInputError("use at most one equals sign")
    bn = language == "bn"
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
                "linear_equation", text, [s for s in steps if s], f"{x} = {_fmt(root, language)}"
            )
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
                )
            roots = sorted(set(sp.solve(sp.Eq(equation, 0), x)), key=lambda r: float(r))
            steps.append(
                ("সূত্র: x = (−b ± √নিশ্চায়ক) / 2a" if bn else "Formula: x = (−b ± √discriminant) / 2a")
            )
            answer = ", ".join(f"{x} = {_fmt(r, language)}" for r in roots)
            steps.append(answer)
            return Solution("quadratic_equation", text, steps, answer)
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
        return Solution("simplify", text, steps, _fmt(simplified, language))
    steps: list[str] = []
    value = _arithmetic_steps(node, language, steps)
    if not value.is_Rational:
        raise MathInputError("the result is not a rational number")
    if value.q != 1:
        decimal = f"{float(value):.6f}".rstrip("0").rstrip(".")
        steps.append(
            ("দশমিকে: " if bn else "As a decimal: ") + (decimal.translate(BN) if bn else decimal)
        )
    return Solution("arithmetic", text, steps, _fmt(value, language))
