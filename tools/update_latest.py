#!/usr/bin/env python3
"""Update the website release manifest from a successful Eagle OS ISO build."""

from __future__ import annotations

import argparse
import json
import os
import re
import sys
import tempfile
import urllib.parse
from datetime import datetime, timezone
from pathlib import Path

SITE_ROOT = Path(__file__).resolve().parent.parent
DEFAULT_MANIFEST = SITE_ROOT / "data" / "latest.json"
REPO = "CyberRageAnonymous/eagle-os"
WORKFLOW_URL = f"https://github.com/{REPO}/actions/workflows/build.yml"
REPO_URL_PREFIX = f"https://github.com/{REPO}/"

VERSION_RE = re.compile(r"^[0-9A-Za-z][0-9A-Za-z .()-]{0,39}$")
CODENAME_RE = re.compile(r"^[A-Za-z][A-Za-z0-9 -]{0,39}$")
FILENAME_RE = re.compile(r"^[A-Za-z0-9][A-Za-z0-9._-]{0,120}$")
SHA256_RE = re.compile(r"^[0-9a-fA-F]{64}$")
RUN_ID_RE = re.compile(r"^[0-9]{1,20}$")


def parse_args() -> argparse.Namespace:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--run-id", required=True, help="GitHub Actions workflow run ID")
    parser.add_argument(
        "--size-bytes",
        required=True,
        type=int,
        help="ISO size in bytes (uncompressed .iso, not the artifact zip)",
    )
    parser.add_argument("--sha256", required=True, help="SHA-256 of the ISO (64 hex characters)")
    parser.add_argument(
        "--artifact-id",
        help="GitHub Actions artifact ID (links directly to the ISO artifact download)",
    )
    parser.add_argument(
        "--published-at",
        help="ISO build time in ISO 8601 with timezone (default: current UTC time)",
    )
    parser.add_argument("--version", default="1.0", help="release version (default: 1.0)")
    parser.add_argument("--codename", default="Genesis", help="release codename (default: Genesis)")
    parser.add_argument(
        "--filename",
        default="eagle-os-1.0-amd64.hybrid.iso",
        help="ISO filename inside the artifact",
    )
    parser.add_argument(
        "--download-url",
        help="download or run URL; defaults to the workflow run page on github.com",
    )
    parser.add_argument(
        "--manifest",
        type=Path,
        default=DEFAULT_MANIFEST,
        help="path to latest.json (default: site data/latest.json)",
    )
    parser.add_argument("--dry-run", action="store_true", help="print the manifest without writing it")
    return parser.parse_args()


def fail(message: str) -> None:
    print(f"error: {message}", file=sys.stderr)
    raise SystemExit(2)


def normalize_published_at(value: str | None) -> str:
    if value is None:
        moment = datetime.now(timezone.utc)
    else:
        text = value.strip()
        if text.endswith("Z"):
            text = text[:-1] + "+00:00"
        try:
            moment = datetime.fromisoformat(text)
        except ValueError as error:
            fail(f"invalid --published-at value: {error}")
        if moment.tzinfo is None:
            fail("--published-at must include a timezone offset or Z")
        moment = moment.astimezone(timezone.utc)
    return moment.replace(microsecond=0).strftime("%Y-%m-%dT%H:%M:%SZ")


def validate_download_url(value: str | None, run_id: str, artifact_id: str | None) -> str:
    if value is None:
        if artifact_id:
            return f"{REPO_URL_PREFIX}actions/runs/{run_id}/artifacts/{artifact_id}"
        return f"{REPO_URL_PREFIX}actions/runs/{run_id}"
    url = value.strip()
    if len(url) > 500 or any(char.isspace() for char in url):
        fail("--download-url contains whitespace or is too long")
    if any(ord(char) < 0x20 or ord(char) == 0x7F or char == "\\" for char in url):
        fail("--download-url contains backslashes or control characters")
    if url.startswith("/"):
        if url.startswith("//"):
            fail("--download-url must not be a protocol-relative URL")
        parts = urllib.parse.urlsplit(url)
        if parts.scheme or parts.netloc:
            fail("--download-url is not a valid root-relative path")
        return url
    parsed = urllib.parse.urlsplit(url)
    if parsed.scheme != "https" or not parsed.netloc:
        fail("--download-url must be an https URL or a root-relative path")
    if parsed.username or parsed.password:
        fail("--download-url must not contain credentials")
    return url


def main() -> int:
    args = parse_args()

    run_id = args.run_id.strip()
    if not RUN_ID_RE.match(run_id) or int(run_id) <= 0:
        fail("--run-id must be a positive GitHub Actions run ID")
    artifact_id = args.artifact_id.strip() if args.artifact_id else None
    if artifact_id is not None and (not RUN_ID_RE.match(artifact_id) or int(artifact_id) <= 0):
        fail("--artifact-id must be a positive GitHub Actions artifact ID")
    if args.size_bytes <= 0 or args.size_bytes > 200 * 1024**3:
        fail("--size-bytes must be between 1 byte and 200 GiB")
    if not SHA256_RE.match(args.sha256):
        fail("--sha256 must contain exactly 64 hexadecimal characters")
    if not VERSION_RE.match(args.version):
        fail("--version contains unsupported characters or is too long")
    if not CODENAME_RE.match(args.codename):
        fail("--codename must start with a letter and use letters, digits or spaces")
    if not FILENAME_RE.match(args.filename):
        fail("--filename contains unsupported characters or is too long")
    if not args.filename.endswith(".iso"):
        fail("--filename must end with .iso")

    published_at = normalize_published_at(args.published_at)
    download_url = validate_download_url(args.download_url, run_id, artifact_id)

    manifest = {
        "schemaVersion": 1,
        "version": args.version,
        "codename": args.codename,
        "filename": args.filename,
        "sizeBytes": args.size_bytes,
        "sha256": args.sha256.lower(),
        "publishedAt": published_at,
        "runId": run_id,
    }
    if artifact_id is not None:
        manifest["artifactId"] = artifact_id
    manifest.update(
        {
            "downloadUrl": download_url,
            "workflowUrl": WORKFLOW_URL,
            "source": "github-actions",
        }
    )

    text = json.dumps(manifest, indent=2, ensure_ascii=False) + "\n"
    if args.dry_run:
        sys.stdout.write(text)
        return 0

    manifest_path = args.manifest.resolve()
    manifest_path.parent.mkdir(parents=True, exist_ok=True)
    fd, temp_name = tempfile.mkstemp(prefix="latest-", suffix=".json", dir=manifest_path.parent)
    try:
        with os.fdopen(fd, "w", encoding="utf-8") as handle:
            handle.write(text)
        os.chmod(temp_name, 0o644)
        os.replace(temp_name, manifest_path)
    except OSError as error:
        try:
            os.unlink(temp_name)
        except OSError:
            pass
        fail(f"could not write manifest: {error}")

    print(f"Updated {manifest_path}")
    print(f"Run {run_id}, {args.size_bytes} bytes, sha256 {manifest['sha256']}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
