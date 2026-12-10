#!/usr/bin/env python3
"""Local HTTP server that sends the COEP/COOP headers skwasm needs."""

from __future__ import annotations

import argparse
from http.server import SimpleHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path


class SkwasmHandler(SimpleHTTPRequestHandler):
    def end_headers(self) -> None:
        self.send_header("Cross-Origin-Opener-Policy", "same-origin")
        self.send_header("Cross-Origin-Embedder-Policy", "credentialless")
        self.send_header("Cross-Origin-Resource-Policy", "same-origin")
        super().end_headers()

    def guess_type(self, path: str) -> str:
        if path.endswith(".wasm"):
            return "application/wasm"
        if path.endswith(".mjs"):
            return "text/javascript"
        return super().guess_type(path)


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--root", default="build/web")
    parser.add_argument("--port", type=int, default=8088)
    args = parser.parse_args()
    root = Path(args.root).resolve()

    class Handler(SkwasmHandler):
        def __init__(self, *a, **kw):
            super().__init__(*a, directory=str(root), **kw)

    httpd = ThreadingHTTPServer(("127.0.0.1", args.port), Handler)
    print(f"skwasm preview http://127.0.0.1:{args.port}  root={root}")
    httpd.serve_forever()


if __name__ == "__main__":
    main()
