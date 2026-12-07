#!/usr/bin/env python3
"""Wrap static web ERP UI strings with tr() so Arabic catalog lookups apply."""

from __future__ import annotations

import pathlib
import re

ROOT = pathlib.Path(__file__).resolve().parents[1] / "lib" / "web_erp"
IMPORT = "import 'package:mayabela/l10n/app_strings.dart';"

# Keys that take user-visible English copy.
ATTR = r"(?:hintText|labelText|helperText|tooltip|semanticsLabel|counterText)"
TEXT_CALL = r"(?:const\s+)?Text\(\s*"

SKIP_DIRS = {"theme"}


def ensure_import(src: str) -> str:
    if IMPORT in src:
        return src
    if "package:mayabela/" not in src:
        # insert after last import
        m = None
        for m in re.finditer(r"^import .*;\n", src, re.M):
            pass
        if m:
            return src[: m.end()] + IMPORT + "\n" + src[m.end() :]
        return IMPORT + "\n" + src
    return src.replace(
        "import 'package:mayabela/",
        IMPORT + "\nimport 'package:mayabela/",
        1,
    )


def wrap_quoted(attr: str, quote: str, body: str) -> str | None:
    if "$" in body or "tr(" in body:
        return None
    if not any(c.isalpha() for c in body):
        return None
    if len(body) > 180:
        return None
    inner = f"{quote}{body}{quote}"
    return f"{attr} tr({inner})"


def transform(src: str) -> str:
    original = src

    def repl_attr(m: re.Match[str]) -> str:
        attr, quote, body = m.group(1), m.group(2), m.group(3)
        wrapped = wrap_quoted(f"{attr}:", quote, body)
        return wrapped if wrapped else m.group(0)

    src = re.sub(
        rf"({ATTR})\s*:\s*(['\"])((?:\\.|(?!\2).)*)\2",
        repl_attr,
        src,
    )

    def repl_text(m: re.Match[str]) -> str:
        quote, body = m.group(1), m.group(2)
        if "$" in body or not any(c.isalpha() for c in body):
            return m.group(0)
        if len(body) > 180:
            return m.group(0)
        return f"Text(tr({quote}{body}{quote})"

    src = re.sub(
        r"(?:const\s+)?Text\(\s*(['\"])((?:\\.|(?!\1).)*)\1",
        repl_text,
        src,
    )

    # Avoid double wrap
    src = src.replace("tr(tr(", "tr(")
    if src != original:
        src = ensure_import(src)
        # duplicate imports
        lines = src.splitlines(keepends=True)
        seen = set()
        out = []
        for line in lines:
            if line.strip() == IMPORT:
                if IMPORT in seen:
                    continue
                seen.add(IMPORT)
            out.append(line)
        src = "".join(out)
    return src


def main() -> None:
    changed = 0
    for path in sorted(ROOT.rglob("*.dart")):
        if any(part in SKIP_DIRS for part in path.parts):
            continue
        text = path.read_text(encoding="utf-8")
        new = transform(text)
        if new != text:
            path.write_text(new, encoding="utf-8")
            changed += 1
            print("updated", path.relative_to(ROOT.parent.parent))
    print("files changed", changed)


if __name__ == "__main__":
    main()
