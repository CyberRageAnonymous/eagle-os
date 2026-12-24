#!/usr/bin/env python3
"""Local static server for the Eagle OS website with security headers."""

from __future__ import annotations

import argparse
import os
import sys
from email.utils import formatdate
from http import HTTPStatus
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path
from urllib.parse import unquote, urlsplit

MAX_FILE_SIZE = 16 * 1024 * 1024
CHUNK_SIZE = 64 * 1024

CSP = (
    "default-src 'self'; "
    "base-uri 'self'; "
    "object-src 'none'; "
    "frame-ancestors 'none'; "
    "form-action 'none'; "
    "img-src 'self' data:; "
    "font-src 'self'; "
    "style-src 'self'; "
    "script-src 'self'; "
    "connect-src 'self'; "
    "manifest-src 'self'; "
    "worker-src 'none'; "
    "frame-src 'none'; "
    "media-src 'none'; "
    "require-trusted-types-for 'script'"
)

PERMISSIONS_POLICY = (
    "accelerometer=(), autoplay=(), camera=(), document-domain=(), "
    "encrypted-media=(), fullscreen=(), gamepad=(), geolocation=(), "
    "gyroscope=(), magnetometer=(), microphone=(), midi=(), payment=(), "
    "picture-in-picture=(), speaker=(), usb=(), vibrate=(), "
    "xr-spatial-tracking=()"
)

MIME_TYPES = {
    ".css": "text/css; charset=utf-8",
    ".html": "text/html; charset=utf-8",
    ".ico": "image/x-icon",
    ".js": "text/javascript; charset=utf-8",
    ".json": "application/json; charset=utf-8",
    ".png": "image/png",
    ".jpg": "image/jpeg",
    ".jpeg": "image/jpeg",
    ".txt": "text/plain; charset=utf-8",
    ".webmanifest": "application/manifest+json; charset=utf-8",
    ".webp": "image/webp",
    ".woff2": "font/woff2",
    ".xml": "application/xml; charset=utf-8",
}


def make_handler(root: Path):
    class Handler(BaseHTTPRequestHandler):
        server_version = "EagleSite/1.0"
        sys_version = ""

        def version_string(self):
            return self.server_version

        def end_headers(self):
            self.send_header("Content-Security-Policy", CSP)
            self.send_header("X-Content-Type-Options", "nosniff")
            self.send_header("X-Frame-Options", "DENY")
            self.send_header("Referrer-Policy", "strict-origin-when-cross-origin")
            self.send_header("Permissions-Policy", PERMISSIONS_POLICY)
            self.send_header("Cross-Origin-Opener-Policy", "same-origin")
            self.send_header("Cross-Origin-Resource-Policy", "same-origin")
            self.send_header("X-Permitted-Cross-Domain-Policies", "none")
            self.send_header("Cache-Control", "no-cache")
            super().end_headers()

        def do_GET(self):
            self._serve(send_body=True)

        def do_HEAD(self):
            self._serve(send_body=False)

        def _resolve(self) -> Path | None:
            raw_path = urlsplit(self.path).path
            if not raw_path.startswith("/") or len(raw_path) > 2048:
                return None
            try:
                decoded = unquote(raw_path, errors="strict")
            except (UnicodeDecodeError, ValueError):
                return None
            if "\x00" in decoded or "\\" in decoded:
                return None
            parts = [part for part in decoded.split("/") if part]
            is_security_txt = parts == [".well-known", "security.txt"]
            if any(
                part in (".", "..") or (part.startswith(".") and not is_security_txt)
                for part in parts
            ):
                return None
            candidate = (root / Path(*parts)).resolve() if parts else root
            try:
                candidate.relative_to(root)
            except ValueError:
                return None
            if candidate.is_dir():
                if candidate == root:
                    candidate = root / "index.html"
                else:
                    return None
            if not candidate.is_file():
                return None
            if candidate.suffix.lower() not in MIME_TYPES:
                return None
            return candidate

        def _serve(self, send_body: bool):
            target = self._resolve()
            if target is None:
                self._not_found(send_body)
                return
            try:
                handle = target.open("rb")
            except OSError:
                self._not_found(send_body)
                return
            with handle:
                try:
                    stat = os.fstat(handle.fileno())
                except OSError:
                    self._not_found(send_body)
                    return
                if stat.st_size > MAX_FILE_SIZE:
                    self._not_found(send_body)
                    return
                mime = MIME_TYPES[target.suffix.lower()]
                self.send_response(HTTPStatus.OK)
                self.send_header("Content-Type", mime)
                self.send_header("Content-Length", str(stat.st_size))
                self.send_header(
                    "Last-Modified", formatdate(stat.st_mtime, usegmt=True)
                )
                self.end_headers()
                if send_body:
                    while True:
                        chunk = handle.read(CHUNK_SIZE)
                        if not chunk:
                            break
                        self.wfile.write(chunk)

        def _not_found(self, send_body: bool):
            page = root / "404.html"
            try:
                data = page.read_bytes()
            except OSError:
                data = b"<!DOCTYPE html><title>404 Not Found</title><h1>404 Not Found</h1>"
            self.send_response(HTTPStatus.NOT_FOUND)
            self.send_header("Content-Type", "text/html; charset=utf-8")
            self.send_header("Content-Length", str(len(data)))
            self.end_headers()
            if send_body:
                self.wfile.write(data)

    return Handler


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--bind", default="127.0.0.1", help="address to bind (default: 127.0.0.1)")
    parser.add_argument("--port", type=int, default=8080, help="port to listen on (default: 8080)")
    parser.add_argument(
        "--directory",
        type=Path,
        default=Path(__file__).resolve().parent,
        help="site root (default: directory containing serve.py)",
    )
    args = parser.parse_args()

    root = args.directory.resolve()
    if not (root / "index.html").is_file():
        parser.error(f"no index.html found in {root}")

    handler = make_handler(root)
    try:
        server = ThreadingHTTPServer((args.bind, args.port), handler)
    except OSError as error:
        print(f"Could not listen on {args.bind}:{args.port}: {error}", file=sys.stderr)
        return 1

    print(f"Serving Eagle OS site from {root}")
    print(f"Local URL: http://{args.bind}:{args.port}/  (Ctrl+C to stop)")
    try:
        server.serve_forever()
    except KeyboardInterrupt:
        print("\nStopped.")
    finally:
        server.server_close()
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
