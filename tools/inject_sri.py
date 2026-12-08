#!/usr/bin/env python3
"""Add Subresource Integrity hashes to built web/index.html script tags."""

from __future__ import annotations

import base64
import hashlib
import pathlib
import re
import sys


def sha384(data: bytes) -> str:
    digest = hashlib.sha384(data).digest()
    return "sha384-" + base64.b64encode(digest).decode("ascii")


def main() -> int:
    root = pathlib.Path(sys.argv[1] if len(sys.argv) > 1 else "build/web")
    index = root / "index.html"
    if not index.is_file():
        print("inject_sri: missing", index, file=sys.stderr)
        return 1
    html = index.read_text(encoding="utf-8")

    def repl(match: re.Match[str]) -> str:
        tag = match.group(0)
        if "integrity=" in tag:
            return tag
        src = match.group(1)
        path = src.split("?", 1)[0].lstrip("/")
        file = root / path
        if not file.is_file():
            return tag
        integrity = sha384(file.read_bytes())
        return tag.replace(
            "<script",
            f'<script integrity="{integrity}" crossorigin="anonymous"',
            1,
        )

    html = re.sub(
        r"<script\b[^>]*\bsrc=\"([^\"]+)\"[^>]*>",
        repl,
        html,
        flags=re.IGNORECASE,
    )
    index.write_text(html, encoding="utf-8")
    print("SRI hashes injected into", index)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
