"""D: visualization payloads are validated strictly and derived only from what the
problem or concept actually states."""

import math

import pytest

from services.api import math_solver
from services.api.visualization import BANGLA, for_concept, for_math, validate


def payload(kind, **params):
    return {"type": kind, "params": params, "alt_text": "alt"}


VALID = [
    payload("number_line", min=-5, max=5, marks=[-2, 3.5], interval=[-1, 2]),
    payload("fraction", fractions=[[3, 4], [7, 4]]),
    payload("linear_equation", a=2, b=3, c=7),
    payload("coordinate_graph", m=2, c=1, x_min=-5, x_max=5),
    payload("pythagoras", a=3, b=4),
    payload("motion", u=0, a=2, t_max=10),
    payload("wave", amplitude=1, frequency=2, wavelength=3),
]


@pytest.mark.parametrize("p", VALID, ids=lambda p: p["type"])
def test_every_contract_type_validates(p):
    assert validate(p) == {**p, "alt_text": "alt"}


@pytest.mark.parametrize(
    "p",
    [
        None,
        "number_line",
        {"type": "script", "params": {}},
        {**payload("pythagoras", a=3, b=4), "html": "<b>"},
        {**payload("pythagoras", a=3, b=4), "alt_text": 7},
        {**payload("pythagoras", a=3, b=4), "alt_text": "x" * 501},
        payload("pythagoras", a=3),
        payload("pythagoras", a=3, b=4, c=5),
        payload("pythagoras", a=0, b=4),
        payload("pythagoras", a=101, b=4),
        payload("pythagoras", a="3", b=4),
        payload("pythagoras", a=True, b=4),
        payload("pythagoras", a=math.nan, b=4),
        payload("pythagoras", a=math.inf, b=4),
        payload("number_line", min=0, max=201, marks=[]),
        payload("number_line", min=5, max=5, marks=[]),
        payload("number_line", min=0.5, max=5, marks=[]),
        payload("number_line", min=0, max=5, marks=[6]),
        payload("number_line", min=0, max=20, marks=[1] * 11),
        payload("number_line", min=0, max=5, marks=[], interval=[3, 2]),
        payload("fraction", fractions=[]),
        payload("fraction", fractions=[[1, 0]]),
        payload("fraction", fractions=[[1, 25]]),
        payload("fraction", fractions=[[13, 4]]),
        payload("fraction", fractions=[[1, 2]] * 4),
        payload("linear_equation", a=0, b=3, c=7),
        payload("linear_equation", a=2, b=1001, c=7),
        payload("coordinate_graph", m=1, c=0, x_min=5, x_max=5),
        payload("coordinate_graph", m=1, c=0, x_min=-51, x_max=5),
        payload("motion", u=0, a=2, t_max=0),
        payload("motion", u=0, a=2, t_max=61),
        payload("wave", amplitude=-1, frequency=2, wavelength=3),
    ],
)
def test_invalid_payloads_are_dropped(p):
    assert validate(p) is None


def test_integral_floats_become_integers():
    out = validate(payload("number_line", min=0.0, max=10.0, marks=[]))
    assert out["params"]["min"] == 0 and isinstance(out["params"]["min"], int)


def solved(problem):
    return for_math(problem, math_solver.solve(problem))


def test_linear_equation_from_a_solved_problem():
    out = solved("2x + 3 = 7")
    assert out["type"] == "linear_equation"
    assert out["params"] == {"a": 2, "b": 3, "c": 7}
    assert "x = 2" in out["alt_text"]


def test_linear_equation_clears_fractions_and_keeps_the_solution():
    out = solved("x/2 + 1/3 = 2")
    a, b, c = (out["params"][k] for k in "abc")
    assert all(isinstance(v, int) for v in (a, b, c))
    solution = math_solver.solve("x/2 + 1/3 = 2").answer
    assert solution == "x = 10/3"
    assert (c - b) * 3 == 10 * a


def test_linear_equation_with_x_on_both_sides_and_bangla_digits():
    out = solved("৩x - ৪ = x + ৬")
    p = out["params"]
    assert (p["c"] - p["b"]) / p["a"] == 5
    assert "x = 5" in out["alt_text"]


def test_straight_line():
    out = for_math("y = 2x - 3")
    assert out["type"] == "coordinate_graph"
    assert out["params"] == {"m": 2, "c": -3, "x_min": -5, "x_max": 5}
    assert for_math("y = x^2 + 1") is None


def test_pythagoras_from_legs_or_hypotenuse():
    out = for_math("A right triangle has sides 3 cm and 4 cm. Find the hypotenuse.")
    assert out["params"] == {"a": 3, "b": 4}
    out = for_math("সমকোণী ত্রিভুজের অতিভুজ ১৩ সেমি এবং একটি বাহু ৫ সেমি")
    assert out["params"] == {"a": 5, "b": 12}
    assert for_math("A right triangle with sides 3, 4 and 5") is None


def test_fractions_with_their_sum():
    out = solved("1/2 + 1/3")
    assert out["type"] == "fraction"
    assert out["params"]["fractions"] == [[1, 2], [1, 3], [5, 6]]
    assert for_math("1/50 + 1/2", math_solver.solve("1/50 + 1/2")) is None


def test_nothing_is_invented():
    assert for_math("") is None
    assert for_math("What is photosynthesis?") is None
    assert solved("x^2 - 5x + 6 = 0") is None
    assert for_math("2x + 3 = 7000") is None  # outside the contract bounds


@pytest.mark.parametrize(
    "text, language, kind",
    [
        ("A wave's speed is frequency times wavelength", "en", "wave"),
        ("তরঙ্গের বেগ = কম্পাঙ্ক × তরঙ্গদৈর্ঘ্য", "bn", "wave"),
        ("Velocity and acceleration of a car", "en", "motion"),
        ("সুষম ত্বরণে চলমান বস্তুর বেগ", "bn", "motion"),
        ("Integers on the number line", "en", "number_line"),
        ("সংখ্যারেখায় পূর্ণসংখ্যা", "bn", "number_line"),
        ("Pythagoras' theorem", "en", "pythagoras"),
        ("পিথাগোরাসের উপপাদ্য", "bn", "pythagoras"),
        ("Equivalent fractions", "en", "fraction"),
        ("সমতুল ভগ্নাংশ", "bn", "fraction"),
        ("The slope of a straight-line graph", "en", "coordinate_graph"),
        ("সরলরেখার ঢাল", "bn", "coordinate_graph"),
    ],
)
def test_concepts_map_to_valid_defaults(text, language, kind):
    out = for_concept(text, language)
    assert out is not None and out["type"] == kind
    assert validate(out) == out
    assert out["alt_text"]
    assert bool(BANGLA.search(out["alt_text"])) == (language == "bn")


def test_unrelated_concepts_get_nothing():
    for text in ("Photosynthesis in leaves", "লবণের দ্রবণ", "শহরের জনসংখ্যা", ""):
        assert for_concept(text, "bn") is None
