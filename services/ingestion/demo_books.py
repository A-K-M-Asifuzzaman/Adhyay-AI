"""Self-authored demonstration books for the instructor demo (no NCTB content).

    python -m services.ingestion.demo_books --database-url URL --blob-dir DIR

Builds two books, English and Bangla, from the self-authored evaluation passages (one topic
per page, chapters Science and Mathematics), renders each page to a PDF with the app's
bundled OFL fonts, and stores them as approved demonstration content. Every page carries a
"DEMONSTRATION CONTENT - self-authored, not NCTB" banner. Stored page text is exactly the
authored text (text_source "authored"). Idempotent: an existing book is left as it is.
"""

import argparse
import io
import json
from pathlib import Path

from sqlalchemy.orm import Session

from services.api import catalog, rights, sources  # noqa: F401  (catalog registers grades)
from services.api.sources import (
    SELF_AUTHORED,
    BlockRow,
    ChapterRow,
    PageRow,
    RevisionRow,
    digest,
    store_blob,
)

EVAL = Path(__file__).parent / "eval"
FONTS = Path(__file__).parents[2] / "apps/mobile/assets/fonts"
EDITION = "demo-original-2026"
MATHS = ("fractions", "area", "percent")
TITLES = {
    "en": {
        "water-cycle": "The water cycle",
        "photosynthesis": "Photosynthesis",
        "states-of-matter": "States of matter",
        "lever": "The lever",
        "magnet": "Magnets",
        "food-chain": "Food chains",
        "heart": "The heart",
        "digestion": "Digestion",
        "solar-system": "The solar system",
        "fractions": "Fractions",
        "friction": "Friction",
        "soil": "Soil",
        "rainbow": "Rainbows",
        "circuit": "Electric circuits",
        "germination": "Germination",
        "sound": "Sound",
        "vitamin-c": "Vitamin C",
        "earthquake": "Earthquakes",
        "acid-base": "Acids and bases",
        "forest": "Forests",
        "volcano": "Volcanoes",
        "tides": "Tides",
        "lungs": "The lungs",
        "area": "Area and perimeter",
        "percent": "Percentages",
        "flood": "Floods",
        "germs": "Germs",
        "pulley": "The pulley",
        "electricity-saving": "Saving electricity",
    },
    "bn": {
        "water-cycle": "পানিচক্র",
        "photosynthesis": "সালোকসংশ্লেষণ",
        "states-of-matter": "পদার্থের অবস্থা",
        "lever": "লিভার",
        "magnet": "চুম্বক",
        "food-chain": "খাদ্যশৃঙ্খল",
        "heart": "হৃৎপিণ্ড",
        "digestion": "পরিপাক",
        "solar-system": "সৌরজগৎ",
        "fractions": "ভগ্নাংশ",
        "friction": "ঘর্ষণ",
        "soil": "মাটি",
        "rainbow": "রংধনু",
        "circuit": "বৈদ্যুতিক বর্তনী",
        "germination": "অঙ্কুরোদ্গম",
        "sound": "শব্দ",
        "vitamin-c": "ভিটামিন সি",
        "earthquake": "ভূমিকম্প",
        "acid-base": "এসিড ও ক্ষার",
        "forest": "বন",
        "volcano": "আগ্নেয়গিরি",
        "tides": "জোয়ার-ভাটা",
        "lungs": "ফুসফুস",
        "area": "ক্ষেত্রফল ও পরিসীমা",
        "percent": "শতকরা",
        "flood": "বন্যা",
        "germs": "জীবাণু",
        "pulley": "কপিকল",
        "electricity-saving": "বিদ্যুৎ সাশ্রয়",
    },
}
BOOK = {
    "en": (
        "demo-selfauthored-en",
        "english",
        "DEMONSTRATION CONTENT - Science and Maths (self-authored, not NCTB)",
    ),
    "bn": (
        "demo-selfauthored-bn",
        "bangla",
        "DEMONSTRATION CONTENT - বিজ্ঞান ও গণিত (স্ব-রচিত, NCTB নয়)",
    ),
}
BANNER = {
    "en": "DEMONSTRATION CONTENT - self-authored, not NCTB",
    "bn": "DEMONSTRATION CONTENT - স্ব-রচিত, NCTB নয়",
}


def pages_for(lang: str) -> list[dict]:
    """Science topics first, then Mathematics; printed page n = PDF page n (1-based)."""
    passages = [
        p
        for f in ("phase-a", "phase-b1")
        for p in json.loads((EVAL / f / "corpus.json").read_text())["passages"]
        if p["lang"] == lang
    ]
    ordered = [p for p in passages if p["topic"] not in MATHS] + [
        p for p in passages if p["topic"] in MATHS
    ]
    out = []
    for i, p in enumerate(ordered):
        title = TITLES[lang][p["topic"]]
        out.append(
            {
                "index": i,
                "topic": p["topic"],
                "chapter": "maths" if p["topic"] in MATHS else "science",
                "title": title,
                "text": f"{title}\n\n{p['text']}",
            }
        )
    return out


def render_pdf(lang: str, pages: list[dict]) -> bytes:
    from PIL import Image, ImageDraw, ImageFont

    face = "NotoSansBengali.ttf" if lang == "bn" else "Inter.ttf"
    body = ImageFont.truetype(str(FONTS / face), 30)
    head = ImageFont.truetype(str(FONTS / face), 40)
    small = ImageFont.truetype(str(FONTS / "NotoSansBengali.ttf"), 22)
    images = []
    for p in pages:
        image = Image.new("RGB", (1240, 1754), "white")
        draw = ImageDraw.Draw(image)
        draw.rectangle((0, 0, 1240, 60), fill=(255, 228, 174))
        draw.text((40, 16), BANNER[lang], font=small, fill=(22, 17, 58))
        draw.text((1160, 16), str(p["index"] + 1), font=small, fill=(22, 17, 58))
        draw.text((80, 120), p["title"], font=head, fill=(22, 17, 58))
        y, line = 220, ""
        for word in p["text"].split("\n\n", 1)[1].split():
            trial = f"{line} {word}".strip()
            if draw.textlength(trial, font=body) > 1080:
                draw.text((80, y), line, font=body, fill=(22, 17, 58))
                y, line = y + 52, word
            else:
                line = trial
        draw.text((80, y), line, font=body, fill=(22, 17, 58))
        images.append(image)
    out = io.BytesIO()
    images[0].save(out, "PDF", save_all=True, append_images=images[1:], resolution=150)
    return out.getvalue()


def build(db: Session, lang: str) -> dict:
    book_id, medium, title = BOOK[lang]
    pages = pages_for(lang)
    pdf = render_pdf(lang, pages)
    existing = db.query(RevisionRow).filter(RevisionRow.book_id == book_id).first()
    if existing:
        return {"book_id": book_id, "revision_id": existing.id, "status": "already present"}
    sha = store_blob(pdf)
    rev = f"{book_id}-{sha[:12]}"
    db.add(
        RevisionRow(
            id=rev,
            book_id=book_id,
            edition_id=EDITION,
            grade_id="grade-6",
            subject_id="demo-science-maths",
            subject_title=title,
            title=title,
            medium=medium,
            source_sha256=sha,
            pdf_page_count=len(pages),
            pdf_bytes=None,
            pdf_store="blob",
            source_kind="synthetic_fixture",
            text_source="authored",
            origin_url=None,
            approved=True,
            **SELF_AUTHORED,
        )
    )
    db.flush()
    rights.self_authored(db, book_id, sha)
    names = {"science": ("Science", "বিজ্ঞান"), "maths": ("Mathematics", "গণিত")}
    for ordinal, key in enumerate(("science", "maths")):
        db.add(
            ChapterRow(
                id=f"{rev}-{key}", revision_id=rev, title=names[key][lang == "bn"], ordinal=ordinal
            )
        )
    db.flush()
    for p in pages:
        page_id = f"{rev}-p{p['index']}"
        db.add(
            PageRow(
                id=page_id,
                chapter_id=f"{rev}-{p['chapter']}",
                revision_id=rev,
                section_id=f"{rev}-s{p['index']}",
                section_title=p["title"],
                pdf_page_index=p["index"],
                printed_page_label=str(p["index"] + 1),
                original_text=p["text"],
                text_sha256=digest(p["text"]),
                extraction_method="self-authored source text",
                confidence=None,
                representation="structured",
            )
        )
        db.flush()
        cut = len(p["title"])
        body_start = p["text"].index("\n\n") + 2
        for ordinal, (kind, s, e) in enumerate(
            (("heading", 0, cut), ("paragraph", body_start, len(p["text"])))
        ):
            db.add(
                BlockRow(
                    id=f"{page_id}-b{ordinal}",
                    page_id=page_id,
                    ordinal=ordinal,
                    kind=kind,
                    span_start=s,
                    span_end=e,
                    citation_id=f"{page_id}-c{ordinal}",
                )
            )
    db.flush()
    return {"book_id": book_id, "revision_id": rev, "pages": len(pages), "status": "created"}


def main(argv=None) -> None:
    from services.api.db import make_sessions

    p = argparse.ArgumentParser(prog="services.ingestion.demo_books")
    p.add_argument("--database-url", required=True)
    p.add_argument("--blob-dir", type=Path, required=True)
    a = p.parse_args(argv)
    sources.BLOB_DIR = a.blob_dir
    with make_sessions(a.database_url)() as db, db.begin():
        built = [build(db, lang) for lang in ("en", "bn")]
        from services.ingestion import question_bank

        bank = question_bank.load(db)  # F-04 practice for both books
        print(json.dumps({"books": built, "question_bank": bank}, ensure_ascii=False, indent=1))


if __name__ == "__main__":
    main()
