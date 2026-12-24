# ruff: noqa: F811  (pytest fixtures imported from test_slice)
"""F-03 study tools: safe step-by-step mathematics and reading a question from a photo."""

import base64
import io
import shutil
from pathlib import Path

import pytest

from services.api.math_solver import MathInputError, solve

from test_slice import client, connection, engine, headers  # noqa: F401


@pytest.mark.parametrize(
    "problem, language, answer, step",
    [
        ("2x + 3 = 11", "en", "x = 4", "Divide both sides by 2: x = 4"),
        ("৮ × ৫ + ২", "bn", "৪২", "৮ × ৫ = ৪০"),
        ("20% of 150", "en", "30", "1/5 × 150 = 30"),
        ("1/2 + 1/4", "en", "3/4", "Common denominator 4: 1/2 = 2/4; 1/4 = 1/4"),
        ("3/4 ÷ 1/2", "en", "3/2", "3/4 ÷ 1/2 = 3/2"),
        ("(3 + 2)^2 - 4 × 2", "en", "17", "4 × 2 = 8"),
        ("x^2 - 5x + 6 = 0", "en", "x = 2, x = 3", "Discriminant b² − 4ac = 1"),
        ("3x - 7 = 2x + 5", "bn", "x = ১২", "যাচাই: উভয় পাশ সমান"),
        ("2(x+3) - x", "en", "x + 6", "Expand and collect like terms: x + 6"),
    ],
)
def test_step_by_step_solutions_are_exact(problem, language, answer, step):
    result = solve(problem, language)
    assert result.answer == answer
    assert step in result.steps


@pytest.mark.parametrize(
    "hostile",
    [
        '__import__("os").system("x")',
        "x^100",
        "2^x = 8",
        "1/0",
        "x + y = 3",
        "9" * 20,
        "(" * 50 + "1" + ")" * 50,
        "a" * 300,
        "",
    ],
)
def test_unsafe_or_unsupported_input_is_refused(hostile):
    with pytest.raises(MathInputError):
        solve(hostile)


def test_the_math_endpoint_needs_identity_and_explains_refusals(client):  # noqa: F811
    path = "/v1/math/solve"
    assert client.post(path, json={"problem": "1 + 1"}).status_code == 401
    ok = client.post(path, json={"problem": "2x + 3 = 11"}, headers=headers())
    assert ok.status_code == 200, ok.text
    assert ok.json()["data"]["answer"] == "x = 4"
    bad = client.post(path, json={"problem": "x^100"}, headers=headers())
    assert bad.status_code == 422 and "exponents" in bad.json()["error"]["message"]


def png(lines: list[tuple[str, str]]) -> bytes:
    """Render (text, font) lines: Latin maths in Inter, Bangla in Noto Sans Bengali."""
    from PIL import Image, ImageDraw, ImageFont

    image = Image.new("L", (900, 110 * len(lines) + 40), 255)
    draw = ImageDraw.Draw(image)
    for i, (text, font) in enumerate(lines):
        face = ImageFont.truetype(
            font if font.startswith("/") else f"apps/mobile/assets/fonts/{font}.ttf", 56
        )
        draw.text((20, 30 + 110 * i), text, fill=0, font=face)
    out = io.BytesIO()
    image.save(out, format="PNG")
    return out.getvalue()


# A typical printed-sheet font on macOS and on the CI runner. This checks that the two passes
# are combined, not how well print is read: some fonts (Liberation Sans, for one) are misread.
PRINT_FONTS = [
    "/System/Library/Fonts/Supplemental/Arial.ttf",
    "/usr/share/fonts/truetype/dejavu/DejaVuSerif.ttf",
]
PRINT_FONT = next((f for f in PRINT_FONTS if Path(f).exists()), None)


@pytest.mark.skipif(
    shutil.which("tesseract") is None or PRINT_FONT is None,
    reason="Tesseract or the print font is not installed",
)
def test_a_photo_question_is_read_on_the_server_in_bangla_and_english(client):  # noqa: F811
    body = {
        "image_base64": base64.b64encode(
            png([("সমীকরণটি সমাধান কর", "NotoSansBengali"), ("2x + 3 = 11", PRINT_FONT)])
        ).decode(),
        "content_type": "image/png",
        "languages": "bn+en",
        "consent": True,
    }
    r = client.post("/v1/photo/text", json=body, headers=headers())
    assert r.status_code == 200, r.text
    data = r.json()["data"]
    assert "2x+3=11" in data["text"].replace(" ", "")
    assert "সমাধান" in data["text"]
    assert data["mean_confidence"] is None or data["mean_confidence"] > 50


def test_a_photo_must_be_a_real_png_or_jpeg_with_consent(client):  # noqa: F811
    fake = {
        "image_base64": base64.b64encode(b"<?php evil ?>").decode(),
        "content_type": "image/png",
        "consent": True,
    }
    r = client.post("/v1/photo/text", json=fake, headers=headers())
    assert r.status_code == 422
    no_consent = fake | {"consent": False}
    assert client.post("/v1/photo/text", json=no_consent, headers=headers()).status_code == 422
    assert client.post("/v1/photo/text", json=fake).status_code == 401


def test_a_phone_sized_photo_fits_but_other_bodies_stay_small(client):  # noqa: F811
    """A downscaled phone photo is hundreds of kilobytes once base64-encoded; it must reach
    the OCR handler (the 16 KiB body limit once rejected every real photo)."""
    import random

    noise = bytes(random.Random(1).getrandbits(8) for _ in range(300_000))
    body = {
        "image_base64": base64.b64encode(b"\xff\xd8\xff" + noise).decode(),
        "content_type": "image/jpeg",
        "languages": "bn+en",
        "consent": True,
    }
    r = client.post("/v1/photo/text", json=body, headers=headers())
    # Past the body limit: the handler itself answers (OCR of noise, or not installed here).
    assert r.status_code in {200, 503}, r.text
    too_big = {"image_base64": "A" * 7_200_000, "content_type": "image/jpeg", "consent": True}
    r = client.post("/v1/photo/text", json=too_big, headers=headers())
    assert r.status_code == 422 and "too large" in r.json()["error"]["message"]
    r = client.post("/v1/math/solve", json={"problem": "1" * 20000}, headers=headers())
    assert r.status_code == 422 and "16 KiB" in r.json()["error"]["message"]
