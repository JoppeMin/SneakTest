#!/usr/bin/env python3
"""Serve the exported web build (docs/) with correct MIME types for Godot.

Godot's web loader fetches index.wasm / index.pck; a server that returns 404 or
the wrong MIME type causes "Failed loading file 'index.wasm'". This tiny server
is only for local testing (do not use it in production).

Usage:
    python tools/serve_web.py
    python tools/serve_web.py --port 8080 --dir docs
"""

import argparse
import http.server
import mimetypes
import os
import socketserver

HERE = os.path.dirname(os.path.abspath(__file__))

mimetypes.add_type("application/wasm", ".wasm")
mimetypes.add_type("application/octet-stream", ".pck")
mimetypes.add_type("text/javascript", ".js")
mimetypes.add_type("application/json", ".json")


class Handler(http.server.SimpleHTTPRequestHandler):
    def end_headers(self):
        self.send_header("Cache-Control", "no-store")
        super().end_headers()


class Server(socketserver.ThreadingTCPServer):
    allow_reuse_address = True


def main() -> None:
    parser = argparse.ArgumentParser(description="Serve the exported web build.")
    parser.add_argument("--port", type=int, default=8000)
    parser.add_argument("--dir", default=os.path.join(HERE, "..", "docs"))
    parser.add_argument("--address", default="127.0.0.1")
    args = parser.parse_args()

    root = os.path.abspath(args.dir)
    if not os.path.isfile(os.path.join(root, "index.html")):
        raise SystemExit(f"No index.html in {root!r}. Export the web build first.")

    os.chdir(root)
    with Server((args.address, args.port), Handler) as httpd:
        print(f"Serving {root} at http://{args.address}:{args.port}/")
        print("Press Ctrl+C to stop.")
        httpd.serve_forever()


if __name__ == "__main__":
    main()
