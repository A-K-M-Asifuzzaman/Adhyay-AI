"""Maths evidence: source facts versus derived results, in Bangla and English."""

import pytest

from services.api.grounding import supported_by
from services.api.numeric import check, evaluate, normalize

AREA = [
    "If a rectangle is 8 metres long and 5 metres wide, its area is 8 × 5 = 40 square metres. "
    "The perimeter is the distance all the way around it: 2 × (8 + 5) = 26 metres."
]
AREA_BN = ["একটি আয়তক্ষেত্রের দৈর্ঘ্য ৮ মিটার এবং প্রস্থ ৫ মিটার হলে এর ক্ষেত্রফল ৮ × ৫ = ৪০ বর্গমিটার।"]
FRACTIONS = ["For example 1/2 + 1/4 = 2/4 + 1/4 = 3/4. Add the numerators: 1/5 + 2/5 = 3/5."]
ORBIT = ["A bar magnet has 2 poles. The Earth takes 365 days to go once around the Sun."]
CHEMISTRY = ["Water is H₂O and carbon dioxide is CO₂."]
PERCENT = ["For example, 20% of 150 is 150 × 20 ÷ 100 = 30."]


@pytest.mark.parametrize(
    "claim,quotes",
    [
        ("So the area is 8 × 5 = 40 square metres.", AREA),  # derived, also printed
        ("The perimeter is 2 × (8 + 5) = 26 metres.", AREA),
        ("A 8 m by 5 m rectangle has perimeter 2 × 8 + 2 × 5 = 26 metres.", AREA),  # derived anew
        ("ক্ষেত্রফল ৮ × ৫ = ৪০ বর্গমিটার।", AREA_BN),  # Bengali numerals
        ("8 × 5 = 40", AREA_BN),  # Latin digits against a Bangla source
        ("1/2 + 1/4 = 3/4", FRACTIONS),  # fractions
        ("1/2 + 1/4 = 0.75", FRACTIONS),  # the same value as a decimal
        ("2² + 2² = 8", ["Each side is 2 cm."]),  # exponents (superscripts)
        ("2^3 = 8", ["The cube has sides of 2 cm."]),
        ("20% of 150 = 30", PERCENT),  # percentages
        ("700 ÷ 2.47 = 283.4", ["2.47 acres make 1 hectare, so 700 acres"]),  # rounded decimal
        ("The Earth takes 365 days to orbit the Sun.", ORBIT),  # a source fact, with its unit
        ("The formula of water is H2O.", CHEMISTRY),  # formula, subscript normalised
    ],
)
def test_correct_numbers_are_accepted(claim, quotes):
    result = check(claim, quotes)
    assert result.ok, result.reason


@pytest.mark.parametrize(
    "claim,quotes,reason",
    [
        ("A 8 by 5 rectangle has area 8 × 5 = 41.", AREA, "arithmetic"),  # wrong result
        ("So, 1/5 + 2/5 = 4/5.", FRACTIONS, "arithmetic"),  # a full stop is not a decimal point
        ("1/2 + 1/4 = 2/6", FRACTIONS, "arithmetic"),
        ("700 ÷ 2.47 = 283.9", ["2.47 acres make 1 hectare, so 700 acres"], "arithmetic"),
        ("8 × 6 = 48", AREA, "input"),  # an input the source does not give
        ("The Earth takes 365 hours to orbit the Sun.", ORBIT, "number"),  # wrong unit
        ("A magnet has 365 poles.", ORBIT, "number"),  # a number from an unrelated sentence
        ("The Earth takes 400 days to orbit the Sun.", ORBIT, "number"),  # invented value
        ("Hydrogen peroxide is H2O2.", CHEMISTRY, "formula"),  # formula not in the source
    ],
)
def test_wrong_or_unattested_numbers_are_rejected(claim, quotes, reason):
    result = check(claim, quotes)
    assert not result.ok and reason in result.reason


def test_derived_and_source_numbers_are_told_apart():
    result = check("The rectangle is 8 metres long, so 2 × (8 + 5) = 26 metres.", AREA)
    assert result.ok and result.derived == ["26"] and result.facts == ["8"]


def test_normalisation():
    assert normalize("৮ × ৫ = ৪০") == "8 * 5 = 40"
    assert normalize("x² + H₂O") == "x^2 + H2O"
    assert normalize("1,000 ÷ 4") == "1000 / 4"
    assert evaluate("2 * (8 + 5)") == 26 and evaluate("1/2 + 1/4") * 4 == 3
    assert evaluate("2 ** 100") is None or evaluate("2^13") is None  # bounded exponents
    assert evaluate("__import__('os')") is None  # not arithmetic: never evaluated


def test_claims_use_the_number_checker():
    assert supported_by("So the area is 8 × 5 = 40 square metres.", AREA)
    assert not supported_by("So the area is 8 × 5 = 45 square metres.", AREA)
    assert supported_by(
        "উদাহরণ: ১/২ + ১/৪ = ২/৪ + ১/৪ = ৩/৪।", [FRACTIONS[0].replace("For example ", "")]
    )


@pytest.mark.parametrize(
    "claim,expected",
    [
        ("3 / 12 * 100 = 25%", True),
        ("৩ ÷ ১২ × ১০০ = ২৫%", True),
        ("3 / 12 = 25%", True),
        ("3 / 12 * 100 = 26%", False),
        ("3 / 12 = 25", False),
        ("20% of 150 = 30%", False),
    ],
)
def test_percentage_points_are_a_label_only_after_explicit_ratio_conversion(claim, expected):
    quotes = ["Percentage means per 100. 3 of 12 learners are absent. 20% of 150 is 30."]
    assert check(claim, quotes).ok is expected


@pytest.mark.parametrize(
    "claim,expected",
    [
        ("10% of 320 is 32.", True),
        ("৩২০ এর ১০% = ৩২০ × ১০ ÷ ১০০ = ৩২।", True),
        ("10% of 320 is 33.", False),
        ("৩২০ এর ১০% = ৩৩।", False),
    ],
)
def test_prose_percentage_equations_keep_the_quantity_and_reject_wrong_results(claim, expected):
    assert check(claim, ["Percent means per 100; 10% of 320 is 32."]).ok is expected
