#!/usr/bin/env python3
"""Report dart2js main.dart.js and deferred *.part.js sizes for CI."""

from __future__ import annotations

import argparse
import sys
from pathlib import Path


def fmt_bytes(n: int) -> str:
    mib = n / (1024 * 1024)
    kib = n / 1024
    if mib >= 1:
        return f"{mib:.2f} MiB ({n:,} bytes)"
    return f"{kib:.1f} KiB ({n:,} bytes)"


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument(
        "root",
        nargs="?",
        default="build/web",
        help="Flutter web build output directory",
    )
    args = parser.parse_args()
    root = Path(args.root)
    main_js = root / "main.dart.js"
    if not main_js.is_file():
        print(f"ERROR: {main_js} not found", file=sys.stderr)
        return 1

    parts = sorted(p for p in root.glob("*.part.js") if p.is_file())
    main_size = main_js.stat().st_size
    part_sizes = [(p.name, p.stat().st_size) for p in parts]
    part_total = sum(size for _, size in part_sizes)
    dart_total = main_size + part_total

    lines = [
        "## Flutter web dart2js bundle",
        "",
        f"- `main.dart.js`: **{fmt_bytes(main_size)}**",
        f"- deferred `*.part.js` files: **{len(parts)}** ({fmt_bytes(part_total)})",
        f"- dart2js total (main + parts): **{fmt_bytes(dart_total)}**",
        "",
        "| File | Bytes |",
        "| --- | ---: |",
        f"| main.dart.js | {main_size:,} |",
    ]
    for name, size in part_sizes:
        lines.append(f"| {name} | {size:,} |")
    lines.append("")

    sys.stdout.write("\n".join(lines))

    if not parts:
        print(
            "ERROR: no deferred *.part.js chunks. "
            "dart2js did not split deferred imports.",
            file=sys.stderr,
        )
        return 2
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
