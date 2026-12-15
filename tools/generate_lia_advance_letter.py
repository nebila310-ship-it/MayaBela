#!/usr/bin/env python3
"""Official advance-payment letter: MaJo-Bridge → Lebawi International Academy."""

from __future__ import annotations

import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
ASSETS = ROOT / "docs" / "proposals" / "assets"
OUT = ROOT / "docs" / "proposals" / "MBT-023-2026-LIA-advance-payment.pdf"
STAMP_SRC = Path(
    "/home/ubuntu/.cursor/projects/workspace/assets/4faa021e-93ee-428d-92f8-038925a5dbea.jpg"
)
LOGO_SRC = Path(
    "/home/ubuntu/.cursor/projects/workspace/assets/426e914d-e27f-493b-84b7-0ee7c3feacc6.png"
)
FONT_SRC = Path("/tmp/fonts/GreatVibes-Regular.ttf")


def _ensure_deps() -> None:
    try:
        import numpy  # noqa: F401
        import reportlab  # noqa: F401
        from PIL import Image  # noqa: F401
    except ImportError:
        subprocess.check_call(
            [sys.executable, "-m", "pip", "install", "reportlab", "pillow", "numpy"]
        )


def _crop_logo(src: Path, dest: Path) -> Path:
    from PIL import Image

    im = Image.open(src).convert("RGBA")
    arr = __import__("numpy").asarray(im)
    rgb = arr[:, :, :3]
    # Drop the empty white margin so the letterhead sits tight.
    ink = (rgb < 248).any(axis=2)
    ys, xs = __import__("numpy").where(ink)
    pad = 12
    im = im.crop(
        (
            max(int(xs.min()) - pad, 0),
            max(int(ys.min()) - pad, 0),
            min(int(xs.max()) + pad, im.width),
            min(int(ys.max()) + pad, im.height),
        )
    )
    dest.parent.mkdir(parents=True, exist_ok=True)
    im.thumbnail((720, 720), Image.Resampling.LANCZOS)
    im.save(dest, optimize=True)
    return dest


def ink_stamp(src: Path, dest: Path) -> Path:
    """Turn the circular company seal photo into a rubber-stamp ink layer.

    The black photograph background and the grey disc fill are removed. Only
    the original blue engraving (ring, Amharic, English, MJ mark) is kept,
    slightly rotated as if pressed onto the paper.
    """
    import numpy as np
    from PIL import Image, ImageFilter

    im = Image.open(src).convert("RGB").resize((900, 900), Image.Resampling.LANCZOS)
    arr = np.asarray(im).astype(np.float32)
    r, g, b = arr[:, :, 0], arr[:, :, 1], arr[:, :, 2]
    mx = np.maximum(np.maximum(r, g), b)
    mn = np.minimum(np.minimum(r, g), b)
    sat = np.where(mx == 0, 0, (mx - mn) / np.maximum(mx, 1))
    lum = 0.299 * r + 0.587 * g + 0.114 * b
    # Blue engraving only — not the photo's black cloth, not the pale disc.
    is_ink = (sat > 0.16) & (b > r + 6) & (b > 70) & (lum > 40) & (lum < 190)
    alpha = np.where(is_ink, np.clip(90 + sat * 160, 0, 235), 0).astype(np.float32)
    a_img = Image.fromarray(alpha.astype(np.uint8), mode="L")
    a_img = a_img.filter(ImageFilter.MinFilter(3))
    a_img = a_img.filter(ImageFilter.MaxFilter(3))
    a_img = a_img.filter(ImageFilter.GaussianBlur(radius=0.45))
    alpha = np.asarray(a_img).astype(np.float32)
    # Keep the photographed ink colour; deepen it slightly so it reads as wet ink.
    out = np.zeros((arr.shape[0], arr.shape[1], 4), dtype=np.float32)
    out[:, :, 0] = np.clip(r * 0.55, 0, 80)
    out[:, :, 1] = np.clip(g * 0.70, 20, 110)
    out[:, :, 2] = np.clip(b * 0.95 + 20, 90, 170)
    out[:, :, 3] = alpha
    stamp = Image.fromarray(np.clip(out, 0, 255).astype(np.uint8), "RGBA")
    ys, xs = np.where(alpha > 18)
    pad = 18
    stamp = stamp.crop(
        (
            max(int(xs.min()) - pad, 0),
            max(int(ys.min()) - pad, 0),
            min(int(xs.max()) + pad, stamp.width),
            min(int(ys.max()) + pad, stamp.height),
        )
    )
    stamp = stamp.rotate(-14, expand=True, resample=Image.Resampling.BICUBIC)
    dest.parent.mkdir(parents=True, exist_ok=True)
    stamp.save(dest)
    return dest


def build_pdf(stamp_path: Path, logo_path: Path, font_path: Path, dest: Path) -> None:
    from reportlab.lib.colors import HexColor, white
    from reportlab.lib.pagesizes import A4
    from reportlab.lib.units import mm
    from reportlab.pdfbase import pdfmetrics
    from reportlab.pdfbase.ttfonts import TTFont
    from reportlab.pdfgen import canvas

    pdfmetrics.registerFont(TTFont("GreatVibes", str(font_path)))

    blue = HexColor("#123A7A")
    green = HexColor("#1B7A3A")
    ink = HexColor("#1A2433")
    muted = HexColor("#4A5568")
    line = HexColor("#C5D0DE")
    wash = HexColor("#F3F6FB")
    gold = HexColor("#8A6A12")

    w, h = A4
    dest.parent.mkdir(parents=True, exist_ok=True)
    c = canvas.Canvas(str(dest), pagesize=A4)
    c.setTitle("MBT-023-2026 — Request for 40% Advance Payment")
    c.setAuthor("MaJo-Bridge Technology and Events PLC")
    c.setSubject("Advance payment request to Lebawi International Academy")

    # Top brand bar
    c.setFillColor(blue)
    c.rect(0, h - 6.5 * mm, w, 6.5 * mm, fill=1, stroke=0)
    c.setFillColor(green)
    c.rect(w * 0.62, h - 6.5 * mm, w * 0.38, 6.5 * mm, fill=1, stroke=0)

    # Header
    c.drawImage(
        str(logo_path),
        16 * mm,
        h - 39 * mm,
        width=36 * mm,
        height=28 * mm,
        mask="auto",
        preserveAspectRatio=True,
        anchor="sw",
    )
    c.setFillColor(blue)
    c.setFont("Times-Bold", 16)
    c.drawString(58 * mm, h - 18 * mm, "MaJo-Bridge Technology and Events PLC")
    c.setFillColor(green)
    c.setFont("Times-Bold", 9)
    c.drawString(58 * mm, h - 23.2 * mm, "SCHOOL OPERATING SYSTEM  ·  TECHNOLOGY AND EVENTS")
    c.setFillColor(muted)
    c.setFont("Times-Roman", 8.5)
    c.drawString(
        58 * mm,
        h - 28.4 * mm,
        "Addis Ababa, Ethiopia   ·   +251 911 646 444   ·   nabilmaya6464@gmail.com",
    )
    c.drawString(58 * mm, h - 32.6 * mm, "www.majobridge.com")

    c.setStrokeColor(blue)
    c.setLineWidth(1.6)
    c.line(16 * mm, h - 41 * mm, w - 16 * mm, h - 41 * mm)
    c.setStrokeColor(green)
    c.setLineWidth(0.6)
    c.line(16 * mm, h - 42.4 * mm, w - 16 * mm, h - 42.4 * mm)

    # Ref band
    y = h - 50 * mm
    c.setFillColor(wash)
    c.roundRect(16 * mm, y - 2 * mm, w - 32 * mm, 10 * mm, 2, fill=1, stroke=0)
    c.setFillColor(ink)
    c.setFont("Times-Bold", 9.5)
    c.drawString(19 * mm, y + 2.6 * mm, "Our Ref:")
    c.setFillColor(blue)
    c.setFont("Times-Bold", 11)
    c.drawString(36 * mm, y + 2.4 * mm, "MBT-023-2026")
    c.setFillColor(ink)
    c.setFont("Times-Bold", 9.5)
    c.drawString(88 * mm, y + 2.6 * mm, "Date:")
    c.setFont("Times-Roman", 10)
    c.drawString(99 * mm, y + 2.6 * mm, "15 December 2026")
    c.setFont("Times-Bold", 9.5)
    c.drawString(145 * mm, y + 2.6 * mm, "Page:")
    c.setFont("Times-Roman", 10)
    c.drawString(156 * mm, y + 2.6 * mm, "1 of 1")

    # Recipient
    y = h - 64 * mm
    c.setFillColor(ink)
    c.setFont("Times-Bold", 11)
    c.drawString(16 * mm, y, "The Principal / Finance Office")
    c.setFont("Times-Roman", 11)
    c.drawString(16 * mm, y - 5.2 * mm, "Lebawi International Academy")
    c.drawString(16 * mm, y - 10.4 * mm, "Addis Ababa, Ethiopia")

    c.setFont("Times-Roman", 11)
    c.drawString(16 * mm, y - 20 * mm, "Dear Sir / Madam,")

    # Subject
    y = y - 28 * mm
    c.setFillColor(blue)
    c.setFont("Times-Bold", 11.5)
    subject = (
        "Re:  Request for Forty Percent (40%) Advance Payment — ETB 1,782,500.00"
    )
    c.drawString(16 * mm, y, subject)
    c.setStrokeColor(blue)
    c.setLineWidth(0.4)
    c.line(16 * mm, y - 1.6 * mm, 16 * mm + c.stringWidth(subject, "Times-Bold", 11.5), y - 1.6 * mm)

    body = [
        "We write with reference to the engagement between MaJo-Bridge Technology and Events PLC and Lebawi International Academy for the supply, configuration, and implementation of the MaJo e-School Bridge academic management system.",
        "In accordance with the agreed commercial terms, we hereby request payment of the forty percent (40%) advance, amounting to Ethiopian Birr One Million Seven Hundred Eighty-Two Thousand Five Hundred (ETB 1,782,500.00) only.",
        "Kindly remit the said amount to the company account set out below, and quote our reference number MBT-023-2026 on the transfer instruction so that the payment may be identified without delay.",
        "Upon receipt of funds, we shall issue an official receipt and proceed with the contracted implementation in line with the agreed programme of work.",
    ]

    c.setFillColor(ink)
    c.setFont("Times-Roman", 11)
    text = c.beginText(16 * mm, y - 10 * mm)
    text.setFont("Times-Roman", 11)
    text.setLeading(16)
    text.setFillColor(ink)
    for para in body:
        text.textLines(_wrap(para, 92))
        text.textLine("")
    c.drawText(text)

    # Bank box
    box_y = 92 * mm
    c.setFillColor(wash)
    c.setStrokeColor(blue)
    c.setLineWidth(1)
    c.roundRect(16 * mm, box_y, w - 32 * mm, 42 * mm, 3, fill=1, stroke=1)
    c.setFillColor(blue)
    c.setFont("Times-Bold", 9)
    c.drawString(20 * mm, box_y + 34.5 * mm, "PAYMENT INSTRUCTIONS")
    rows = [
        ("Bank", "Bank of Abyssinia"),
        ("Branch", "Ayat Branch"),
        ("Account name", "Majo Bridge Technology and Events Plc"),
        ("Account number", "264006821"),
        ("Amount", "ETB 1,782,500.00  (Forty percent advance)"),
        ("Payment reference", "MBT-023-2026"),
    ]
    ry = box_y + 27.5 * mm
    for label, value in rows:
        c.setFillColor(muted)
        c.setFont("Times-Bold", 9)
        c.drawString(20 * mm, ry, label)
        c.setFillColor(ink)
        c.setFont("Times-Bold", 10)
        c.drawString(62 * mm, ry, value)
        ry -= 5.1 * mm

    # Closing
    c.setFillColor(ink)
    c.setFont("Times-Roman", 11)
    c.drawString(16 * mm, 82 * mm, "We remain available for any clarification the Academy may require.")
    c.drawString(16 * mm, 74 * mm, "Yours faithfully,")

    c.setFillColor(HexColor("#1A3F73"))
    c.setFont("GreatVibes", 26)
    c.drawString(16 * mm, 61 * mm, "Nabil Ahmed")

    c.setStrokeColor(line)
    c.setLineWidth(0.5)
    c.line(16 * mm, 57.5 * mm, 72 * mm, 57.5 * mm)

    c.setFillColor(ink)
    c.setFont("Times-Bold", 11)
    c.drawString(16 * mm, 52 * mm, "Nabil Ahmed")
    c.setFont("Times-Italic", 10)
    c.drawString(16 * mm, 47.2 * mm, "General Manager")
    c.setFillColor(muted)
    c.setFont("Times-Roman", 9)
    c.drawString(16 * mm, 42.6 * mm, "MaJo-Bridge Technology and Events PLC")

    # Official seal — ink impression over the signature, not a photograph.
    c.drawImage(
        str(stamp_path),
        68 * mm,
        36 * mm,
        width=52 * mm,
        height=52 * mm,
        mask="auto",
        preserveAspectRatio=True,
        anchor="c",
    )

    # Footer
    c.setFillColor(green)
    c.rect(0, 0, w, 14 * mm, fill=1, stroke=0)
    c.setFillColor(blue)
    c.rect(0, 14 * mm, w, 3.2 * mm, fill=1, stroke=0)
    c.setFillColor(white)
    c.setFont("Times-Roman", 7.8)
    c.drawCentredString(
        w / 2,
        8.4 * mm,
        "MaJo-Bridge Technology and Events PLC  ·  Addis Ababa, Ethiopia  ·  Bank of Abyssinia, Ayat Branch  ·  A/C 264006821",
    )
    c.drawCentredString(
        w / 2,
        4.2 * mm,
        "Ref. MBT-023-2026  ·  Confidential — for Lebawi International Academy  ·  +251 911 646 444  ·  www.majobridge.com",
    )

    c.showPage()
    c.save()


def _wrap(text: str, width: int) -> list[str]:
    words = text.split()
    lines: list[str] = []
    cur = ""
    for word in words:
        trial = f"{cur} {word}".strip()
        if len(trial) <= width:
            cur = trial
        else:
            if cur:
                lines.append(cur)
            cur = word
    if cur:
        lines.append(cur)
    return lines


def main() -> None:
    _ensure_deps()
    ASSETS.mkdir(parents=True, exist_ok=True)
    logo = ASSETS / "majo-bridge-letterhead.png"
    if LOGO_SRC.exists():
        _crop_logo(LOGO_SRC, logo)
    else:
        logo = ROOT / "assets" / "branding" / "majo_bridge_logo.png"
    stamp = ink_stamp(STAMP_SRC, ASSETS / "majo-bridge-official-seal-ink.png")
    font = ASSETS / "GreatVibes-Regular.ttf"
    if FONT_SRC.exists() and not font.exists():
        font.write_bytes(FONT_SRC.read_bytes())
    elif not font.exists() and FONT_SRC.exists():
        font = FONT_SRC
    build_pdf(stamp, logo, font if font.exists() else FONT_SRC, OUT)
    print(OUT)


if __name__ == "__main__":
    main()
