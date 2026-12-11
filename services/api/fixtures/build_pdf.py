"""Rebuild the original fixture with ReportLab (authoring tool only, not a service dependency)."""

from pathlib import Path
from reportlab.pdfgen.canvas import Canvas

PATH = Path(__file__).with_name("water-demo-r1.pdf")
PAGES = [
    (
        "Evaporation",
        "D-7",
        [
            "Evaporation changes liquid water into water vapour.",
            "In this demonstration, a shallow tray holds liquid water.",
            "Some of the water can evaporate from the exposed surface.",
        ],
    ),
    (
        "Condensation",
        "D-8",
        [
            "Condensation changes water vapour into liquid water.",
            "Drops can form when water vapour meets a cooler surface.",
            "This page uses a PDF-first layout in the reader demonstration.",
        ],
    ),
]


def build():
    c = Canvas(str(PATH), pagesize=(595, 842), invariant=1, pageCompression=0)
    c.setTitle("DEMONSTRATION CONTENT - Water changes, revision r1")
    c.setAuthor("Adhyay AI original development fixture")
    for title, label, lines in PAGES:
        c.setFillColorRGB(0.13, 0.25, 0.24)
        c.setFont("Helvetica-Bold", 17)
        c.drawString(44, 780, "DEMONSTRATION CONTENT")
        c.setFont("Helvetica", 11)
        c.drawString(44, 755, "Original development fixture. Not an NCTB textbook.")
        c.setFont("Helvetica-Bold", 22)
        c.drawString(44, 688, title)
        c.setFont("Helvetica", 12)
        for i, line in enumerate(lines):
            c.drawString(44, 638 - i * 30, line)
        c.setFont("Helvetica", 11)
        c.drawString(44, 66, f"Printed label {label} | Revision demo-water-r1")
        c.showPage()
    c.save()


if __name__ == "__main__":
    build()
