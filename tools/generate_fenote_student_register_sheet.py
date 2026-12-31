#!/usr/bin/env python3
"""Simple Fenote Raey student registration sheet matching MayaBela Add Student."""

from __future__ import annotations

import subprocess
import sys
from pathlib import Path

try:
    from reportlab.lib.colors import HexColor, white
    from reportlab.lib.pagesizes import A4
    from reportlab.pdfbase import pdfmetrics
    from reportlab.pdfbase.pdfmetrics import stringWidth
    from reportlab.pdfbase.ttfonts import TTFont
    from reportlab.pdfgen import canvas
except ImportError:
    subprocess.check_call([sys.executable, "-m", "pip", "install", "reportlab"])
    from reportlab.lib.colors import HexColor, white
    from reportlab.lib.pagesizes import A4
    from reportlab.pdfbase import pdfmetrics
    from reportlab.pdfbase.pdfmetrics import stringWidth
    from reportlab.pdfbase.ttfonts import TTFont
    from reportlab.pdfgen import canvas

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / "docs" / "fenote-raey" / "enrolment-forms"
PDF = OUT / "Fenote_Raey_Student_Registration_Sheet.pdf"

NAVY = HexColor("#1E3A5F")
TEAL = HexColor("#0F766E")
GOLD = HexColor("#C9A227")
SLATE = HexColor("#334155")
MUTED = HexColor("#64748B")
LINE = HexColor("#CBD5E1")
PALE = HexColor("#F0FDFA")
REQ = HexColor("#B91C1C")
EXAMPLE_BG = HexColor("#ECFDF5")
BLANK_BG = HexColor("#FFFBEB")
ROW_ALT = HexColor("#F8FAFC")

W, H = A4
ML, MR = 40, 40
CONTENT_W = W - ML - MR

pdfmetrics.registerFont(TTFont("DejaVu", "/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf"))
pdfmetrics.registerFont(
    TTFont("DejaVuBold", "/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf")
)
pdfmetrics.registerFont(
    TTFont("Ethiopic", "/usr/share/fonts/truetype/noto/NotoSansEthiopic-Regular.ttf")
)

FONT, FONT_B, FONT_AM = "DejaVu", "DejaVuBold", "Ethiopic"

# One complete student — every Add Student field that a family can fill.
EXAMPLE = {
    "Full name *": "Hana Alemayehu Bekele",
    "Gender *": "Female",
    "Date of birth *": "12/03/2017",
    "Grade *": "Grade 3",
    "Section *": "A",
    "Class in software": "Grade 3A",
    "Father's name": "Alemayehu Bekele",
    "Father phone": "0911 234 567",
    "Mother's name": "Meseret Tadesse",
    "Mother phone": "0912 345 678",
    "Guardian name": "Tigist Bekele",
    "Guardian phone": "0913 456 789",
    "Emergency contact 1": "Alemayehu Bekele",
    "Emergency phone 1": "0911 234 567",
    "Emergency contact 2": "Meseret Tadesse",
    "Emergency phone 2": "0912 345 678",
    "Academic year": "2025/2026",
    "Campus": "Main Campus",
    "House / Gojo": "Green",
    "Student type": "Regular student (fee-paying)",
    "School bus": "No",
    "Bus ID": "—",
    "Medical condition": "No",
    "Medical details": "—",
    "Photo": "Attach 3 × 4 cm (upload the same photo in MayaBela)",
}

SECTIONS = [
    (
        "Student  — required to save",
        [
            "Full name *",
            "Gender *",
            "Date of birth *",
            "Grade *",
            "Section *",
            "Class in software",
        ],
    ),
    (
        "Parents",
        [
            "Father's name",
            "Father phone",
            "Mother's name",
            "Mother phone",
        ],
    ),
    (
        "Guardian  — if not father or mother",
        [
            "Guardian name",
            "Guardian phone",
        ],
    ),
    (
        "Emergency contacts",
        [
            "Emergency contact 1",
            "Emergency phone 1",
            "Emergency contact 2",
            "Emergency phone 2",
        ],
    ),
    (
        "School  — complete the record",
        [
            "Academic year",
            "Campus",
            "House / Gojo",
            "Student type",
            "School bus",
            "Bus ID",
            "Medical condition",
            "Medical details",
            "Photo",
        ],
    ),
]


def _header(c: canvas.Canvas, subtitle: str) -> float:
    c.setFillColor(NAVY)
    c.rect(0, H - 78, W, 78, fill=1, stroke=0)
    c.setFillColor(GOLD)
    c.rect(0, H - 84, W, 6, fill=1, stroke=0)
    c.setFillColor(white)
    c.setFont(FONT_B, 11)
    c.drawString(ML, H - 28, "FENOTE RAEY ACADEMY")
    c.setFont(FONT_AM, 11)
    c.drawString(ML + 168, H - 28, "·  ፍኖተ ራእይ አካዳሚ")
    c.setFont(FONT, 8)
    c.drawRightString(W - MR, H - 28, "School ID  FEN101")
    c.setFont(FONT_B, 16)
    c.drawString(ML, H - 52, "Student registration sheet")
    c.setFont(FONT, 8.5)
    c.drawString(ML, H - 68, subtitle)
    return H - 102


def _footer(c: canvas.Canvas, page: int, total: int) -> None:
    c.setFillColor(MUTED)
    c.setFont(FONT, 7.5)
    c.drawString(
        ML,
        28,
        "MayaBela  ·  Admin → Add Student  ·  Student ID (STU-####) is created after save  ·  mayabela.pages.dev",
    )
    c.drawRightString(W - MR, 28, f"{page} / {total}")


def _banner(c: canvas.Canvas, y: float, text: str, fill, ink) -> float:
    c.setFillColor(fill)
    c.roundRect(ML, y - 8, CONTENT_W, 22, 4, fill=1, stroke=0)
    c.setFillColor(ink)
    c.setFont(FONT_B, 8.5)
    c.drawString(ML + 10, y, text)
    return y - 28


def _section_title(c: canvas.Canvas, y: float, title: str) -> float:
    c.setFillColor(TEAL)
    c.setFont(FONT_B, 9)
    c.drawString(ML, y, title.upper())
    c.setStrokeColor(TEAL)
    c.setLineWidth(0.8)
    c.line(ML, y - 4, ML + CONTENT_W, y - 4)
    return y - 18


def _rows(c: canvas.Canvas, y: float, labels: list[str], values: dict[str, str] | None) -> float:
    label_w = 168
    row_h = 16
    for i, label in enumerate(labels):
        if i % 2 == 0:
            c.setFillColor(ROW_ALT)
            c.rect(ML, y - 5, CONTENT_W, row_h, fill=1, stroke=0)
        c.setFillColor(REQ if label.endswith("*") else SLATE)
        c.setFont(FONT_B if label.endswith("*") else FONT, 8.5)
        c.drawString(ML + 6, y, label)
        c.setFillColor(SLATE)
        c.setFont(FONT, 8.5)
        x = ML + label_w
        if values is None:
            c.setStrokeColor(LINE)
            c.setLineWidth(0.6)
            c.line(x, y - 2, ML + CONTENT_W - 6, y - 2)
        else:
            c.drawString(x, y, values.get(label, ""))
        y -= row_h
    return y - 6


def _draw_page(c: canvas.Canvas, *, example: bool, page: int) -> None:
    subtitle = (
        "Example — one complete student, ready to type into Add Student.  * = must fill to save."
        if example
        else "Blank copy — fill for the next student.  * = must fill to save.  Gender: Male or Female.  Date: DD/MM/YYYY."
    )
    y = _header(c, subtitle)
    _footer(c, page, 2)

    if example:
        y = _banner(
            c,
            y,
            "Filled example. Copy these answers into MayaBela Add Student. Print page 2 for the next child.",
            EXAMPLE_BG,
            TEAL,
        )
    else:
        y = _banner(
            c,
            y,
            "Write in pen. Leave Student ID blank — the software creates STU-#### after you save.",
            BLANK_BG,
            HexColor("#92400E"),
        )

    values = EXAMPLE if example else None
    for title, labels in SECTIONS:
        y = _section_title(c, y, title)
        y = _rows(c, y, labels, values)

    c.setFillColor(MUTED)
    c.setFont(FONT, 7.5)
    notes = [
        "Homeroom teacher is looked up from Grade + Section if already assigned. Do not invent TCH- or STU- IDs on paper.",
        "Phone: write the mobile as used in Ethiopia (example 0911 234 567). Guardian is only needed when the child does not live with father or mother.",
        "Grade + Section become the class name (Grade 3 + A = Grade 3A). House colours: Blue, Green, Red, Yellow.",
    ]
    for note in notes:
        line = ""
        for word in note.split():
            trial = (line + " " + word).strip()
            if stringWidth(trial, FONT, 7.5) <= CONTENT_W:
                line = trial
            else:
                c.drawString(ML, y, line)
                y -= 10
                line = word
        if line:
            c.drawString(ML, y, line)
            y -= 11


def main() -> None:
    OUT.mkdir(parents=True, exist_ok=True)
    c = canvas.Canvas(str(PDF), pagesize=A4)
    c.setTitle("Fenote Raey Academy — Student registration sheet")
    c.setAuthor("Fenote Raey Academy")
    _draw_page(c, example=True, page=1)
    c.showPage()
    _draw_page(c, example=False, page=2)
    c.save()
    try:
        from pypdf import PdfReader
    except ImportError:
        subprocess.check_call([sys.executable, "-m", "pip", "install", "pypdf"])
        from pypdf import PdfReader

    reader = PdfReader(str(PDF))
    text = "\n".join(page.extract_text() or "" for page in reader.pages)
    for needle in (
        "Hana Alemayehu Bekele",
        "Grade 3A",
        "Tigist Bekele",
        "12/03/2017",
        "Full name *",
    ):
        if needle not in text:
            raise SystemExit(f"PDF missing expected text: {needle}")
    if len(reader.pages) != 2:
        raise SystemExit(f"expected 2 pages, got {len(reader.pages)}")
    print(PDF)


if __name__ == "__main__":
    main()
