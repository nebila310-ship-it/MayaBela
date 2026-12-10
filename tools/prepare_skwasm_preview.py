#!/usr/bin/env python3
"""Stamp a Flutter --wasm build with COEP/COOP isolation for skwasm threads.

Runs only on the skwasm preview deploy. Production dart2js keeps web/_headers
as-is (COOP without COEP) so maps and third-party tiles stay unchanged.
"""

from __future__ import annotations

import sys
from pathlib import Path

COEP = "Cross-Origin-Embedder-Policy: credentialless"
WASM_UNSAFE = "'wasm-unsafe-eval'"

WORKER_HELPER = """
function applySkwasmHeaders(response, pathname) {
  const headers = new Headers(response.headers);
  headers.set("Cross-Origin-Opener-Policy", "same-origin");
  headers.set("Cross-Origin-Embedder-Policy", "credentialless");
  if (typeof pathname === "string" && pathname.endsWith(".wasm")) {
    headers.set("Content-Type", "application/wasm");
  }
  return new Response(response.body, {
    status: response.status,
    statusText: response.statusText,
    headers,
  });
}
"""

ASSET_OLD = """      const asset = await env.ASSETS.fetch(request);
      return stripWildcardCors(asset);"""

ASSET_NEW = """      const asset = await env.ASSETS.fetch(request);
      return stripWildcardCors(applySkwasmHeaders(asset, url.pathname));"""

HEADERS_EXTRA = """
/*.wasm
  Content-Type: application/wasm
  Cache-Control: public, max-age=14400, must-revalidate

/main.dart.wasm
  Content-Type: application/wasm
  Cache-Control: public, no-cache, must-revalidate

/main.dart.mjs
  Cache-Control: public, no-cache, must-revalidate
"""


def patch_headers(path: Path) -> None:
    text = path.read_text(encoding="utf-8")
    if COEP not in text:
        needle = "  Cross-Origin-Opener-Policy: same-origin\n"
        if needle not in text:
            raise SystemExit(f"prepare_skwasm_preview: missing COOP in {path}")
        text = text.replace(
            needle,
            needle + f"  {COEP}\n",
            1,
        )
    if WASM_UNSAFE not in text and "script-src" in text:
        text = text.replace(
            "script-src 'self' 'unsafe-inline' 'unsafe-eval'",
            "script-src 'self' 'unsafe-inline' 'unsafe-eval' 'wasm-unsafe-eval'",
            1,
        )
    if "/main.dart.wasm" not in text:
        text = text.rstrip() + "\n" + HEADERS_EXTRA
    path.write_text(text, encoding="utf-8")


def patch_worker(path: Path) -> None:
    text = path.read_text(encoding="utf-8")
    if "applySkwasmHeaders" not in text:
        insert_at = text.find("export default {")
        if insert_at < 0:
            raise SystemExit(f"prepare_skwasm_preview: missing worker export in {path}")
        text = text[:insert_at] + WORKER_HELPER + "\n" + text[insert_at:]
    if ASSET_OLD not in text:
        if "applySkwasmHeaders(asset, url.pathname)" not in text:
            raise SystemExit(
                f"prepare_skwasm_preview: cannot wrap ASSETS.fetch in {path}"
            )
    else:
        text = text.replace(ASSET_OLD, ASSET_NEW, 1)
    path.write_text(text, encoding="utf-8")


def main() -> int:
    root = Path(sys.argv[1] if len(sys.argv) > 1 else "build/web")
    wasm = root / "main.dart.wasm"
    if not wasm.is_file():
        print(f"ERROR: {wasm} missing — was this built with --wasm?", file=sys.stderr)
        return 1
    patch_headers(root / "_headers")
    patch_worker(root / "_worker.js")
    print("skwasm preview headers and worker isolation stamped into", root)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
