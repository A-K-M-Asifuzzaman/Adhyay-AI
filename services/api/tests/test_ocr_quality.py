"""OCR evidence quality: Bengali numerals, exponents, fractions, chemical formulas, diagram labels.

Detector tests use OCR output seen in the corpus audit. Round-trip tests render self-authored
images with the app's bundled OFL fonts, OCR them with the local Tesseract, and check the
property that matters: OCR is never *silently* wrong. Either the value is read exactly, or the
text is flagged as unverified.
"""

import re
import shutil
import subprocess
from pathlib import Path

import pytest

from services.ingestion.quality import gate, risks

FONTS = Path(__file__).parents[3] / "apps/mobile/assets/fonts"
BN_TO_LATIN = str.maketrans("০১২৩৪৫৬৭৮৯", "0123456789")


# --- detector, on real failures from the audit --------------------------------------------------


@pytest.mark.parametrize(
    "ocr,risk",
    [
        ("সমাধান : ক্ষেত্রটির দের্ঘ্য = 80 মিটার = (80 X ১০০) সে.মি.", "mixed_digit_scripts"),
        ("(ii) পর্যায় 2 এবং পর্যায় 3 এ ৪টি করে মৌল রয়েছে।", "mixed_digit_scripts"),
        ("1) 2x? + 3y? 2) 7m? —2n 3) 2a—b— 3c", "lost_superscript"),
        ("3) (m+n)® —(m—n)® — 12mn(m? — n?)?", "lost_superscript"),
        ("Avogadro constant (N,) 6.02214076 x 107 particles/mole", "lost_superscript"),
        ("Boltzmann constant (k) 1.380649 x 10° joule/kelvin", "lost_superscript"),
        ("সালফিউরিক এসিডের সংকেত H2SO4 এবং পানির সংকেত H2O", "possible_exponent_or_subscript"),
        ("এ. ৭০০,\n২৪৭\n১০০\nহেক্টর", "detached_numbers"),
        ("২৯\nযোগফল=৪৮", "detached_numbers"),  # a stacked fraction, read by Tesseract
        ("2 2\n2x +3y =50", "detached_numbers"),  # superscripts moved to their own line
        ("H,SO, and CO,", "lost_subscript"),  # subscripts read as commas
        ("একে নিকটতম পূর্ণসংখ্যক CIA প্রকাশ করো |", "latin_noise_in_bangla"),
        ("ভূ PAPA রুপান্তরিত কাণ্ড", "latin_noise_in_bangla"),
        (
            "cell wall\ncell membrane\nCentrosome\ncentriole\nGolgi body\nNuclear membrane\n"
            "nucleolus\nchromosome",
            "diagram_labels",
        ),
    ],
)
def test_audit_failures_are_flagged(ocr, risk):
    assert risk in risks(ocr)


@pytest.mark.parametrize(
    "clean",
    [
        "Evaporation changes liquid water into water vapour. The vapour rises and cools.",
        "পৃথিবী প্রায় ৩৬৫ দিনে একবার সূর্যকে প্রদক্ষিণ করে।",
        "আধুনিক পর্যায় সারণিতে মোট 118টি মৌল আছে।",  # Latin digits alone in Bangla text: fine
        "Which of the following statements is correct?",  # a question mark is not an exponent
        "ABC ত্রিভুজের AB ও AC বাহু সমান।",  # geometry point labels are real text
        "কোষের নিউক্লিয়াসে DNA থাকে।",  # a real acronym
    ],
)
def test_clean_prose_is_not_flagged(clean):
    assert risks(clean) == []


def test_gate_excludes_low_confidence_source_limited_and_arabic():
    clean = "Evaporation changes liquid water into water vapour."
    assert gate("tok", 92.0, "eng", clean) == {"quality_flags": [], "verified_eligible": True}
    assert not gate("tok", 59.9, "eng", clean)["verified_eligible"]
    assert not gate("tok", None, "eng", clean)["verified_eligible"]
    assert "source_limited" in gate("HjIjv0lM02ZfHv7", 95.0, "ben+eng", clean)["quality_flags"]
    assert "arabic_ocr_partial" in gate("tok", 95.0, "ben+ara", clean)["quality_flags"]
    assert gate("tok", 95.0, "eng", "x 107 particles")["verified_eligible"] is False


@pytest.mark.parametrize(
    "ocr,risk",
    [
        ("দশমিক সংখ্যা ৩।৫ এবং ২।২৫", "danda_between_digits"),
        ("v = u + at", "equation_unreviewed"),
        ("ক্ষেত্রফল = দৈর্ঘ্য × প্রস্থ", "equation_unreviewed"),
        ("সাল ১৯৯১ ২০০১\nজনসংখ্যা ১১ ১৩\nশিক্ষা ৩৫ ৪৫\nআয় ১০ ২০", "table_values"),
    ],
)
def test_maths_and_table_risks_are_flagged(ocr, risk):
    assert risk in risks(ocr)


def test_a_latin_digit_in_a_bangla_digit_book_is_never_verified():
    from services.ingestion.quality import BANGLA_DIGIT_BOOKS

    token = sorted(BANGLA_DIGIT_BOOKS)[0]
    flags = gate(token, 95.0, "ben", "মৌলের সংখ্যা 8টি।")["quality_flags"]
    assert "latin_digit_in_bangla_digit_book" in flags
    assert gate(token, 95.0, "ben", "মৌলের সংখ্যা ৪টি।")["verified_eligible"]
    assert gate("tok", 95.0, "ben+eng", "মৌলের সংখ্যা 8টি।")["verified_eligible"]


def test_numbers_in_maths_and_chemistry_books_wait_for_a_person():
    sum_line = "৩ এবং ৫ এর যোগফল ৮।"
    for title in ("গণিত", "রসায়ন", "Physics", "হিসাববিজ্ঞান", "Higher Mathematics"):
        assert "numeric_unreviewed" in gate("tok", 95.0, "ben", sum_line, title)["quality_flags"]
    assert gate("tok", 95.0, "ben", sum_line, "বাংলাদেশ ও বিশ্বপরিচয়")["verified_eligible"]
    assert gate("tok", 95.0, "ben", "অধ্যায় ৩: সেট", "গণিত")["verified_eligible"]  # a heading


# --- round trips through the real Tesseract -----------------------------------------------------

needs_tesseract = pytest.mark.skipif(
    not shutil.which("tesseract"), reason="tesseract not installed"
)


def ocr(image, lang: str, tmp_path: Path) -> str:
    path = tmp_path / "page.png"
    image.save(path)
    return subprocess.run(
        ["tesseract", str(path), "stdout", "-l", lang, "--psm", "6"],
        capture_output=True,
        text=True,
        check=True,
    ).stdout


def canvas(width=1400, height=500):
    from PIL import Image, ImageDraw

    image = Image.new("L", (width, height), 255)
    return image, ImageDraw.Draw(image)


def font(name: str, size: int):
    from PIL import ImageFont

    return ImageFont.truetype(str(FONTS / name), size)


def digits(text: str) -> list[str]:
    return re.findall(r"\d+", text.translate(BN_TO_LATIN))


@needs_tesseract
def test_bengali_numerals_are_read_exactly_or_flagged(tmp_path):
    image, draw = canvas()
    draw.text(
        (40, 80), "দৈর্ঘ্য ৪০ মিটার, প্রস্থ ৩০ মিটার।", font=font("NotoSansBengali.ttf", 64), fill=0
    )
    draw.text(
        (40, 240), "ক্ষেত্রফল ৪০০০ × ৩০৩০ বর্গ সে.মি.", font=font("NotoSansBengali.ttf", 64), fill=0
    )
    text = ocr(image, "ben+eng", tmp_path)
    assert digits(text) == ["40", "30", "4000", "3030"] or "mixed_digit_scripts" in risks(text), (
        text
    )


@needs_tesseract
def test_exponents_are_never_silently_dropped(tmp_path):
    image, draw = canvas()
    big, small = font("Inter.ttf", 72), font("Inter.ttf", 40)
    x = 40
    for part, raised in [
        ("2x", False),
        ("2", True),
        (" + 3y", False),
        ("2", True),
        (" = 50", False),
    ]:
        draw.text((x, 120 if raised else 150), part, font=small if raised else big, fill=0)
        x += draw.textlength(part, font=small if raised else big)
    text = ocr(image, "eng", tmp_path)
    # The superscripts carry the meaning: plain "2x + 3y = 50" would be silent corruption.
    assert risks(text), text


@needs_tesseract
def test_stacked_fractions_are_flagged(tmp_path):
    image, draw = canvas(900, 600)
    f = font("NotoSansBengali.ttf", 72)
    draw.text((60, 230), "যোগফল =", font=f, fill=0)
    draw.text((420, 120), "২৯", font=f, fill=0)
    draw.line((400, 230, 540, 230), fill=0, width=6)
    draw.text((420, 250), "৪৮", font=f, fill=0)
    text = ocr(image, "ben+eng", tmp_path)
    assert "29/48" in text.translate(BN_TO_LATIN).replace(" ", "") or risks(text), text


@needs_tesseract
def test_chemical_formula_subscripts_are_never_verified(tmp_path):
    image, draw = canvas()
    big, small = font("Inter.ttf", 72), font("Inter.ttf", 40)
    x = 40
    for part, sub in [
        ("H", False),
        ("2", True),
        ("SO", False),
        ("4", True),
        (" and CO", False),
        ("2", True),
    ]:
        draw.text((x, 180 if sub else 140), part, font=small if sub else big, fill=0)
        x += draw.textlength(part, font=small if sub else big)
    text = ocr(image, "eng", tmp_path)
    assert not gate("tok", 95.0, "eng", text)["verified_eligible"], text


@needs_tesseract
def test_diagram_labels_are_read_but_flagged(tmp_path):
    image, draw = canvas(1400, 1000)
    f = font("Inter.ttf", 40)
    draw.ellipse((450, 250, 950, 750), outline=0, width=6)
    draw.ellipse((620, 420, 780, 580), outline=0, width=6)
    labels = [
        "nucleus",
        "cytoplasm",
        "cell membrane",
        "vacuole",
        "cell wall",
        "chloroplast",
        "mitochondria",
    ]
    for i, label in enumerate(labels):
        y = 120 + i * 120
        side = 40 if i % 2 else 1010
        draw.text((side, y), label, font=f, fill=0)
        draw.line((side + (300 if side == 40 else -10), y + 25, 700, 500), fill=0, width=3)
    text = ocr(image, "eng", tmp_path)
    read = sum(label in text for label in labels)
    assert read >= 4, text  # labels survive OCR...
    assert "diagram_labels" in risks(text), text  # ...but not what they point to


def test_book_categories_ignore_unicode_composition():
    from services.ingestion.quality import category

    assert category("রসা\u09af\u09bcন") == category("রসা\u09dfন") == "chemistry"
