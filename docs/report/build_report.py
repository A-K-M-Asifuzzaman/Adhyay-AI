"""Build the CSE 464 final report: figures, editable DOCX and review PDF.

    python3 docs/report/build_report.py

Inputs: REPORT.md (the editable source), docs/data-model.md (Mermaid, generated from
the migrated models), device screenshots in docs/screenshots/.
Outputs (next to this script): figures/*.png, Adhyay-CSE464-Final-Report.docx, .pdf.
Needs: pandoc, WeasyPrint, Pillow with libraqm. Fonts come from apps/mobile/assets/fonts.
"""

import os
import re
import subprocess
from pathlib import Path

from PIL import Image, ImageDraw, ImageFont

HERE = Path(__file__).parent
ROOT = HERE.parents[1]
FONTS = ROOT / "apps/mobile/assets/fonts"
FIG = HERE / "figures"
# Aurora Forest (docs/design/figma/tokens/aurora-forest.tokens.json, Day).
INK, HERO, CANVAS, MARIGOLD, LINE = "#0D241B", "#0B3A2C", "#E7F0EA", "#E2B45C", "#5B7869"


def font(size, weight=400, face="Inter"):
    f = ImageFont.truetype(str(FONTS / f"{face}.ttf"), size, layout_engine=ImageFont.Layout.RAQM)
    axes = f.get_variation_axes()
    names = [a["name"] if isinstance(a["name"], str) else a["name"].decode() for a in axes]
    f.set_variation_by_axes(
        [weight if n.lower() == "weight" else a["default"] for n, a in zip(names, axes)]
    )
    return f


def er_diagram():
    text = (ROOT / "docs/data-model.md").read_text()
    src = re.search(r"```mermaid\n(.*?)```", text, re.S)[1]
    entities = {
        name: re.findall(r"^\s+(\w+) (\w+)( [A-Z,]+)?", body, re.M)
        for name, body in re.findall(r"^\s+(\w+) \{\n(.*?)\n\s+\}", src, re.S | re.M)
    }
    rels = re.findall(r"^\s+(\w+) \|\|--o\{ (\w+) :", src, re.M)
    columns = [
        ["grades", "source_revisions", "source_chapters", "source_pages", "source_blocks"],
        ["tutor_sessions", "tutor_turns", "learning_events"],
        ["practice_questions", "practice_assessments", "practice_attempts", "practice_answers"],
    ]
    placed = {n for c in columns for n in c}
    columns.append([])
    rows = lambda col: sum(len(entities[n]) + 3 for n in col)  # noqa: E731
    # Tables outside the three groups go, largest first, to whichever column is shortest.
    for n in sorted((n for n in entities if n not in placed), key=lambda n: -len(entities[n])):
        min(columns, key=rows).append(n)
    title, body, small = font(26, 700), font(19), font(16)
    box_w, row_h, gap_x, gap_y, pad = 520, 26, 160, 50, 14
    boxes, x = {}, 40
    for col in columns:
        y = 40
        for name in col:
            h = 44 + row_h * len(entities[name]) + pad
            boxes[name] = (x, y, x + box_w, y + h)
            y += h + gap_y
        x += box_w + gap_x
    width = x - gap_x + 40
    height = max(b[3] for b in boxes.values()) + 40
    img = Image.new("RGB", (width, height), "white")
    d = ImageDraw.Draw(img)
    for parent, child in rels:  # one-to-many: line from parent's right/left edge to child
        a, b = boxes[parent], boxes[child]
        ay, by = (a[1] + a[3]) // 2, (b[1] + b[3]) // 2
        if a[0] == b[0]:  # same column: route along the right edge
            xr = a[2] + 24 + 10 * (list(boxes).index(child) % 5)
            d.line([(a[2], ay), (xr, ay), (xr, b[1] + 22), (b[2], b[1] + 22)], fill=LINE, width=3)
            end = (b[2], b[1] + 22)
            d.polygon([end, (end[0] + 12, end[1] - 7), (end[0] + 12, end[1] + 7)], fill=LINE)
        else:
            sx, ex = (a[2], b[0]) if a[0] < b[0] else (a[0], b[2])
            d.line(
                [(sx, ay), ((sx + ex) // 2, ay), ((sx + ex) // 2, by), (ex, by)], fill=LINE, width=3
            )
            dx = -12 if ex > sx else 12
            d.polygon([(ex, by), (ex + dx, by - 7), (ex + dx, by + 7)], fill=LINE)
    for name, (x0, y0, x1, y1) in boxes.items():
        d.rounded_rectangle((x0 + 5, y0 + 5, x1 + 5, y1 + 5), 14, fill=INK)
        d.rounded_rectangle((x0, y0, x1, y1), 14, fill="white", outline=INK, width=2)
        d.rounded_rectangle((x0, y0, x1, y0 + 44), 14, fill=HERO)
        d.rectangle((x0, y0 + 30, x1, y0 + 44), fill=HERO)
        d.text((x0 + pad, y0 + 8), name, font=title, fill="white")
        for i, (typ, field, keys) in enumerate(entities[name]):
            yy = y0 + 52 + i * row_h
            d.text((x0 + pad, yy), field, font=body, fill=INK)
            d.text((x0 + 300, yy), typ, font=small, fill=LINE)
            if keys:
                d.text((x1 - pad - 60, yy), keys.strip(), font=small, fill="#B23A0E")
    d.text(
        (40, height - 30),
        "Arrow = one-to-many (parent → child). PK/FK in red. Generated from docs/data-model.md.",
        font=small,
        fill=LINE,
    )
    img.save(FIG / "er-diagram.png")


def architecture():
    w, h = 2000, 1000
    img = Image.new("RGB", (w, h), "white")
    d = ImageDraw.Draw(img)
    big, mid, sm = font(30, 700), font(22, 600), font(19)

    def box(x, y, bw, bh, head, lines, fill="white"):
        d.rounded_rectangle((x + 5, y + 5, x + bw + 5, y + bh + 5), 18, fill=INK)
        d.rounded_rectangle((x, y, x + bw, y + bh), 18, fill=fill, outline=INK, width=2)
        d.text((x + 18, y + 14), head, font=mid, fill=INK)
        for i, t in enumerate(lines):
            d.text((x + 18, y + 52 + i * 30), t, font=sm, fill=INK)

    def arrow(p, q, label=""):
        d.line([p, q], fill=LINE, width=4)
        d.polygon([q, (q[0] - 14, q[1] - 8), (q[0] - 14, q[1] + 8)], fill=LINE)
        if label:
            d.text(((p[0] + q[0]) // 2 - 110, p[1] - 30), label, font=sm, fill=LINE)

    d.rounded_rectangle((20, 20, 640, 980), 24, fill=CANVAS)
    d.text((40, 34), "Flutter app (Android, iOS)", font=big, fill=HERO)
    box(
        40,
        90,
        580,
        130,
        "Presentation",
        ["features/*/presentation · Aurora Forest theme", "go_router navigation, l10n (English, Bangla)"],
    )
    box(
        40,
        250,
        580,
        130,
        "State: Riverpod 3",
        ["providers, controllers, async states", "overridable in tests"],
    )
    box(
        40,
        410,
        580,
        160,
        "Data",
        [
            "repositories: Content, Tutor, Practice, Progress",
            "Dio ApiClient + ID-token interceptor",
            "OfflineLibrary (SHA-256-verified PDF cache)",
        ],
    )
    box(
        40,
        600,
        580,
        130,
        "Platform",
        ["firebase_auth · image_picker", "native PDF channel (PDFKit / PdfRenderer)"],
    )
    box(40, 760, 580, 110, "Device storage", ["shared_preferences, offline books, photos"])
    d.rounded_rectangle((760, 20, 1980, 980), 24, fill=CANVAS)
    d.text((780, 34), "Server (FastAPI, Python 3.12)", font=big, fill=HERO)
    box(
        780,
        90,
        560,
        160,
        "/v1 API (28 operations)",
        ["Firebase Admin token check", "idempotency keys, rate limits", "SSE stream with replay"],
    )
    box(
        780,
        290,
        560,
        190,
        "AI Teacher pipeline",
        [
            "scope → hybrid retrieval (BM25 + dense, RRF)",
            "→ evidence gate → tutor → rules check",
            "→ semantic claim check (gpt-5.4-mini)",
            "→ shown, or textbook excerpts instead",
        ],
    )
    box(
        780,
        520,
        560,
        130,
        "Practice and progress",
        ["server grading (no key on device)", "learning events, progress report"],
    )
    box(
        1400,
        90,
        560,
        130,
        "PostgreSQL 16",
        ["SQLAlchemy 2 + Alembic", "rows keyed by Firebase UID"],
    )
    box(
        1400,
        290,
        560,
        160,
        "Tutor",
        [
            "default: extractive (book excerpts)",
            "live (off): OpenAI, server key, store:false,",
            "per-answer spend ledger + preflight",
        ],
    )
    box(
        1400,
        520,
        560,
        130,
        "Qdrant (embedded)",
        ["vector index; demo uses a free", "local hash embedder"],
    )
    box(
        780,
        720,
        560,
        150,
        "Firebase Auth",
        ["email/password, reset, session", "demo: local Auth Emulator"],
        fill="#FFF4D6",
    )
    arrow((620, 480), (780, 170), "HTTPS · Bearer ID token")
    arrow((620, 665), (780, 790), "sign-in")
    arrow((1340, 170), (1400, 155))
    arrow((1340, 380), (1400, 370))
    arrow((1340, 585), (1400, 585))
    img.save(FIG / "architecture.png")


def screenshots_strip(names, out, height=1100):
    ims = [Image.open(ROOT / "docs/screenshots" / n).convert("RGB") for n in names]
    ims = [im.resize((round(im.width * height / im.height), height)) for im in ims]
    strip = Image.new("RGB", (sum(i.width for i in ims) + 30 * (len(ims) - 1), height), "white")
    x = 0
    for im in ims:
        strip.paste(im, (x, 0))
        x += im.width + 30
    strip.save(FIG / out)


# ADHYAY_REPORT_COMPACT_TITLE=1: the title block shares page 1 with the abstract, for a limit
# that counts the title page (written as ...-15pp). The content is identical.
COMPACT = os.environ.get("ADHYAY_REPORT_COMPACT_TITLE") == "1"
title_css = (
    ".title-page {{ text-align: center; padding-top: 0; margin-bottom: 6mm; }}"
    if COMPACT
    else ".title-page {{ text-align: center; page-break-after: always; padding-top: 30mm; }}"
).replace("{{", "{").replace("}}", "}")
page_margin = "19mm 18mm" if COMPACT else "22mm 20mm"

CSS = f"""
@font-face {{ font-family: Inter; src: url('file://{FONTS}/Inter.ttf'); }}
@font-face {{ font-family: 'Noto Sans Bengali'; src: url('file://{FONTS}/NotoSansBengali.ttf'); }}
@font-face {{ font-family: 'Anek Bangla'; src: url('file://{FONTS}/AnekBangla.ttf'); }}
@page {{ size: A4; margin: {page_margin}; @bottom-center {{ content: counter(page); font: 9pt Inter; }} }}
body {{ font: 10pt/1.45 Inter, 'Noto Sans Bengali', sans-serif; color: #16113A; }}
h1, h2, h3 {{ font-family: 'Anek Bangla', Inter, sans-serif; color: #1E1758; }}
h1 {{ font-size: 20pt; }} h2 {{ font-size: 15pt; margin-top: 1.4em; }} h3 {{ font-size: 12pt; }}
table {{ border-collapse: collapse; width: 100%; font-size: 9pt; margin: .6em 0; }}
th, td {{ border: 1px solid #D9CDB6; padding: 4px 6px; text-align: left; vertical-align: top; }}
th {{ background: #EDE5D3; }}
img {{ max-width: 100%; max-height: 95mm; object-fit: contain; }}
img.wide {{ max-height: 200mm; }}
figure {{ margin: .8em 0; text-align: center; }} figcaption {{ font-size: 9pt; color: #4A4364; }}
code {{ font-size: 9pt; }} pre {{ font-size: 8.5pt; background: #F6F1E6; padding: 6px; white-space: pre-wrap; }}
.placeholder, mark {{ background: #FFE4AE; }}
{title_css}\n.title-page table {{ text-align: left; }}
"""


def main():
    FIG.mkdir(exist_ok=True)
    er_diagram()
    architecture()
    # Phase E-03: current Aurora Forest screens, from the academic-demo release artefact.
    e03 = "e03-android-academic-demo/"
    screenshots_strip(
        [e03 + "10-teacher-demo-answer.png", e03 + "12-cited-page-highlight.png",
         e03 + "13-teacher-abstains.png"],
        "teacher-android.png",
    )  # fmt: skip
    screenshots_strip(
        [e03 + "08-reader.png", e03 + "16-practice-result.png", e03 + "17-progress.png",
         e03 + "19-home-dark.png"],
        "features-android.png",
    )  # fmt: skip
    md = HERE / "REPORT.md"
    out = HERE / ("Adhyay-CSE464-Final-Report" + ("-15pp" if COMPACT else ""))
    subprocess.run(
        [
            "pandoc",
            str(md),
            "-o",
            f"{out}.docx",
            "--resource-path",
            str(HERE),
            "--toc",
            "--toc-depth=2",
        ],
        check=True,
    )
    (HERE / "report.css").write_text(CSS)
    # PDF: the custom title page comes first; no generated title block or contents list.
    subprocess.run(
        [
            "pandoc",
            str(md),
            "-s",
            "-o",
            str(HERE / "report.html"),
            "--resource-path",
            str(HERE),
            "--css",
            "report.css",
            "--template",
            str(HERE / "template.html"),
        ],
        check=True,
    )
    subprocess.run(["weasyprint", str(HERE / "report.html"), f"{out}.pdf"], check=True, cwd=HERE)
    (HERE / "report.html").unlink()
    print("built", f"{out}.docx", f"{out}.pdf")


if __name__ == "__main__":
    main()
