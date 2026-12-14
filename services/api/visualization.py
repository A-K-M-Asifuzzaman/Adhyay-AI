"""Visualization payloads for tutor answers (flagship contract §4.3).

`validate` is the gate: anything it rejects is dropped and the client shows text only.
`for_math` derives a payload from a solved problem by re-parsing the problem itself;
`for_concept` maps a few curriculum concepts (Bangla and English keywords) to sensible
default parameters. Both return None rather than guess. The mobile client applies the
same bounds in apps/mobile/lib/features/visual/visual_models.dart; keep them in step.
"""

import math
import re
from fractions import Fraction

import sympy as sp

from services.api import math_solver

MAX_ALT_TEXT = 500
TOP_KEYS = {"type", "params", "alt_text"}


class _Invalid(ValueError):
    pass


def _num(value, lo: float, hi: float) -> float | int:
    if isinstance(value, bool) or not isinstance(value, (int, float)):
        raise _Invalid("number")
    if not math.isfinite(value) or not lo <= value <= hi:
        raise _Invalid("range")
    return value


def _int(value, lo: int, hi: int) -> int:
    value = _num(value, lo, hi)
    if value != int(value):
        raise _Invalid("integer")
    return int(value)


def _positive(value, hi: float) -> float | int:
    value = _num(value, 0, hi)
    if value <= 0:
        raise _Invalid("positive")
    return value


def _keys(params: dict, required: set, optional: set = frozenset()) -> None:
    if not required <= params.keys() or not params.keys() <= required | optional:
        raise _Invalid("keys")


def _number_line(p: dict) -> dict:
    _keys(p, {"min", "max", "marks"}, {"interval"})
    lo, hi = _int(p["min"], -1000, 1000), _int(p["max"], -1000, 1000)
    if not 0 < hi - lo <= 200:
        raise _Invalid("span")
    marks = p["marks"]
    if not isinstance(marks, list) or len(marks) > 10:
        raise _Invalid("marks")
    out = {"min": lo, "max": hi, "marks": [_num(m, lo, hi) for m in marks]}
    if "interval" in p:
        iv = p["interval"]
        if not isinstance(iv, list) or len(iv) != 2:
            raise _Invalid("interval")
        a, b = _num(iv[0], lo, hi), _num(iv[1], lo, hi)
        if a >= b:
            raise _Invalid("interval")
        out["interval"] = [a, b]
    return out


def _fraction(p: dict) -> dict:
    _keys(p, {"fractions"})
    items = p["fractions"]
    if not isinstance(items, list) or not 1 <= len(items) <= 3:
        raise _Invalid("fractions")
    out = []
    for item in items:
        if not isinstance(item, list) or len(item) != 2:
            raise _Invalid("fraction")
        d = _int(item[1], 1, 24)
        out.append([_int(item[0], 0, 3 * d), d])
    return {"fractions": out}


def _linear_equation(p: dict) -> dict:
    _keys(p, {"a", "b", "c"})
    a, b, c = (_num(p[k], -1000, 1000) for k in "abc")
    if a == 0:
        raise _Invalid("a")
    return {"a": a, "b": b, "c": c}


def _coordinate_graph(p: dict) -> dict:
    _keys(p, {"m", "c", "x_min", "x_max"})
    x_min, x_max = _num(p["x_min"], -50, 50), _num(p["x_max"], -50, 50)
    if x_min >= x_max:
        raise _Invalid("x range")
    return {
        "m": _num(p["m"], -1000, 1000),
        "c": _num(p["c"], -1000, 1000),
        "x_min": x_min,
        "x_max": x_max,
    }


def _pythagoras(p: dict) -> dict:
    _keys(p, {"a", "b"})
    return {"a": _positive(p["a"], 100), "b": _positive(p["b"], 100)}


def _motion(p: dict) -> dict:
    _keys(p, {"u", "a", "t_max"})
    return {
        "u": _num(p["u"], -1000, 1000),
        "a": _num(p["a"], -100, 100),
        "t_max": _positive(p["t_max"], 60),
    }


def _wave(p: dict) -> dict:
    _keys(p, {"amplitude", "frequency", "wavelength"})
    return {
        "amplitude": _positive(p["amplitude"], 100),
        "frequency": _positive(p["frequency"], 1000),
        "wavelength": _positive(p["wavelength"], 1000),
    }


TYPES = {
    "number_line": _number_line,
    "fraction": _fraction,
    "linear_equation": _linear_equation,
    "coordinate_graph": _coordinate_graph,
    "pythagoras": _pythagoras,
    "motion": _motion,
    "wave": _wave,
}


def validate(payload) -> dict | None:
    """A clean copy of a contract-valid payload, or None (unknown type, extra keys,
    wrong types or out-of-bound params)."""
    if not isinstance(payload, dict) or not payload.keys() <= TOP_KEYS:
        return None
    check = TYPES.get(payload.get("type")) if isinstance(payload.get("type"), str) else None
    params = payload.get("params")
    alt = payload.get("alt_text", "")
    if check is None or not isinstance(params, dict):
        return None
    if not isinstance(alt, str) or len(alt) > MAX_ALT_TEXT:
        return None
    try:
        clean = check(params)
    except _Invalid:
        return None
    return {"type": payload["type"], "params": clean, "alt_text": alt.strip()}


# ---------------------------------------------------------------------------
# From a solved maths problem
# ---------------------------------------------------------------------------

BANGLA = re.compile(r"[ঀ-৿]")
NUMBER = re.compile(r"\d+(?:\.\d+)?")
HYPOTENUSE = re.compile(r"(?:hypotenuse|অতিভুজ)\D{0,20}?(\d+(?:\.\d+)?)")
RIGHT_TRIANGLE = re.compile(
    r"right[- ]angled|right triangle|hypotenuse|pythagoras|সমকোণী|অতিভুজ|পিথাগোরাস"
)
LINE = re.compile(r"^y\s*=\s*(.+)$")
FRACTION = re.compile(r"(?<![\d.])(\d+)\s*/\s*(\d+)(?![\d.])")


def _plain(value) -> int | float:
    value = sp.nsimplify(value)
    return int(value) if value.is_Integer else float(value)


def _bn(text: str) -> bool:
    return bool(BANGLA.search(text))


def _payload(kind: str, params: dict, alt: str) -> dict | None:
    return validate({"type": kind, "params": params, "alt_text": alt})


def _linear(text: str, bn: bool) -> dict | None:
    if text.count("=") != 1:
        return None
    left, right = (math_solver.evaluated(math_solver.parse(s)) for s in text.split("="))
    x = sp.Symbol("x")
    if (left - right).free_symbols != {x}:
        return None
    if not right.free_symbols and sp.Poly(left, x).degree() == 1:
        (a, b), c = sp.Poly(left, x).all_coeffs(), right
    else:
        poly = sp.Poly(sp.expand(left - right), x)
        if poly.degree() != 1:
            return None
        (a, b), c = poly.all_coeffs(), sp.Integer(0)
    if not all(v.is_Rational for v in (a, b, c)):
        return None
    # Clear denominators: same solution, whole-number coefficients.
    scale = sp.ilcm(*(sp.Rational(v).q for v in (a, b, c)))
    a, b, c = (int(v * scale) for v in (a, b, c))
    root = sp.Rational(c - b, a)
    eq = f"{a}x {'−' if b < 0 else '+'} {abs(b)} = {c}"
    alt = (
        f"সমীকরণ {eq} এর উভয় পাশে একই কাজ করে x = {root}"
        if bn
        else f"Balancing {eq} step by step gives x = {root}"
    )
    return _payload("linear_equation", {"a": a, "b": b, "c": c}, alt)


def _line(text: str, bn: bool) -> dict | None:
    match = LINE.match(text)
    if not match:
        return None
    rhs = math_solver.evaluated(math_solver.parse(match[1]))
    x = sp.Symbol("x")
    if not rhs.free_symbols <= {x}:
        return None
    poly = sp.Poly(rhs, x)
    if poly.degree() > 1:
        return None
    m, c = poly.all_coeffs() if poly.degree() == 1 else [sp.Integer(0), poly.as_expr()]
    if not (m.is_Rational and sp.sympify(c).is_Rational):
        return None
    m, c = _plain(m), _plain(c)
    alt = (
        f"y = {m}x + {c} রেখার লেখচিত্র, x = −5 থেকে 5"
        if bn
        else f"Graph of the line y = {m}x + {c} for x from −5 to 5"
    )
    return _payload("coordinate_graph", {"m": m, "c": c, "x_min": -5, "x_max": 5}, alt)


def _triangle(text: str, bn: bool) -> dict | None:
    if not RIGHT_TRIANGLE.search(text):
        return None
    numbers = [float(n) for n in NUMBER.findall(text)]
    hyp = HYPOTENUSE.search(text)
    if hyp and len(numbers) == 2:
        c = float(hyp[1])
        others = list(numbers)
        others.remove(c)
        a = others[0]
        if not 0 < a < c:
            return None
        legs = (a, math.sqrt(c * c - a * a))
    elif not hyp and len(numbers) == 2:
        legs = tuple(numbers)
    else:
        return None
    a, b = (int(v) if v == int(v) else round(v, 6) for v in legs)
    c = math.sqrt(a * a + b * b)
    shown = f"{c:.6g}"
    alt = (
        f"সমকোণী ত্রিভুজের বাহু {a} ও {b}; বাহুগুলোর ওপর বর্গ, অতিভুজ {shown}"
        if bn
        else f"Right triangle with sides {a} and {b}; squares on the sides; hypotenuse {shown}"
    )
    return _payload("pythagoras", {"a": a, "b": b}, alt)


def _fractions(text: str, bn: bool) -> dict | None:
    found = [[int(n), int(d)] for n, d in FRACTION.findall(text)]
    if not 1 <= len(found) <= 3:
        return None
    if "=" not in text and len(found) < 3:
        try:
            value = math_solver.evaluated(math_solver.parse(text))
        except math_solver.MathInputError:
            value = None
        if value is not None and value.is_Rational and not value.free_symbols:
            result = Fraction(int(value.p), int(value.q))
            if [result.numerator, result.denominator] not in found:
                found.append([result.numerator, result.denominator])
    shown = ", ".join(f"{n}/{d}" for n, d in found)
    alt = f"ভগ্নাংশের ছবি: {shown}" if bn else f"Fractions shown as shaded parts: {shown}"
    return _payload("fraction", {"fractions": found}, alt)


def for_math(problem_text: str, solution=None) -> dict | None:
    """A payload for a solved problem, recomputed from the problem text; None when no
    visualization fits. `solution` is a math_solver.Solution (or dict) and only its
    `kind` is read."""
    if not isinstance(problem_text, str) or not problem_text.strip():
        return None
    kind = solution.get("kind") if isinstance(solution, dict) else getattr(solution, "kind", None)
    bn = _bn(problem_text)
    raw = problem_text.translate(math_solver.DIGITS).lower()
    try:
        text = math_solver.normalize(problem_text)
        for attempt in (
            lambda: _line(text, bn),
            lambda: _triangle(raw, bn),
            lambda: _linear(text, bn) if kind in (None, "linear_equation") else None,
            lambda: _fractions(text, bn) if kind in (None, "arithmetic") else None,
        ):
            try:
                found = attempt()
            except (math_solver.MathInputError, sp.PolynomialError, ValueError, ZeroDivisionError):
                found = None
            if found:
                return found
    except (math_solver.MathInputError, ValueError, TypeError):
        return None
    return None


# ---------------------------------------------------------------------------
# From a concept named in an explanation
# ---------------------------------------------------------------------------

# Priority order: the first matching concept wins ("wave velocity" is a wave).
CONCEPTS = [
    (
        "wave",
        re.compile(r"\bwaves?\b|wavelength|\bfrequency\b|তরঙ্গ|কম্পাঙ্ক"),
        {"amplitude": 1, "frequency": 2, "wavelength": 1.5},
        (
            "A travelling wave with amplitude 1 m, frequency 2 Hz and wavelength 1.5 m; v = fλ = 3 m/s",
            "বিস্তার ১ মিটার, কম্পাঙ্ক ২ হার্জ ও তরঙ্গদৈর্ঘ্য ১.৫ মিটারের চলমান তরঙ্গ; v = fλ = ৩ মিটার/সেকেন্ড",
        ),
    ),
    (
        "pythagoras",
        re.compile(r"pythagora|hypotenuse|right[- ]angled|পিথাগোরাস|অতিভুজ|সমকোণী"),
        {"a": 3, "b": 4},
        ("Right triangle with sides 3 and 4: 3² + 4² = 5²", "৩ ও ৪ বাহুর সমকোণী ত্রিভুজ: ৩² + ৪² = ৫²"),
    ),
    (
        "coordinate_graph",
        re.compile(
            r"straight[- ]line graph|linear graph|\bslope\b|\bgradient\b|y\s*=\s*mx|সরলরেখা|ঢাল"
        ),
        {"m": 2, "c": 1, "x_min": -5, "x_max": 5},
        ("Graph of the straight line y = 2x + 1", "y = 2x + 1 সরলরেখার লেখচিত্র"),
    ),
    (
        "motion",
        re.compile(r"velocity|acceleration|\bmotion\b|equations of motion|বেগ|ত্বরণ|গতির সমীকরণ"),
        {"u": 2, "a": 1.5, "t_max": 6},
        (
            "Motion from u = 2 m/s with a = 1.5 m/s²: s = ut + ½at², v = u + at",
            "আদিবেগ ২ মিটার/সেকেন্ড ও ত্বরণ ১.৫ মিটার/সেকেন্ড²: s = ut + ½at², v = u + at",
        ),
    ),
    (
        "fraction",
        re.compile(r"\bfractions?\b|numerator|denominator|ভগ্নাংশ"),
        {"fractions": [[1, 2], [2, 4], [3, 4]]},
        ("Fractions 1/2, 2/4 and 3/4 as shaded parts", "১/২, ২/৪ ও ৩/৪ ভগ্নাংশের ছবি"),
    ),
    (
        "number_line",
        re.compile(r"number line|\bintegers?\b|সংখ্যারেখা|পূর্ণসংখ্যা"),
        {"min": -5, "max": 5, "marks": [-3, 0, 2]},
        (
            "Number line from −5 to 5 marking −3, 0 and 2",
            "−৫ থেকে ৫ পর্যন্ত সংখ্যারেখায় −৩, ০ ও ২ চিহ্নিত",
        ),
    ),
]


def for_concept(text: str, language: str = "en") -> dict | None:
    """A default visualization for a concept the text names, or None."""
    if not isinstance(text, str) or not text.strip():
        return None
    lowered = text.lower()
    for kind, pattern, params, (alt_en, alt_bn) in CONCEPTS:
        if pattern.search(lowered):
            return _payload(kind, params, alt_bn if language == "bn" else alt_en)
    return None


def describes(text: str, kind: str) -> bool:
    """Whether the cited source names the concept pictured by this visualization."""
    return any(name == kind and pattern.search(text.lower()) for name, pattern, _, _ in CONCEPTS)
