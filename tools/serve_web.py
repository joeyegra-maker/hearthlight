#!/usr/bin/env python3
"""Serve the Godot web export locally with cross-origin isolation headers.

Usage:
    python3 tools/serve_web.py [port]

Open http://127.0.0.1:3000/ in a browser. The headers let Godot's web export
use SharedArrayBuffer when the export uses threads.
"""

import http.server
import os
import socketserver
import sys

ROOT = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "build", "web")


class HearthlightHandler(http.server.SimpleHTTPRequestHandler):
    extensions_map = {
        **http.server.SimpleHTTPRequestHandler.extensions_map,
        ".wasm": "application/wasm",
        ".pck": "application/octet-stream",
        ".js": "text/javascript",
        ".json": "application/json",
    }

    def __init__(self, *args, **kwargs):
        super().__init__(*args, directory=ROOT, **kwargs)

    def end_headers(self):
        self.send_header("Cross-Origin-Opener-Policy", "same-origin")
        self.send_header("Cross-Origin-Embedder-Policy", "require-corp")
        self.send_header("Cross-Origin-Resource-Policy", "cross-origin")
        self.send_header("Cache-Control", "no-store, max-age=0")
        super().end_headers()

    def log_message(self, fmt, *args):
        sys.stdout.write("[web] " + (fmt % args) + "\n")
        sys.stdout.flush()


class ThreadedServer(socketserver.ThreadingMixIn, socketserver.TCPServer):
    allow_reuse_address = True
    daemon_threads = True


def main():
    port = int(sys.argv[1]) if len(sys.argv) > 1 else 3000
    if not os.path.exists(os.path.join(ROOT, "index.html")):
        print("No web build found in %s. Export it first." % ROOT)
        sys.exit(1)
    with ThreadedServer(("0.0.0.0", port), HearthlightHandler) as httpd:
        print("Hearthlight web build: http://127.0.0.1:%d/" % port, flush=True)
        httpd.serve_forever()


if __name__ == "__main__":
    main()
