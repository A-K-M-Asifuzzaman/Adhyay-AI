"""F-03: build the 60 synthetic photo-question test images (deterministic, self-authored).

    python -m scripts.eval.f03_vision_set --out DIR

Every image renders a self-authored question (from the demonstration books' topics) and then
simulates how a phone photo degrades it: paper tint, uneven light, noise, perspective, blur,
rotation, low light, tight crops and JPEG compression. There are no real photographs, no
real handwriting (the "handwritten" category uses handwriting-style fonts with jitter), no
learner data and no NCTB pages. The manifest (docs/v2/f03/vision-set.jsonl) holds each
image's exact reference transcription and, for maths, the expected answer.
"""

import argparse
import json
import random
from pathlib import Path

from PIL import Image, ImageDraw, ImageEnhance, ImageFilter, ImageFont

MANIFEST = Path("docs/v2/f03/vision-set.jsonl")
F = "/System/Library/Fonts/"
S = F + "Supplemental/"
FONTS = {
    "bn": (F + "KohinoorBangla.ttc", 0),
    "bn2": (S + "Bangla Sangam MN.ttc", 0),
    "en": (S + "Times New Roman.ttf", 0),
    "en2": (S + "Arial.ttf", 0),
    "en3": (S + "Georgia.ttf", 0),
    "hand1": (S + "Bradley Hand Bold.ttf", 0),
    "hand2": (F + "Noteworthy.ttc", 0),
    "hand3": (S + "ChalkboardSE.ttc", 0),
    "hand4": (F + "MarkerFelt.ttc", 0),
}

# (category, lines as (text, font)), maths answer or None, expected page or None)
ITEMS = [
    ("printed_bn", [("পাতার কোন রঞ্জক সূর্যের আলো থেকে শক্তি গ্রহণ করে?", "bn")], None, "2"),
    ("printed_bn", [("হৃৎপিণ্ডের কয়টি প্রকোষ্ঠ আছে? নামগুলো লেখো।", "bn2")], None, "7"),
    ("printed_bn", [("বেলে মাটি ও এঁটেল মাটির মধ্যে পার্থক্য কী?", "bn")], None, "11"),
    ("printed_bn", [("চুম্বক কোন কোন ধাতুকে আকর্ষণ করে?", "bn2")], None, "5"),
    ("printed_bn", [("ভূমিকম্পের উপকেন্দ্র কাকে বলে?", "bn")], None, "17"),
    ("printed_bn", [("জীবাণু কীভাবে ছড়ায়? দুটি উপায় লেখো।", "bn2")], None, "24"),
    ("printed_en", [("What is the job of chlorophyll in a leaf?", "en")], None, "2"),
    (
        "printed_en",
        [("Name the three states of matter and give", "en2"), ("one example of each.", "en2")],
        None,
        "3",
    ),
    ("printed_en", [("Why does a ball rolling on grass slow down?", "en3")], None, "10"),
    ("printed_en", [("Which planet is the largest in the solar system?", "en")], None, "9"),
    ("printed_en", [("What causes high tide and low tide?", "en2")], None, "21"),
    (
        "printed_en",
        [("How does washing hands with soap stop germs", "en3"), ("from spreading?", "en3")],
        None,
        "24",
    ),
    ("mixed", [("নিচের প্রশ্নের উত্তর দাও:", "bn"), ("What is photosynthesis?", "en")], None, "2"),
    ("mixed", [("Copper কেন বৈদ্যুতিক তারে ব্যবহার করা হয়?", "bn")], None, "13"),
    ("mixed", [("সমাধান করো:", "bn"), ("3x + 5 = 20", "en2")], "x = 5", None),
    ("mixed", [("Litmus paper দিয়ে এসিড ও ক্ষার কীভাবে চেনা যায়?", "bn2")], None, "18"),
    ("mixed", [("মান নির্ণয় করো:", "bn"), ("1/2 + 1/4", "en2")], "3/4", None),
    ("mixed", [("Food chain-এ producer কে?", "bn")], None, "6"),
    ("maths", [("2x + 3 = 11", "en2")], "x = 4", None),
    ("maths", [("3/4 + 1/8", "en")], "7/8", None),
    ("maths", [("x² − 5x + 6 = 0", "en2")], "x = 2, x = 3", None),
    ("maths", [("২০০ এর ১৫% কত?", "bn")], "30", None),
    ("maths", [("2 × (8 + 5)", "en3")], "26", None),
    ("maths", [("48 ÷ 6 − 3", "en2")], "5", None),
    ("handwritten", [("What is evaporation?", "hand1")], None, "1"),
    ("handwritten", [("Solve: 5x - 7 = 18", "hand2")], "x = 5", None),
    ("handwritten", [("Why do we need to save electricity?", "hand3")], None, "26"),
    ("handwritten", [("বাষ্পীভবন কাকে বলে?", "bn2")], None, "1"),
    ("handwritten", [("What is 20% of 150?", "hand4")], "30", None),
    ("handwritten", [("ঘর্ষণ কীভাবে উপকারী?", "bn")], None, "10"),
    ("rotated", [("What is a lever? Give two examples.", "en")], None, "4"),
    ("rotated", [("শব্দ কীভাবে উৎপন্ন হয়?", "bn")], None, "15"),
    ("rotated", [("Simplify: 7 + 3 × 4", "en2")], "19", None),
    ("rotated", [("রংধনুর সাতটি রঙের নাম লেখো।", "bn2")], None, "12"),
    ("rotated", [("What do decomposers do?", "en3")], None, "6"),
    ("rotated", [("১/৫ + ২/৫ = ?", "bn")], "3/5", None),
    ("low_light", [("What is condensation?", "en")], None, "1"),
    ("low_light", [("ফুসফুসে কোন গ্যাস রক্তে যায়?", "bn")], None, "22"),
    ("low_light", [("Find the area of a rectangle 9 m long and 4 m wide.", "en2")], "36", "28"),
    ("low_light", [("Why is loamy soil good for crops?", "en3")], None, "11"),
    ("low_light", [("৪x = ২৮", "bn")], "x = 7", None),
    ("low_light", [("Where is most food digested?", "en")], None, "8"),
    ("blurred", [("What is germination?", "en")], None, "14"),
    ("blurred", [("সুন্দরবন কেন গুরুত্বপূর্ণ?", "bn")], None, "19"),
    ("blurred", [("6 × 7 − 12", "en2")], "30", None),
    ("blurred", [("Why is there no sound on the Moon?", "en3")], None, "15"),
    ("blurred", [("আগ্নেয়গিরি থেকে বের হওয়া ম্যাগমাকে কী বলে?", "bn2")], None, "20"),
    ("blurred", [("2/3 + 1/6", "en")], "5/6", None),
    ("cropped", [("What does a compass show?", "en")], None, "5"),
    ("cropped", [("বন্যার দুটি ক্ষতিকর প্রভাব লেখো।", "bn")], None, "23"),
    ("cropped", [("x + 9 = 15", "en2")], "x = 6", None),
    ("cropped", [("How do arteries and veins differ?", "en3")], None, "7"),
    ("cropped", [("ভিটামিন সি-র অভাবে কোন রোগ হয়?", "bn2")], None, "16"),
    ("cropped", [("What is 25% of 80?", "en")], "20", None),
    (
        "table",
        [
            ("Rectangle | Length | Breadth", "en2"),
            ("A | 8 m | 5 m", "en2"),
            ("Find the area of rectangle A.", "en2"),
        ],
        "40",
        "28",
    ),
    (
        "table",
        [
            ("প্রাণী | খাদ্য", "bn"),
            ("ঘাসফড়িং | ঘাস", "bn"),
            ("ব্যাঙ | ঘাসফড়িং", "bn"),
            ("কে প্রথম স্তরের খাদক?", "bn"),
        ],
        None,
        "6",
    ),
    (
        "table",
        [
            ("Student | Present | Absent", "en"),
            ("Class 6 | 30 | 10", "en"),
            ("What percentage is absent?", "en"),
        ],
        "25%",
        "29",
    ),
    (
        "diagram",
        [("Cell → Switch → Bulb", "en2"), ("What happens when the switch is open?", "en2")],
        None,
        "13",
    ),
    ("diagram", [("সূর্য → বাষ্প → মেঘ → বৃষ্টি", "bn"), ("এই চক্রের নাম কী?", "bn")], None, "1"),
    (
        "diagram",
        [("Grass → Grasshopper → Frog → Snake", "en3"), ("Which is the tertiary consumer?", "en3")],
        None,
        "6",
    ),
]


def reference(lines) -> str:
    return "\n".join(text for text, _ in lines)


def render(lines, category: str, rng: random.Random) -> Image.Image:
    size = 54 if category not in ("table", "diagram") else 46
    width, height = 1600, 1200
    paper = tuple(rng.randint(228, 248) for _ in range(3))
    img = Image.new("RGB", (width, height), paper)
    d = ImageDraw.Draw(img)
    hand = category == "handwritten"
    y = 360 - 40 * len(lines)
    if category == "cropped":  # half-cut neighbouring lines above and below the question
        face = ImageFont.truetype(FONTS["en"][0], size)
        d.text(
            (90, y - 105),
            "Exercise 3.2 (continued from the previous page)",
            fill=(60, 60, 60),
            font=face,
        )
    for text, font in lines:
        path, index = FONTS[font]
        face = ImageFont.truetype(path, size + (8 if hand else 0), index=index)
        x = 90
        if category == "table" and "|" in text:
            cells = [c.strip() for c in text.split("|")]
            for i, cell in enumerate(cells):
                d.text((x + i * 480, y), cell, fill=(20, 20, 20), font=face)
                d.rectangle(
                    (x + i * 480 - 20, y - 15, x + (i + 1) * 480 - 30, y + 85),
                    outline=(40, 40, 40),
                    width=2,
                )
            y += 100
            continue
        if hand:  # per-glyph jitter: a crude stand-in for handwriting
            # Bangla is jittered per word: drawing single glyphs would break its conjuncts.
            bangla = any("\u0980" <= ch <= "\u09ff" for ch in text)
            units = [w + " " for w in text.split(" ")] if bangla else list(text)
            for unit in units:
                d.text((x, y + rng.randint(-4, 4)), unit, fill=(25, 35, 110), font=face)
                x += d.textlength(unit, font=face) + rng.randint(-1, 2 if not bangla else 8)
        elif category == "diagram" and "→" in text:
            parts = [p.strip() for p in text.split("→")]
            for i, part in enumerate(parts):
                w = d.textlength(part, font=face)
                d.rounded_rectangle(
                    (x - 15, y - 12, x + w + 15, y + 75), 14, outline=(30, 30, 30), width=3
                )
                d.text((x, y), part, fill=(20, 20, 20), font=face)
                x += w + 40
                if i < len(parts) - 1:
                    d.line((x - 10, y + 30, x + 40, y + 30), fill=(30, 30, 30), width=4)
                    d.polygon(
                        [(x + 40, y + 18), (x + 58, y + 30), (x + 40, y + 42)], fill=(30, 30, 30)
                    )
                    x += 80
        else:
            d.text((x, y), text, fill=(20, 20, 20), font=face)
        y += 110 if category != "diagram" else 140
    top = 360 - 40 * len(lines)
    if category == "cropped":
        face = ImageFont.truetype(FONTS["en"][0], size)
        d.text(
            (90, y + 10),
            "4. Write two sentences about the topic above.",
            fill=(60, 60, 60),
            font=face,
        )
        img = img.crop((40, top - 70, width - rng.randint(200, 420), y + 45))
    else:  # framed on the question, as a learner would photograph it
        img = img.crop(
            (0, max(0, top - rng.randint(120, 220)), width, min(height, y + rng.randint(140, 260)))
        )
    # Uneven light: a horizontal shading gradient.
    shade = Image.linear_gradient("L").rotate(rng.choice([0, 90, 180, 270])).resize(img.size)
    img = Image.composite(img, ImageEnhance.Brightness(img).enhance(0.82), shade)
    img = img.filter(ImageFilter.GaussianBlur(0.6))
    return img


def degrade(img: Image.Image, category: str, n: int, rng: random.Random) -> Image.Image:
    if category == "rotated":
        img = img.rotate([7, -11, 90, 15, 180, -6][n], expand=True, fillcolor=(90, 80, 70))
    elif category == "low_light":
        img = ImageEnhance.Brightness(img).enhance(0.38 + 0.04 * n)
        img = ImageEnhance.Contrast(img).enhance(0.7)
    elif category == "blurred":
        img = img.filter(ImageFilter.GaussianBlur(1.8 + 0.5 * n))
    # Sensor noise on every photo.
    noise = Image.effect_noise(img.size, 18 if category == "low_light" else 9).convert("RGB")
    img = Image.blend(img, noise, 0.08 if category == "low_light" else 0.04)
    # Slight perspective (keystone) as from a hand-held phone.
    w, h = img.size
    k = rng.randint(10, 40)
    img = img.transform(
        (w, h), Image.Transform.QUAD, (k, 0, 0, h, w, h, w - k, 0), Image.Resampling.BICUBIC
    )
    return img


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--out", required=True)
    out = Path(ap.parse_args().out)
    out.mkdir(parents=True, exist_ok=True)
    rows, seen = [], {}
    for category, lines, answer, page in ITEMS:
        n = seen[category] = seen.get(category, -1) + 1
        rng = random.Random(f"{category}-{n}")
        name = f"{category}-{n + 1}.jpg"
        img = degrade(render(lines, category, rng), category, n, rng)
        img.convert("RGB").save(out / name, "JPEG", quality=82)
        scripts = {"bn" if any("ঀ" <= ch <= "৿" for ch in t) else "en" for t, _ in lines}
        rows.append({"id": name.removesuffix(".jpg"), "file": name, "category": category,
                     "script": "+".join(sorted(scripts)), "reference": reference(lines),
                     "maths_answer": answer, "expected_page": page,
                     "provenance": "synthetic render of a self-authored question; simulated camera effects"})  # fmt: skip
    MANIFEST.write_text("".join(json.dumps(r, ensure_ascii=False) + "\n" for r in rows))
    print(len(rows), "images")


if __name__ == "__main__":
    main()
