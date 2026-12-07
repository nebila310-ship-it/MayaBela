#!/usr/bin/env python3
"""Generate lib/l10n/arabic_catalog.dart from extracted English UI keys."""

from __future__ import annotations

import json
import pathlib
import re

ROOT = pathlib.Path(__file__).resolve().parents[1]
KEYS_PATH = ROOT / "tools/_arabic_source_keys.json"
OUT_PATH = ROOT / "lib/l10n/arabic_catalog.dart"

KEEP = {
    "A", "B", "C", "CBE", "CCTV", "CIR-2026-014", "CAPA-2026-03",
    "ETB", "GPS", "HR", "IB-MYP", "ID", "KPI", "LMS", "MoE-PRI",
    "MTSS", "NVR", "OTP", "PDF", "PIN", "QA", "QR", "SEN", "SMS",
    "ZIP", "WhatsApp", "Telegram", "Excel", "PowerPoint", "Word",
    "Zoom", "Maya", "MayaBela", "MaJo", "Face ID", "OTP",
    "2025/26 T1", "DD/MM/YYYY", "YYYY-MM-DD", "09… or 07…",
    "0911234567", "A, B, C — created automatically if new",
    "Bus 12", "Board 12 Sep 2026", "Board room, Main Campus",
    "CAPA-2026-03", "CIR-2026-014", "Join Grade 4 Science",
    "Math Quiz - Grade 5B", "Lab PC 3", "Main campus block A",
}

# Identity / code-like strings stay as-is.
KEEP_RE = re.compile(
    r"^("
    r"[\d\s./:+\-_%#]+|"
    r"09x+.*|"
    r"© .*|"
    r")$"
)

EXACT: dict[str, str] = {}


def _load_exact() -> None:
    """Populate EXACT with every extracted key. Filled by _seed()."""
    from tools_arabic_seed import seed_exact  # type: ignore

    EXACT.update(seed_exact())


def dart_escape(s: str) -> str:
    return s.replace("\\", "\\\\").replace("'", "\\'")


def write_catalog(mapping: dict[str, str]) -> None:
    lines = [
        "/// Arabic translations keyed by English source text.",
        "class ArabicCatalog {",
        "  ArabicCatalog._();",
        "",
        "  static const Map<String, String> _strings = {",
    ]
    for en in sorted(mapping, key=lambda x: x.lower()):
        ar = mapping[en]
        lines.append(f"    '{dart_escape(en)}': '{dart_escape(ar)}',")
    lines += [
        "  };",
        "",
        "  static String? lookup(String en) => _strings[en];",
        "",
        "  static bool get isComplete => _strings.isNotEmpty;",
        "",
        "  static int get entryCount => _strings.length;",
        "}",
        "",
    ]
    OUT_PATH.write_text("\n".join(lines) + "\n", encoding="utf-8")


EXTRAS = {
    "Arabic": "العربية",
    "English": "الإنجليزية",
    "Amharic": "الأمهرية",
    "Afaan Oromoo": "الأورومو",
    "Expand sidebar": "توسيع الشريط الجانبي",
    "Collapse sidebar": "طي الشريط الجانبي",
    "Pin to favorites": "تثبيت في المفضلة",
    "Remove from favorites": "إزالة من المفضلة",
    "Close menu": "إغلاق القائمة",
    "Favorites": "المفضلة",
    "Back": "رجوع",
    "Home": "الرئيسية",
}


def main() -> None:
    keys: list[str] = json.loads(KEYS_PATH.read_text(encoding="utf-8"))
    seed_path = ROOT / "tools" / "arabic_seed_translations.json"
    mapping: dict[str, str] = json.loads(seed_path.read_text(encoding="utf-8"))
    missing = [k for k in keys if k not in mapping]
    if missing:
        raise SystemExit(f"Missing {len(missing)} Arabic translations, e.g. {missing[:8]}")
    combined = {**EXTRAS, **{k: mapping[k] for k in keys}}
    write_catalog(combined)
    print(f"Wrote {OUT_PATH} with {len(combined)} entries")


if __name__ == "__main__":
    main()
