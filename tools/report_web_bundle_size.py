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
    main_wasm = root / "main.dart.wasm"
    main_mjs = root / "main.dart.mjs"
    if not main_js.is_file() and not main_wasm.is_file():
        print(f"ERROR: neither main.dart.js nor main.dart.wasm in {root}", file=sys.stderr)
        return 1

    parts = sorted(p for p in root.glob("*.part.js") if p.is_file())
    part_sizes = [(p.name, p.stat().st_size) for p in parts]
    part_total = sum(size for _, size in part_sizes)

    lines = ["## Flutter web bundle", ""]
    rows: list[tuple[str, int]] = []
    if main_wasm.is_file():
        wasm_size = main_wasm.stat().st_size
        rows.append(("main.dart.wasm", wasm_size))
        lines.append(f"- `main.dart.wasm`: **{fmt_bytes(wasm_size)}**")
    if main_mjs.is_file():
        mjs_size = main_mjs.stat().st_size
        rows.append(("main.dart.mjs", mjs_size))
        lines.append(f"- `main.dart.mjs`: **{fmt_bytes(mjs_size)}**")
    if main_js.is_file():
        main_size = main_js.stat().st_size
        rows.append(("main.dart.js", main_size))
        lines.append(f"- `main.dart.js`: **{fmt_bytes(main_size)}**")
        lines.append(
            f"- deferred `*.part.js` files: **{len(parts)}** ({fmt_bytes(part_total)})"
        )
        for name, size in part_sizes:
            rows.append((name, size))
    total = sum(size for _, size in rows)
    lines.append(f"- reported total: **{fmt_bytes(total)}**")
    lines.extend(["", "| File | Bytes |", "| --- | ---: |"])
    for name, size in rows:
        lines.append(f"| {name} | {size:,} |")
    lines.append("")

    sys.stdout.write("\n".join(lines))

    if main_wasm.is_file():
        return 0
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
