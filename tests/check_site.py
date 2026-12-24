#!/usr/bin/env python3
"""Static integrity, accessibility and security checks for the Eagle OS site."""

from __future__ import annotations

import contextlib
import importlib.util
import io
import json
import re
import sys
import xml.etree.ElementTree as ET
from datetime import datetime, timedelta, timezone
from html.parser import HTMLParser
from pathlib import Path
from urllib.parse import urlsplit

ROOT = Path(__file__).resolve().parent.parent
HTML_FILES = ["index.html", "features.html", "download.html", "docs.html", "404.html"]
REPO_URL = "https://github.com/CyberRageAnonymous/eagle-os/"

VERSION_RE = re.compile(r"^[0-9A-Za-z][0-9A-Za-z .()-]{0,39}$")
CODENAME_RE = re.compile(r"^[A-Za-z][A-Za-z0-9 -]{0,39}$")
FILENAME_RE = re.compile(r"^[A-Za-z0-9][A-Za-z0-9._-]{0,120}$")
SHA256_RE = re.compile(r"^[0-9a-f]{64}$")
RUN_ID_RE = re.compile(r"^[0-9]{1,20}$")

MALICIOUS_URLS = [
    "/\\evil.example",
    "/\\\\evil.example",
    "/\t/evil.example",
    "/\r\n//evil.example",
    "//evil.example",
    "https://user@evil.example/file",
    "http://evil.example/file",
    "javascript:alert(1)",
]
VALID_URLS = [
    "/downloads/iso.iso",
    "https://example.org/eagle.iso",
]

CSP_REQUIRED = (
    "default-src 'self'",
    "worker-src 'none'",
    "frame-src 'none'",
    "media-src 'none'",
    "require-trusted-types-for 'script'",
)
PERMISSIONS_REQUIRED = (
    "accelerometer=()",
    "document-domain=()",
    "encrypted-media=()",
    "fullscreen=()",
    "gamepad=()",
    "picture-in-picture=()",
    "speaker=()",
    "vibrate=()",
    "xr-spatial-tracking=()",
)

RESOURCE_ATTRS = {
    "img": ("src",),
    "script": ("src",),
    "link": ("href",),
    "source": ("src", "srcset"),
    "audio": ("src",),
    "video": ("src", "poster"),
    "iframe": ("src",),
    "embed": ("src",),
    "object": ("data",),
}


class PageParser(HTMLParser):
    def __init__(self, filename: str):
        super().__init__(convert_charrefs=True)
        self.filename = filename
        self.errors: list[str] = []
        self.ids: set[str] = set()
        self.links: list[tuple[str, dict[str, str], int]] = []
        self.resources: list[tuple[str, str, int]] = []
        self.aria_refs: list[tuple[str, str, int]] = []
        self.h1_count = 0
        self.tags: dict[str, int] = {}
        self.has_title = False
        self.has_description = False
        self.lang = None

    def error(self, line: int, message: str):
        self.errors.append(f"{self.filename}:{line}: {message}")

    def handle_starttag(self, tag: str, attrs_list):
        line = self.getpos()[0]
        attrs = {}
        for key, value in attrs_list:
            if key in attrs:
                self.error(line, f"duplicate attribute {key!r} on <{tag}>")
            attrs[key] = "" if value is None else value
        self.tags[tag] = self.tags.get(tag, 0) + 1

        if tag == "html":
            self.lang = attrs.get("lang")
        if tag == "title":
            self.has_title = True
        if tag == "meta" and attrs.get("name") == "description" and attrs.get("content", "").strip():
            self.has_description = True
        if tag == "h1":
            self.h1_count += 1

        if "id" in attrs:
            if attrs["id"] in self.ids:
                self.error(line, f"duplicate id {attrs['id']!r}")
            self.ids.add(attrs["id"])

        for key, value in attrs.items():
            if key == "style":
                self.error(line, f"inline style attribute on <{tag}>")
            if key.startswith("on"):
                self.error(line, f"event handler attribute {key!r} on <{tag}>")
            if key in ("href", "src", "data", "action", "formaction") and value.strip().lower().startswith("javascript:"):
                self.error(line, f"javascript: URL in {key} on <{tag}>")

        if tag in ("style", "iframe", "object", "embed", "base"):
            self.error(line, f"disallowed <{tag}> tag")

        if tag == "script":
            if "src" not in attrs:
                self.error(line, "inline <script> without src")
            elif not attrs["src"].startswith(("assets/js/", "/assets/js/")):
                self.error(line, f"script loaded from unexpected location {attrs['src']!r}")

        if tag == "button" and attrs.get("type") not in ("button", "submit", "reset"):
            self.error(line, "<button> is missing an explicit type")

        if tag == "img":
            if "alt" not in attrs:
                self.error(line, "<img> is missing alt")
            if "src" not in attrs:
                self.error(line, "<img> is missing src")
            if "width" not in attrs or "height" not in attrs:
                self.error(line, "<img> is missing width/height")

        for name in ("aria-controls", "aria-labelledby", "aria-describedby"):
            if name in attrs:
                for token in attrs[name].split():
                    self.aria_refs.append((name, token, line))

        if tag == "a":
            self.links.append((attrs.get("href", ""), attrs, line))
            if "data-full" in attrs:
                self.resources.append((tag, attrs["data-full"], line))

        for attr in RESOURCE_ATTRS.get(tag, ()):
            if attr in attrs and tag != "a":
                value = attrs[attr]
                if attr == "srcset":
                    self.error(line, "srcset is not used on this site; review manually")
                else:
                    self.resources.append((tag, value, line))
        if tag == "a" and "href" in attrs:
            pass

    def handle_startendtag(self, tag, attrs):
        self.handle_starttag(tag, attrs)


def split_ref(base_file: Path, ref: str) -> tuple[Path, str]:
    parts = urlsplit(ref)
    path = parts.path
    if not path:
        return base_file, parts.fragment
    if path.startswith("/"):
        resolved = (ROOT / path.lstrip("/")).resolve()
    else:
        resolved = (base_file.parent / path).resolve()
    try:
        resolved.relative_to(ROOT)
    except ValueError:
        raise ValueError("path escapes site root")
    if str(resolved).endswith("/") or resolved.is_dir():
        resolved = resolved / "index.html"
    return resolved, parts.fragment


def is_safe_github_url(url: str) -> bool:
    return url == REPO_URL.rstrip("/") or url.startswith(REPO_URL)


def check_html(errors: list[str]) -> dict[str, set[str]]:
    parsed: dict[str, PageParser] = {}
    all_ids: dict[Path, set[str]] = {}
    for name in HTML_FILES:
        path = ROOT / name
        if not path.is_file():
            errors.append(f"missing page {name}")
            continue
        parser = PageParser(name)
        parser.feed(path.read_text(encoding="utf-8"))
        parser.close()
        parsed[name] = parser
        all_ids[path.resolve()] = parser.ids
        for err in parser.errors:
            errors.append(err)
        if parser.lang != "en":
            errors.append(f"{name}: <html lang> must be 'en'")
        if not parser.has_title:
            errors.append(f"{name}: missing <title>")
        if not parser.has_description:
            errors.append(f"{name}: missing meta description")
        if parser.h1_count != 1:
            errors.append(f"{name}: expected exactly one <h1>, found {parser.h1_count}")
        if "main" not in parser.ids:
            errors.append(f"{name}: missing #main content target")
        for ref_name, token, line in parser.aria_refs:
            if token not in parser.ids:
                errors.append(f"{name}:{line}: {ref_name}={token!r} does not match an id")

    # Validate links and referenced local files.
    for name, parser in parsed.items():
        page_path = (ROOT / name).resolve()
        for href, attrs, line in parser.links:
            if not href or href.startswith("mailto:"):
                continue
            if href.startswith(("http://", "https://")):
                if not href.startswith("https://"):
                    errors.append(f"{name}:{line}: insecure external link {href!r}")
                if not is_safe_github_url(href):
                    errors.append(f"{name}:{line}: unexpected external link {href!r}")
                if attrs.get("target") != "_blank":
                    errors.append(f"{name}:{line}: external link missing target=_blank: {href!r}")
                rel = attrs.get("rel", "").split()
                if "noopener" not in rel or "noreferrer" not in rel:
                    errors.append(f"{name}:{line}: external link missing noopener/noreferrer: {href!r}")
                continue
            if href.startswith("//"):
                errors.append(f"{name}:{line}: protocol-relative URL {href!r}")
                continue
            try:
                target, fragment = split_ref(page_path, href)
            except ValueError as error:
                errors.append(f"{name}:{line}: {error}: {href!r}")
                continue
            if not target.is_file():
                errors.append(f"{name}:{line}: broken link {href!r}")
                continue
            if target.suffix == ".html":
                if target.resolve() not in all_ids:
                    errors.append(f"{name}:{line}: link target not checked: {href!r}")
                elif fragment and fragment not in all_ids[target.resolve()]:
                    errors.append(f"{name}:{line}: missing fragment #{fragment} in {href!r}")

        for tag, ref, line in parser.resources:
            if ref.startswith(("http://", "https://", "//")):
                errors.append(f"{name}:{line}: external resource in <{tag}>: {ref!r}")
                continue
            if ref.startswith("data:"):
                continue
            try:
                target, _ = split_ref(page_path, ref)
            except ValueError as error:
                errors.append(f"{name}:{line}: {error}: {ref!r}")
                continue
            if not target.is_file():
                errors.append(f"{name}:{line}: missing resource {ref!r}")

        # Every <a href> that is local and points to a resource is handled above;
        # ensure no anchor uses inline styles already checked in parser.
        if parser.tags.get("script", 0) < 1:
            errors.append(f"{name}: no script tags found (boot.js and site.js are expected)")

        # Ensure external links use consistent safe markup.
        for href, attrs, line in parser.links:
            if href.startswith(("http://", "https://")):
                continue

    return {name: parser.ids for name, parser in parsed.items()}


def check_css(errors: list[str]):
    css_path = ROOT / "assets" / "css" / "site.css"
    if not css_path.is_file():
        errors.append("missing assets/css/site.css")
        return
    css = css_path.read_text(encoding="utf-8")
    if "@import" in css:
        errors.append("site.css must not use @import")
    for match in re.finditer(r"url\(\s*['\"]?([^)'\"]+)['\"]?\s*\)", css):
        ref = match.group(1).strip()
        if ref.startswith(("data:", "#")):
            continue
        if ref.startswith(("http://", "https://", "//")):
            errors.append(f"site.css loads an external resource: {ref}")
            continue
        target = (css_path.parent / ref).resolve()
        try:
            target.relative_to(ROOT)
        except ValueError:
            errors.append(f"site.css url escapes site root: {ref}")
            continue
        if not target.is_file():
            errors.append(f"site.css references missing file: {ref}")
    if "prefers-reduced-motion" not in css:
        errors.append("site.css is missing prefers-reduced-motion handling")
    if ":focus-visible" not in css:
        errors.append("site.css is missing :focus-visible styling")


def valid_download_url(value: str) -> bool:
    if not isinstance(value, str) or len(value) > 500 or any(char.isspace() for char in value):
        return False
    if any(ord(char) < 0x20 or ord(char) == 0x7F or char == "\\" for char in value):
        return False
    if value.startswith("/"):
        if value.startswith("//"):
            return False
        parts = urlsplit(value)
        return not parts.scheme and not parts.netloc
    parts = urlsplit(value)
    return parts.scheme == "https" and bool(parts.netloc) and not parts.username and not parts.password


def check_url_validators(errors: list[str]):
    updater_path = ROOT / "tools" / "update_latest.py"
    if not updater_path.is_file():
        errors.append("missing tools/update_latest.py")
        return
    spec = importlib.util.spec_from_file_location("eagle_update_latest", updater_path)
    if spec is None or spec.loader is None:
        errors.append("could not load tools/update_latest.py")
        return
    module = importlib.util.module_from_spec(spec)
    try:
        spec.loader.exec_module(module)
    except Exception as error:
        errors.append(f"could not import tools/update_latest.py: {error}")
        return

    for value in MALICIOUS_URLS:
        if valid_download_url(value):
            errors.append(f"valid_download_url accepted malicious URL {value!r}")
        with contextlib.redirect_stderr(io.StringIO()):
            try:
                accepted = module.validate_download_url(value, "1", "1")
            except SystemExit:
                accepted = None
        if accepted is not None:
            errors.append(f"tools/update_latest.py accepted malicious URL {value!r}: {accepted!r}")
    for value in VALID_URLS:
        if not valid_download_url(value):
            errors.append(f"valid_download_url rejected valid URL {value!r}")
        try:
            accepted = module.validate_download_url(value, "1", "1")
        except SystemExit:
            accepted = None
        if accepted != value:
            errors.append(f"tools/update_latest.py rejected valid URL {value!r}")

    js_path = ROOT / "assets" / "js" / "site.js"
    if js_path.is_file():
        js = js_path.read_text(encoding="utf-8")
        if r"/[\\\u0000-\u001f\u007f\s]/" not in js:
            errors.append("site.js safeUrl must reject backslashes, control characters and whitespace")


def check_manifest(errors: list[str]):
    path = ROOT / "data" / "latest.json"
    if not path.is_file():
        errors.append("missing data/latest.json")
        return
    try:
        data = json.loads(path.read_text(encoding="utf-8"))
    except json.JSONDecodeError as error:
        errors.append(f"data/latest.json is not valid JSON: {error}")
        return
    if data.get("schemaVersion") != 1:
        errors.append("data/latest.json: schemaVersion must be 1")
    for key, regex in (("version", VERSION_RE), ("codename", CODENAME_RE), ("filename", FILENAME_RE)):
        value = data.get(key)
        if not isinstance(value, str) or not regex.match(value):
            errors.append(f"data/latest.json: invalid {key}")
    if data.get("filename") and not data["filename"].endswith(".iso"):
        errors.append("data/latest.json: filename must end with .iso")
    if data.get("workflowUrl") != REPO_URL + "actions/workflows/build.yml":
        errors.append("data/latest.json: unexpected workflowUrl")
    source = data.get("source")
    if source not in ("pending", "github-actions"):
        errors.append("data/latest.json: source must be pending or github-actions")

    optional_checks = [
        ("sizeBytes", lambda v: isinstance(v, int) and not isinstance(v, bool) and 0 < v <= 200 * 1024**3),
        ("sha256", lambda v: isinstance(v, str) and bool(SHA256_RE.match(v))),
        ("publishedAt", lambda v: isinstance(v, str) and v.endswith("Z") and "T" in v),
        ("runId", lambda v: isinstance(v, str) and bool(RUN_ID_RE.match(v))),
        ("artifactId", lambda v: isinstance(v, str) and bool(RUN_ID_RE.match(v))),
        ("downloadUrl", valid_download_url),
    ]
    for key, validator in optional_checks:
        value = data.get(key)
        if value is not None and not validator(value):
            errors.append(f"data/latest.json: invalid {key}")

    if source == "github-actions":
        required = ["sizeBytes", "sha256", "publishedAt", "runId", "downloadUrl"]
        missing = [key for key in required if data.get(key) is None]
        if missing:
            errors.append(f"data/latest.json: github-actions manifest missing {', '.join(missing)}")


def check_webmanifest(errors: list[str]):
    path = ROOT / "site.webmanifest"
    if not path.is_file():
        errors.append("missing site.webmanifest")
        return
    try:
        data = json.loads(path.read_text(encoding="utf-8"))
    except json.JSONDecodeError as error:
        errors.append(f"site.webmanifest is not valid JSON: {error}")
        return
    if not data.get("name") or not data.get("icons"):
        errors.append("site.webmanifest: name and icons are required")
    for item in data.get("icons", []):
        src = item.get("src", "")
        if not (ROOT / src).is_file():
            errors.append(f"site.webmanifest: missing icon {src}")


def parse_headers_blocks(text: str) -> list[tuple[str, list[tuple[str, str]]]]:
    blocks: list[tuple[str, list[tuple[str, str]]]] = []
    path: str | None = None
    headers: list[tuple[str, str]] = []
    for lineno, raw in enumerate(text.splitlines(), 1):
        line = raw.strip()
        if not line:
            if path is not None:
                blocks.append((path, headers))
                path, headers = None, []
            continue
        if line.startswith("#"):
            continue
        if not raw.startswith((" ", "\t")):
            if path is not None:
                blocks.append((path, headers))
                headers = []
            if not line.startswith("/"):
                raise ValueError(f"_headers:{lineno}: invalid rule path {line!r}")
            path = line
            continue
        if path is None:
            raise ValueError(f"_headers:{lineno}: header outside a rule block")
        if ":" not in line:
            raise ValueError(f"_headers:{lineno}: invalid header line {line!r}")
        name, value = line.split(":", 1)
        if not re.match(r"^[A-Za-z0-9-]+$", name.strip()):
            raise ValueError(f"_headers:{lineno}: invalid header name {name!r}")
        headers.append((name.strip(), value.strip()))
    if path is not None:
        blocks.append((path, headers))
    return blocks


def check_headers(errors: list[str]):
    headers_path = ROOT / "_headers"
    if not headers_path.is_file():
        errors.append("missing _headers")
    else:
        text = headers_path.read_text(encoding="utf-8")
        try:
            blocks = parse_headers_blocks(text)
        except ValueError as error:
            errors.append(str(error))
            blocks = []
        if not blocks or blocks[0][0] != "/*":
            errors.append("_headers must start with a /* global rule block")
        required = (
            "Content-Security-Policy:",
            "frame-ancestors 'none'",
            "X-Content-Type-Options: nosniff",
            "X-Frame-Options: DENY",
            "Referrer-Policy: strict-origin-when-cross-origin",
            "Permissions-Policy:",
            "Cross-Origin-Resource-Policy: same-origin",
            "X-Permitted-Cross-Domain-Policies: none",
            "Strict-Transport-Security: max-age=31536000",
            "upgrade-insecure-requests",
        ) + CSP_REQUIRED + PERMISSIONS_REQUIRED
        for item in required:
            if item not in text:
                errors.append(f"_headers is missing {item!r}")
        hsts = [value for _, block in blocks for name, value in block if name.lower() == "strict-transport-security"]
        if hsts != ["max-age=31536000"]:
            errors.append(f"_headers must define exactly one HSTS value 'max-age=31536000', found {hsts!r}")
        seen_paths = [path for path, _ in blocks]
        if len(seen_paths) != len(set(seen_paths)):
            errors.append("_headers has duplicate rule blocks")

    server_path = ROOT / "serve.py"
    if not server_path.is_file():
        errors.append("missing serve.py")
    else:
        text = server_path.read_text(encoding="utf-8")
        required = (
            "Content-Security-Policy",
            "X-Content-Type-Options",
            "X-Frame-Options",
            "Referrer-Policy",
            "Permissions-Policy",
            "Cross-Origin-Opener-Policy",
            "Cross-Origin-Resource-Policy",
            "X-Permitted-Cross-Domain-Policies",
            "Cache-Control",
            "127.0.0.1",
        ) + CSP_REQUIRED + PERMISSIONS_REQUIRED
        for item in required:
            if item not in text:
                errors.append(f"serve.py is missing {item!r}")
        if "upgrade-insecure-requests" in text:
            errors.append("serve.py must not send upgrade-insecure-requests over local HTTP")
        if ".well-known" not in text or "security.txt" not in text:
            errors.append("serve.py must allow .well-known/security.txt through the dotfile block")

    nginx_path = ROOT / "deploy" / "nginx.conf.example"
    if not nginx_path.is_file():
        errors.append("missing deploy/nginx.conf.example")
    else:
        text = nginx_path.read_text(encoding="utf-8")
        required = (
            "Content-Security-Policy",
            "X-Content-Type-Options",
            "X-Frame-Options",
            "Referrer-Policy",
            "Permissions-Policy",
            "Cross-Origin-Opener-Policy",
            "X-Permitted-Cross-Domain-Policies",
            "Strict-Transport-Security",
            "upgrade-insecure-requests",
            "autoindex off",
        ) + CSP_REQUIRED + PERMISSIONS_REQUIRED
        for item in required:
            if item not in text:
                errors.append(f"nginx example is missing {item!r}")
        hsts = [
            line.strip()
            for line in text.splitlines()
            if line.strip().startswith("add_header Strict-Transport-Security")
        ]
        if hsts != ['add_header Strict-Transport-Security "max-age=31536000" always;']:
            errors.append("nginx example must define exactly one HSTS header without includeSubDomains")
        if "location = /.well-known/security.txt" not in text:
            errors.append("nginx example must allow .well-known/security.txt before the dotfile deny rule")


def check_deploy_files(errors: list[str]):
    netlify_path = ROOT / "netlify.toml"
    if not netlify_path.is_file():
        errors.append("missing netlify.toml")
    else:
        text = netlify_path.read_text(encoding="utf-8")
        for required in ("[build]", 'publish = "dist"', "bash tools/build_site.sh"):
            if required not in text:
                errors.append(f"netlify.toml is missing {required!r}")

    build_script = ROOT / "tools" / "build_site.sh"
    if not build_script.is_file():
        errors.append("missing tools/build_site.sh")
    else:
        build_text = build_script.read_text(encoding="utf-8")
        for item in (
            "_redirects",
            "robots.txt",
            "sitemap.xml",
            "google5a5592692a1e630a.html",
        ):
            if item not in build_text:
                errors.append(f"tools/build_site.sh must publish {item}")
        if 'cp "$ROOT/.well-known/security.txt" "$DIST/security.txt"' not in build_text:
            errors.append("tools/build_site.sh must create the root security.txt copy")

    redirects_path = ROOT / "_redirects"
    if not redirects_path.is_file():
        errors.append("missing _redirects")
    else:
        rules = [
            line.split()
            for line in redirects_path.read_text(encoding="utf-8").splitlines()
            if line.strip() and not line.strip().startswith("#")
        ]
        if ["/.well-known/security.txt", "/security.txt", "200!"] not in rules:
            errors.append("_redirects must rewrite /.well-known/security.txt to /security.txt")

    robots_path = ROOT / "robots.txt"
    if not robots_path.is_file():
        errors.append("missing robots.txt")
    else:
        robots_text = robots_path.read_text(encoding="utf-8")
        if "User-agent: *" not in robots_text or "Allow: /" not in robots_text:
            errors.append("robots.txt must allow crawling")
        if "Sitemap: https://eagle-os.netlify.app/sitemap.xml" not in robots_text:
            errors.append("robots.txt must point to the sitemap")

    sitemap_path = ROOT / "sitemap.xml"
    if not sitemap_path.is_file():
        errors.append("missing sitemap.xml")
    else:
        try:
            root = ET.fromstring(sitemap_path.read_text(encoding="utf-8"))
        except ET.ParseError as exc:
            errors.append(f"sitemap.xml is not valid XML: {exc}")
        else:
            namespace = "{http://www.sitemaps.org/schemas/sitemap/0.9}"
            if root.tag != f"{namespace}urlset":
                errors.append("sitemap.xml must use the sitemaps.org urlset namespace")
            locs = {el.text for el in root.findall(f"{namespace}url/{namespace}loc")}
            expected = {
                "https://eagle-os.netlify.app/",
                "https://eagle-os.netlify.app/features",
                "https://eagle-os.netlify.app/download",
                "https://eagle-os.netlify.app/docs",
            }
            if locs != expected:
                errors.append("sitemap.xml must list the four public pages")

    verification_path = ROOT / "google5a5592692a1e630a.html"
    if not verification_path.is_file():
        errors.append("missing Google Search Console verification file")
    elif verification_path.read_text(encoding="utf-8").strip() != (
        "google-site-verification: google5a5592692a1e630a.html"
    ):
        errors.append("Google verification file content is wrong")

    gitignore = ROOT / ".gitignore"
    if not gitignore.is_file() or "dist/" not in [
        line.strip() for line in gitignore.read_text(encoding="utf-8").splitlines()
    ]:
        errors.append(".gitignore must ignore dist/")

    security_path = ROOT / ".well-known" / "security.txt"
    if not security_path.is_file():
        errors.append("missing .well-known/security.txt")
    else:
        lines = [
            line.strip()
            for line in security_path.read_text(encoding="utf-8").splitlines()
            if line.strip() and not line.strip().startswith("#")
        ]
        fields = {}
        for line in lines:
            if ":" not in line:
                errors.append(f".well-known/security.txt: invalid line {line!r}")
                continue
            key, value = line.split(":", 1)
            fields[key.strip()] = value.strip()
        if not fields.get("Contact"):
            errors.append(".well-known/security.txt is missing Contact")
        expires = fields.get("Expires", "")
        if not re.match(r"^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}Z$", expires):
            errors.append(".well-known/security.txt is missing a valid Expires timestamp")
        else:
            try:
                expiry = datetime.strptime(expires, "%Y-%m-%dT%H:%M:%SZ").replace(tzinfo=timezone.utc)
            except ValueError:
                errors.append(".well-known/security.txt has an invalid Expires date")
            else:
                now = datetime.now(timezone.utc)
                if expiry <= now:
                    errors.append(".well-known/security.txt Expires is in the past")
                elif expiry > now + timedelta(days=366):
                    errors.append(".well-known/security.txt Expires is more than a year ahead")


def check_js(errors: list[str]):
    js_path = ROOT / "assets" / "js" / "site.js"
    if not js_path.is_file():
        errors.append("missing assets/js/site.js")
        return
    text = js_path.read_text(encoding="utf-8")
    if "innerHTML" in text or "outerHTML" in text or "insertAdjacentHTML" in text or "document.write" in text:
        errors.append("site.js must not use HTML injection APIs")
    if "eval(" in text or "new Function" in text:
        errors.append("site.js must not use dynamic code evaluation")
    for required in ("textContent", "IntersectionObserver", "matchMedia", "showModal"):
        if required not in text:
            errors.append(f"site.js is missing expected behavior {required!r}")


def main() -> int:
    errors: list[str] = []
    check_html(errors)
    check_css(errors)
    check_manifest(errors)
    check_webmanifest(errors)
    check_headers(errors)
    check_deploy_files(errors)
    check_url_validators(errors)
    check_js(errors)

    for required in (
        "robots.txt",
        "sitemap.xml",
        "google5a5592692a1e630a.html",
        "assets/fonts/space-grotesk-latin.woff2",
        "assets/fonts/fira-code-latin.woff2",
        "assets/fonts/OFL-SpaceGrotesk.txt",
        "assets/fonts/OFL-FiraCode.txt",
        "assets/img/eagle-mark.png",
        "assets/img/og-cover.jpg",
        "tools/update_latest.py",
        "README.md",
    ):
        if not (ROOT / required).is_file():
            errors.append(f"missing required file {required}")

    if errors:
        print(f"Found {len(errors)} issue(s):")
        for error in errors:
            print(f"  - {error}")
        return 1
    print("Site checks passed: HTML, links, assets, CSP/headers, manifest and JS hygiene look good.")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
