"""Builds the self-authored demonstration textbook: a real PDF plus matching contract fixtures.

    python3 tool/demo_content/build_demo_textbook.py --chromium <path-to-chromium>

Run from apps/mobile. Writes assets/demo/demo_textbook.pdf and assets/demo/demo_textbook.json.

All text here was written for Adhyay's demonstration. It is NOT an NCTB textbook and quotes no
NCTB book. Page text, block spans and citation quotes are derived from the same strings that are
printed into the PDF, and every span is asserted, so the fixture cannot drift from the page.

Offsets are Unicode code points (Python string indices), matching the proposed
`offset_unit: unicode_code_points` in the Phase 0C contract draft.
"""

import argparse
import hashlib
import html
import json
import pathlib
import subprocess
import tempfile

BOOK_ID = "demo-book-light-plants"
EDITION_ID = "demo-edition-2026"
REVISION_ID = "demo-rev-1"
NOTICE_BN = "অধ্যায় প্রকল্পের নিজস্ব রচিত প্রদর্শনী পাঠ। এটি NCTB পাঠ্যবই নয় এবং কোনো NCTB বই থেকে উদ্ধৃত নয়।"
NOTICE_EN = "Self-authored demonstration text written for Adhyay. Not an NCTB textbook; nothing here is quoted from an NCTB book."
BOOK_TITLE = "আলো ও উদ্ভিদ: প্রদর্শনী পাঠ"

BN_DIGITS = str.maketrans("0123456789", "০১২৩৪৫৬৭৮৯")

# Each page: printed label (None for the title page) and ordered blocks (kind, text).
# kind is one of the draft ContentBlock kinds: heading, paragraph, pdf_fallback.
FIGURE_CAPTION = (
    "চিত্র ১.১: পাতায় আলো, পানি ও কার্বন ডাইঅক্সাইড ঢোকে; তৈরি হয় গ্লুকোজ, আর অক্সিজেন বাতাসে বেরিয়ে যায়।"
)
TABLE_TEXT = (
    "সারণি ২.১: উদ্ভিদের অংশ ও তাদের কাজ। "
    "মূল: মাটি থেকে পানি ও খনিজ লবণ শোষণ করে। "
    "কাণ্ড: পানি, খনিজ লবণ ও তৈরি খাদ্য পরিবহন করে। "
    "পাতা: আলোর শক্তি ব্যবহার করে খাদ্য তৈরি করে।"
)
PAGES = [
    {
        "label": None,
        "blocks": [
            ("heading", "আলো ও উদ্ভিদ"),
            ("paragraph", "প্রদর্শনী পাঠ, সপ্তম শ্রেণির উপযোগী নমুনা। প্রদর্শনী সংস্করণ ২০২৬।"),
            ("paragraph", NOTICE_BN),
        ],
    },
    {
        "label": "1",
        "blocks": [
            ("heading", "১.১ পাতা কেন সবুজ"),
            (
                "paragraph",
                "বেশিরভাগ উদ্ভিদের পাতা সবুজ, কারণ পাতার কোষে ক্লোরোফিল নামের একটি রঞ্জক থাকে। "
                "ক্লোরোফিল লাল ও নীল আলো বেশি শোষণ করে এবং সবুজ আলো তুলনামূলক কম শোষণ করে। "
                "তাই পাতা থেকে ফিরে আসা আলোয় সবুজ রং বেশি থাকে।",
            ),
            (
                "paragraph",
                "ক্লোরোফিল থাকে ক্লোরোপ্লাস্ট নামের ছোট অঙ্গাণুর ভেতরে। উদ্ভিদের খাদ্য তৈরির কাজ মূলত এখানেই হয়।",
            ),
        ],
    },
    {
        "label": "2",
        "blocks": [
            ("heading", "১.২ সালোকসংশ্লেষণ"),
            (
                "paragraph",
                "সবুজ উদ্ভিদ আলোর শক্তি ব্যবহার করে পানি ও কার্বন ডাইঅক্সাইড থেকে গ্লুকোজ তৈরি করে। "
                "এই প্রক্রিয়ার নাম সালোকসংশ্লেষণ। এতে অক্সিজেন উৎপন্ন হয় এবং বাতাসে মুক্ত হয়।",
            ),
            (
                "paragraph",
                "সংক্ষেপে লিখলে: 6CO₂ + 6H₂O → C₆H₁₂O₆ + 6O₂ (আলো ও ক্লোরোফিলের উপস্থিতিতে)।",
            ),
            ("pdf_fallback", FIGURE_CAPTION),
        ],
    },
    {
        "label": "3",
        "blocks": [
            ("heading", "১.৩ আলো কম হলে কী হয়"),
            (
                "paragraph",
                "আলো খুব কম হলে সালোকসংশ্লেষণ ধীর হয়ে যায়, আর অন্ধকারে তা প্রায় থেমে যায়। "
                "সূর্যের আলো ছাড়া উপযুক্ত কৃত্রিম আলোতেও উদ্ভিদ খাদ্য তৈরি করতে পারে।",
            ),
            (
                "paragraph",
                "উদ্ভিদ দিন ও রাত সব সময় শ্বসন করে। শ্বসনে গ্লুকোজ ভেঙে শক্তি পাওয়া যায় এবং কার্বন ডাইঅক্সাইড বের হয়।",
            ),
            (
                "paragraph",
                "আলো বাড়ালে সালোকসংশ্লেষণের হার একটি সীমা পর্যন্ত বাড়ে। "
                "এরপর কার্বন ডাইঅক্সাইড বা তাপমাত্রার মতো অন্য কোনো উপাদান হারকে সীমিত করে।",
            ),
        ],
    },
    {
        "label": "4",
        "blocks": [
            ("heading", "২.১ উদ্ভিদের অংশ ও তাদের কাজ"),
            ("pdf_fallback", TABLE_TEXT),
        ],
    },
]

# Chapters and sections: section -> page indices it covers.
CHAPTERS = [
    (
        "demo-ch-1",
        "উদ্ভিদের খাদ্য তৈরি",
        [("demo-sec-1-1", 1), ("demo-sec-1-2", 2), ("demo-sec-1-3", 3)],
    ),
    ("demo-ch-2", "উদ্ভিদের দেহে পরিবহন", [("demo-sec-2-1", 4)]),
]

GLOSSARY = [
    ("ক্লোরোফিল", "পাতার সবুজ রঞ্জক, যা আলো শোষণ করে।"),
    ("সালোকসংশ্লেষণ", "আলোর শক্তি ব্যবহার করে উদ্ভিদের খাদ্য তৈরির প্রক্রিয়া।"),
    ("শ্বসন", "খাদ্য ভেঙে শক্তি পাওয়ার প্রক্রিয়া।"),
]

# Deterministic demo tutor: exact questions -> extractive claims (each an exact sentence of a page).
QUESTIONS = [
    (
        "পাতা সবুজ দেখায় কেন?",
        [
            "বেশিরভাগ উদ্ভিদের পাতা সবুজ, কারণ পাতার কোষে ক্লোরোফিল নামের একটি রঞ্জক থাকে।",
            "ক্লোরোফিল লাল ও নীল আলো বেশি শোষণ করে এবং সবুজ আলো তুলনামূলক কম শোষণ করে।",
        ],
    ),
    (
        "আলো না থাকলে কি উদ্ভিদ খাদ্য তৈরি করতে পারে?",
        [
            "সবুজ উদ্ভিদ আলোর শক্তি ব্যবহার করে পানি ও কার্বন ডাইঅক্সাইড থেকে গ্লুকোজ তৈরি করে।",
            "আলো খুব কম হলে সালোকসংশ্লেষণ ধীর হয়ে যায়, আর অন্ধকারে তা প্রায় থেমে যায়।",
            "উদ্ভিদ দিন ও রাত সব সময় শ্বসন করে।",
        ],
    ),
]
# Shown as a suggestion; the book does not answer it, so the demo tutor abstains.
ABSTAIN_EXAMPLE = "মাশরুম কীভাবে খাদ্য পায়?"


def sha(data: bytes) -> str:
    return hashlib.sha256(data).hexdigest()


def page_text(page) -> str:
    return "\n\n".join(text for _, text in page["blocks"])


def figure_svg() -> str:
    """Inputs and outputs of photosynthesis around a leaf; text labels stay real text."""
    return """
<svg viewBox="0 0 320 190" width="100%" role="img" aria-label="figure 1.1">
  <defs><marker id="a" markerWidth="8" markerHeight="8" refX="7" refY="4" orient="auto">
    <path d="M0,0 L8,4 L0,8 z" fill="#1d2b2e"/></marker></defs>
  <circle cx="44" cy="40" r="20" fill="#e2a72e"/>
  <g stroke="#e2a72e" stroke-width="3" stroke-linecap="round">
    <line x1="44" y1="8" x2="44" y2="14"/><line x1="44" y1="66" x2="44" y2="72"/>
    <line x1="12" y1="40" x2="18" y2="40"/><line x1="70" y1="40" x2="76" y2="40"/>
    <line x1="21" y1="17" x2="26" y2="22"/><line x1="62" y1="58" x2="67" y2="63"/>
    <line x1="67" y1="17" x2="62" y2="22"/><line x1="21" y1="63" x2="26" y2="58"/></g>
  <path d="M120,120 Q150,40 250,70 Q190,150 120,120 Z" fill="#cfe5dd" stroke="#0c6b73" stroke-width="2.5"/>
  <line x1="120" y1="120" x2="248" y2="71" stroke="#0c6b73" stroke-width="1.6"/>
  <line x1="74" y1="56" x2="150" y2="86" stroke="#b07a10" stroke-width="2.2" stroke-dasharray="6 5" marker-end="url(#a)"/>
  <line x1="10" y1="150" x2="122" y2="118" stroke="#1d2b2e" stroke-width="2" marker-end="url(#a)"/>
  <line x1="168" y1="186" x2="168" y2="118" stroke="#3a57a0" stroke-width="2" marker-end="url(#a)"/>
  <line x1="240" y1="86" x2="312" y2="112" stroke="#1d2b2e" stroke-width="2" marker-end="url(#a)"/>
  <text x="86" y="52" font-size="12">আলো</text>
  <text x="12" y="140" font-size="12">CO₂</text>
  <text x="176" y="176" font-size="12">পানি</text>
  <text x="290" y="132" font-size="12">O₂</text>
  <text x="168" y="104" font-size="11">গ্লুকোজ</text>
</svg>"""


def page_html(index: int, page) -> str:
    parts = []
    for kind, text in page["blocks"]:
        esc = html.escape(text)
        if kind == "heading":
            parts.append(f'<h1 class="{"title" if index == 0 else ""}">{esc}</h1>')
        elif kind == "pdf_fallback" and text == FIGURE_CAPTION:
            parts.append(f"<figure>{figure_svg()}<figcaption>{esc}</figcaption></figure>")
        elif kind == "pdf_fallback":
            rows = [r.strip() for r in text.split("। ") if r.strip()]
            caption, rows = rows[0], rows[1:]
            cells = "".join(
                f"<tr><th>{html.escape(r.split(': ')[0])}</th><td>{html.escape(r.split(': ', 1)[1].rstrip('।'))}।</td></tr>"
                for r in rows
            )
            parts.append(f"<table><caption>{html.escape(caption)}।</caption>{cells}</table>")
        else:
            parts.append(f"<p>{esc}</p>")
    label = page["label"]
    footer = f'<div class="folio">{label.translate(BN_DIGITS)}</div>' if label else ""
    running = "" if index == 0 else f'<div class="running">{html.escape(BOOK_TITLE)}</div>'
    return f'<section class="page">{running}{"".join(parts)}{footer}</section>'


def build_html(fonts: pathlib.Path) -> str:
    return f"""<!doctype html><html lang="bn"><head><meta charset="utf-8"><style>
@font-face {{ font-family: Tiro; src: url('{(fonts / "TiroBangla.ttf").as_uri()}'); }}
@font-face {{ font-family: Noto; src: url('{(fonts / "NotoSansBengali.ttf").as_uri()}'); }}
@font-face {{ font-family: Inter; src: url('{(fonts / "Inter.ttf").as_uri()}'); }}
@page {{ size: 148mm 210mm; margin: 0; }}
body {{ margin: 0; font-family: Tiro, Inter, serif; color: #1d2b2e; }}
.page {{ position: relative; box-sizing: border-box; width: 148mm; height: 210mm; padding: 18mm 14mm 16mm;
  page-break-after: always; background: #fbfaf5; }}
.running {{ position: absolute; top: 8mm; left: 14mm; right: 14mm; font: 9pt Noto; color: #5b6b6d;
  border-bottom: 0.3mm solid #c9d4cb; padding-bottom: 1.5mm; }}
.folio {{ position: absolute; bottom: 8mm; left: 0; right: 0; text-align: center; font: 10pt Noto; color: #5b6b6d; }}
h1 {{ font: 17pt Tiro; margin: 0 0 5mm; color: #0a5d64; }}
h1.title {{ font-size: 26pt; margin-top: 40mm; }}
p {{ font-size: 12pt; line-height: 1.75; margin: 0 0 4mm; text-align: justify; }}
figure {{ margin: 4mm 0; }} figure svg text {{ font-family: Noto, Inter; fill: #1d2b2e; }}
figcaption {{ font: 9.5pt Noto; color: #3d4d50; margin-top: 2mm; }}
table {{ border-collapse: collapse; width: 100%; font-size: 11pt; }}
caption {{ font: 10pt Noto; text-align: left; margin-bottom: 2mm; color: #3d4d50; }}
th, td {{ border: 0.3mm solid #9fb0ab; padding: 2.5mm; vertical-align: top; text-align: left; }}
th {{ width: 22%; background: #e3ece6; font-family: Noto; font-weight: 600; }}
</style></head><body>{"".join(page_html(i, p) for i, p in enumerate(PAGES))}</body></html>"""


def find_span(text: str, quote: str) -> tuple[int, int]:
    start = text.find(quote)
    assert start >= 0, f"quote not on page: {quote}"
    assert text.find(quote, start + 1) < 0, f"quote appears twice: {quote}"
    return start, start + len(quote)


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument("--chromium", required=True)
    args = parser.parse_args()

    root = pathlib.Path.cwd()
    out = root / "assets" / "demo"
    out.mkdir(parents=True, exist_ok=True)
    pdf_path = out / "demo_textbook.pdf"
    with tempfile.TemporaryDirectory() as tmp:
        source = pathlib.Path(tmp) / "book.html"
        source.write_text(build_html(root / "assets" / "fonts"), encoding="utf-8")
        subprocess.run(
            [
                args.chromium,
                "--headless",
                "--disable-gpu",
                "--no-pdf-header-footer",
                f"--print-to-pdf={pdf_path}",
                source.as_uri(),
            ],
            check=True,
            capture_output=True,
        )
    pdf = pdf_path.read_bytes()
    pdf_sha = sha(pdf)

    pages, citations, sections, chapters = [], {}, [], []
    page_ids = [f"demo-page-{i}" for i in range(len(PAGES))]

    def citation(cid, page_index, quote, chunk):
        text = page_text(PAGES[page_index])
        start, end = find_span(text, quote)
        assert text[start:end] == quote
        return {
            "id": cid,
            "source_chunk_id": chunk,
            "source_page_id": page_ids[page_index],
            "book_id": BOOK_ID,
            "edition_id": EDITION_ID,
            "source_sha256": pdf_sha,
            "page_text_sha256": sha(text.encode("utf-8")),
            "pdf_page_index": page_index,
            "printed_page_label": PAGES[page_index]["label"],
            "span_start": start,
            "span_end": end,
            "quote": quote,
            "verification_status": "verified_excerpt",
            # Proposed Phase 0C fields (draft, not yet in contract 1.0.0-draft.1).
            "revision_id": REVISION_ID,
            "offset_unit": "unicode_code_points",
            "highlight_mode": "text_span_beside_pdf",
        }

    for i, page in enumerate(PAGES):
        text = page_text(page)
        pages.append(
            {
                "id": page_ids[i],
                "book_id": BOOK_ID,
                "edition_id": EDITION_ID,
                "source_kind": "synthetic_fixture",
                "pdf_page_index": i,
                "printed_page_label": page["label"],
                "original_text": text,
                "text_sha256": sha(text.encode("utf-8")),
                "source_sha256": pdf_sha,
                "origin_url": None,
                "provenance_status": "mock",
                "revision_id": REVISION_ID,
                "offset_unit": "unicode_code_points",
                "representation": "structured"
                if any(k != "pdf_fallback" for k, _ in page["blocks"][1:])
                else "pdf_fallback",
                "extraction_method": "authored_with_pdf",
                "extraction_confidence": 1.0,
            }
        )

    for order, (chapter_id, title, secs) in enumerate(CHAPTERS):
        chapters.append(
            {
                "id": chapter_id,
                "book_id": BOOK_ID,
                "title": title,
                "order": order,
                "mapping_status": "mock",
                "revision_id": REVISION_ID,
            }
        )
        for section_id, page_index in secs:
            blocks = []
            for b, (kind, text) in enumerate(PAGES[page_index]["blocks"]):
                block_id = f"{section_id}-b{b}"
                cid = f"demo-cit-{block_id}"
                citations[cid] = citation(cid, page_index, text, block_id)
                start, end = citations[cid]["span_start"], citations[cid]["span_end"]
                blocks.append(
                    {
                        "id": block_id,
                        "order": b,
                        "kind": kind,
                        "text": text,
                        "source_page_id": page_ids[page_index],
                        "span_start": start,
                        "span_end": end,
                        "citation_id": cid,
                    }
                )
            sections.append(
                {
                    "id": section_id,
                    "chapter_id": chapter_id,
                    "title": PAGES[page_index]["blocks"][0][1],
                    "source_page_ids": [page_ids[page_index]],
                    "revision_id": REVISION_ID,
                    "blocks": blocks,
                }
            )

    def sentence_page(sentence):
        hits = [i for i, p in enumerate(PAGES) if sentence in page_text(p)]
        assert len(hits) == 1, sentence
        return hits[0]

    tutor = []
    for q, (question, claims) in enumerate(QUESTIONS):
        answer_citations, answer_claims = [], []
        for c, sentence in enumerate(claims):
            cid = f"demo-cit-q{q + 1}-{c + 1}"
            cit = citation(cid, sentence_page(sentence), sentence, f"demo-q{q + 1}")
            answer_citations.append(cit)
            answer_claims.append(
                {"text": sentence, "citation_ids": [cid], "support_status": "excerpt_only"}
            )
        tutor.append(
            {
                "question": question,
                "answer": {
                    "answer_status": "grounded",
                    "text": " ".join(claims),
                    "claims": answer_claims,
                    "citations": answer_citations,
                    "limitations": [],
                },
            }
        )

    bundle = {
        "status": "mock",
        "contract_version": "1.0.0-draft.1",
        "notice": {"bn": NOTICE_BN, "en": NOTICE_EN},
        "subject": {
            "id": "demo-subject-science",
            "title": "বিজ্ঞান (প্রদর্শনী)",
            "provenance_status": "mock",
        },
        "book": {
            "id": BOOK_ID,
            "subject_id": "demo-subject-science",
            "title": BOOK_TITLE,
            "edition_id": EDITION_ID,
            "edition_year": 2026,
            "grades": [7],
            "medium": "bangla",
            "track": "general_secondary",
            "origin_url": None,
            "source_sha256": pdf_sha,
            "provenance_status": "mock",
            "rights_status": "synthetic",
            "ingestion_status": "mock",
            "pdf_page_count": len(PAGES),
            "revision_id": REVISION_ID,
        },
        "chapters": chapters,
        "sections": sections,
        "pages": pages,
        "citations": sorted(citations.values(), key=lambda c: c["id"]),
        # Client-side proposals, not in the contract: glossary and the demo question catalogue.
        "glossary": [{"term": t, "definition": d} for t, d in GLOSSARY],
        "tutor": {
            "questions": tutor,
            "suggestions": [q for q, _ in QUESTIONS] + [ABSTAIN_EXAMPLE],
            "not_found": {
                "answer_status": "not_found",
                "text": "যাচাই করা পাঠ্যসূত্র পাওয়া যায়নি।",
                "claims": [],
                "citations": [],
                "limitations": ["প্রদর্শনী বইয়ে এই প্রশ্নের উত্তর নেই।"],
            },
        },
    }
    (out / "demo_textbook.json").write_text(
        json.dumps(bundle, ensure_ascii=False, indent=1) + "\n", encoding="utf-8"
    )
    print(
        f"pdf {len(pdf)} bytes sha256 {pdf_sha}; {len(pages)} pages, {len(sections)} sections, "
        f"{len(citations)} block citations, {len(tutor)} tutor answers"
    )


if __name__ == "__main__":
    main()
