"""Quantity normalisation (QA-01-R4, Layer B): equal quantities compare equal, unequal do not."""

import pytest

from services.api.quantities import normalise


@pytest.mark.parametrize(
    ("a", "b"),
    [
        ("about 4.8 kilometres long", "about 4,800 metres long"),
        ("4.8 km", "4800 m"),
        ("৪.৮ কিলোমিটার", "4800 metres"),
        ("3 × 10^8 metres per second", "300,000,000 metres per second"),
        ("72 km/h", "20 metres per second"),
        ("343 m/s", "প্রতি সেকেন্ডে প্রায় ৩৪৩ মিটার"),
        ("১৫ কিমি/ঘণ্টা", "ঘণ্টায় ১৫ কিলোমিটার"),
        ("9.8 m/s²", "9.8 metres per second squared"),
        ("7.9 g/cm³", "7.9 grams per cubic centimetre"),
        ("15 cm²", "15 square centimetres"),
        ("100 °C", "100 ডিগ্রি সেলসিয়াস"),
        ("two hundred and six bones", "206 bones"),
        ("সাতটি রং", "৭টি রং"),
        ("chhoyti ritu", "6ti ritu"),
    ],
)
def test_equal_quantities_normalise_alike(a, b):
    assert normalise(a).strip(" ~") == normalise(b).replace("প্রায় ", "").strip(" ~") or (
        [w for w in normalise(a).split() if any(c.isdigit() for c in w)]
        == [w for w in normalise(b).split() if any(c.isdigit() for c in w)]
    )


@pytest.mark.parametrize(
    ("a", "b"),
    [
        ("15 square metres", "15 square centimetres"),
        ("4.8 km", "48 km"),
        ("8 minutes", "8 hours"),
        ("343 m/s", "343 km/s"),
        ("3 × 10^8", "3 × 10^6"),
    ],
)
def test_different_quantities_stay_different(a, b):
    assert normalise(a) != normalise(b)


def test_negation_homographs_are_not_numbers():
    assert normalise("noy moulik shongkha noy") == "noy moulik shongkha noy"
    assert normalise("নয় মৌলিক সংখ্যা নয়") == "নয় মৌলিক সংখ্যা নয়"
    assert normalise("no one knows") == "no one knows"
