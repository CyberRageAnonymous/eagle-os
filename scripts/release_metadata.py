#!/usr/bin/env python3
"""Build the website release manifest for one successful Eagle OS ISO run."""

from __future__ import annotations

import argparse
import json
import os
import re
import struct
import sys
import urllib.error
import urllib.parse
import urllib.request
import zlib
from pathlib import Path

API_URL = "https://api.github.com"
DEFAULT_REPO = "CyberRageAnonymous/eagle-os"
ROOT = Path(__file__).resolve().parent.parent
VERSION_RE = re.compile(r"^[0-9A-Za-z][0-9A-Za-z .()-]{0,39}$")
CODENAME_RE = re.compile(r"^[A-Za-z][A-Za-z0-9 -]{0,39}$")
RUN_ID_RE = re.compile(r"^[0-9]{1,20}$")
REPO_RE = re.compile(r"^[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+$")
ISO_LIMIT = 200 * 1024**3
MAX_CHECKSUM_OUTPUT = 1 * 1024 * 1024
ARTIFACT_HOSTS = (
    "github.com",
    "objects.githubusercontent.com",
)
ARTIFACT_HOST_SUFFIXES = (
    ".githubusercontent.com",
    ".blob.core.windows.net",
)


class ReleaseError(Exception):
    pass


class NoRedirect(urllib.request.HTTPRedirectHandler):
    def redirect_request(self, req, fp, code, msg, headers, newurl):
        return None


def fail(message: str) -> None:
    print(f"error: {message}", file=sys.stderr)
    raise SystemExit(2)


def has_forbidden_url_chars(text: str) -> bool:
    return any(char.isspace() or char == "\\" or ord(char) < 0x20 or ord(char) == 0x7F for char in text)


def is_artifact_host(hostname: str) -> bool:
    host = hostname.lower().rstrip(".")
    return host in ARTIFACT_HOSTS or any(host.endswith(suffix) for suffix in ARTIFACT_HOST_SUFFIXES)


def validate_artifact_location(location: str) -> str:
    text = location.strip()
    if len(text) > 2048 or has_forbidden_url_chars(text):
        raise ReleaseError("artifact redirect contains forbidden characters or is too long")
    parsed = urllib.parse.urlsplit(text)
    if parsed.scheme != "https" or not parsed.hostname:
        raise ReleaseError("artifact redirect must be an https URL")
    try:
        port = parsed.port
    except ValueError as exc:
        raise ReleaseError("artifact redirect has an invalid port") from exc
    if parsed.username or parsed.password or port is not None:
        raise ReleaseError("artifact redirect must not contain credentials or a custom port")
    if not is_artifact_host(parsed.hostname):
        raise ReleaseError(f"artifact redirect host is not allowlisted: {parsed.hostname!r}")
    return text


def api_json(url: str, token: str) -> dict:
    request = urllib.request.Request(
        url,
        headers={
            "Authorization": f"Bearer {token}",
            "Accept": "application/vnd.github+json",
            "X-GitHub-Api-Version": "2022-11-28",
            "User-Agent": "eagle-os-release",
        },
    )
    try:
        with urllib.request.urlopen(request, timeout=60) as response:
            return json.load(response)
    except urllib.error.HTTPError as exc:
        body = exc.read(300).decode("utf-8", "replace")
        raise ReleaseError(f"GitHub API returned {exc.code} for {url}: {body}") from exc
    except urllib.error.URLError as exc:
        raise ReleaseError(f"GitHub API request failed: {exc.reason}") from exc


def artifact_zip_url(repo: str, artifact_id: int, token: str) -> str:
    url = f"{API_URL}/repos/{repo}/actions/artifacts/{artifact_id}/zip"
    request = urllib.request.Request(
        url,
        headers={
            "Authorization": f"Bearer {token}",
            "Accept": "application/vnd.github+json",
            "X-GitHub-Api-Version": "2022-11-28",
            "User-Agent": "eagle-os-release",
        },
    )
    opener = urllib.request.build_opener(NoRedirect)
    try:
        response = opener.open(request, timeout=60)
        with response:
            if response.status == 200:
                return url
            raise ReleaseError(f"unexpected artifact response {response.status}")
    except urllib.error.HTTPError as exc:
        location = exc.headers.get("Location")
        if exc.code in (301, 302, 303, 307, 308) and location:
            return validate_artifact_location(location)
        body = exc.read(300).decode("utf-8", "replace")
        raise ReleaseError(f"artifact download returned {exc.code}: {body}") from exc
    except urllib.error.URLError as exc:
        raise ReleaseError(f"artifact download request failed: {exc.reason}") from exc


def parse_os_release() -> tuple[str, str]:
    values: dict[str, str] = {}
    for line in (ROOT / "config" / "branding" / "os-release").read_text(encoding="utf-8").splitlines():
        if "=" not in line or line.lstrip().startswith("#"):
            continue
        key, value = line.split("=", 1)
        values[key.strip()] = value.strip().strip('"').strip("'")
    version = values.get("VERSION_ID", "")
    codename = values.get("VERSION_CODENAME", "").title()
    if not VERSION_RE.match(version):
        raise ReleaseError(f"unsupported VERSION_ID in os-release: {version!r}")
    if not CODENAME_RE.match(codename):
        raise ReleaseError(f"unsupported VERSION_CODENAME in os-release: {codename!r}")
    return version, codename


def verify_iso_filename(filename: str, version: str) -> None:
    """Fail when the artifact ISO was not built from this os-release version."""
    expected = f"eagle-os-{version}-amd64.hybrid.iso"
    if filename != expected:
        raise ReleaseError(
            f"artifact ISO {filename!r} does not match os-release version {version!r}; "
            f"expected {expected!r}"
        )


def validate_download_url(value: str, repo: str) -> str:
    text = value.strip()
    if len(text) > 500 or any(char.isspace() for char in text):
        raise ReleaseError("download URL contains whitespace or is too long")
    if has_forbidden_url_chars(text):
        raise ReleaseError("download URL contains backslashes or control characters")
    if text.startswith("/"):
        if text.startswith("//"):
            raise ReleaseError("download URL must not be a protocol-relative URL")
        parts = urllib.parse.urlsplit(text)
        if parts.scheme or parts.netloc:
            raise ReleaseError("download URL is not a valid root-relative path")
        return text
    parsed = urllib.parse.urlsplit(text)
    if parsed.scheme != "https" or not parsed.netloc:
        raise ReleaseError("download URL must be an https URL or a root-relative path")
    if parsed.username or parsed.password:
        raise ReleaseError("download URL must not contain credentials")
    return text


class ZipTail:
    """Read only the ranges needed to inspect a stored GitHub artifact zip."""

    def __init__(self, url: str, total_size: int):
        self.url = url
        self.total_size = total_size
        self.tail_start = max(0, total_size - 65536)
        self.tail = self._fetch(self.tail_start, total_size - 1)

    def _fetch(self, start: int, end: int) -> bytes:
        request = urllib.request.Request(
            self.url,
            headers={
                "Range": f"bytes={start}-{end}",
                "User-Agent": "eagle-os-release",
            },
        )
        try:
            with urllib.request.urlopen(request, timeout=60) as response:
                if response.status != 206:
                    raise ReleaseError(
                        f"artifact server did not honor a range request (HTTP {response.status})"
                    )
                content_range = response.headers.get("Content-Range", "")
                expected = f"bytes {start}-{end}/{self.total_size}"
                if content_range != expected:
                    raise ReleaseError(f"unexpected Content-Range: {content_range!r}")
                data = response.read(end - start + 1)
        except urllib.error.HTTPError as exc:
            raise ReleaseError(f"artifact range request failed with HTTP {exc.code}") from exc
        except urllib.error.URLError as exc:
            raise ReleaseError(f"artifact range request failed: {exc.reason}") from exc
        if len(data) != end - start + 1:
            raise ReleaseError("short read while fetching artifact metadata")
        return data

    def read(self, start: int, end: int) -> bytes:
        if start < 0 or end >= self.total_size or start > end:
            raise ReleaseError("invalid artifact byte range")
        if start >= self.tail_start:
            offset = start - self.tail_start
            return self.tail[offset : offset + (end - start + 1)]
        if end - start + 1 > 65536:
            raise ReleaseError("refusing to fetch a large range from the artifact")
        return self._fetch(start, end)


def _unpack(fmt: str, data: bytes, offset: int) -> tuple:
    try:
        return struct.unpack_from(fmt, data, offset)
    except struct.error as exc:
        raise ReleaseError("truncated artifact zip structure") from exc


def read_archive_entries(archive: ZipTail) -> list[dict]:
    tail = archive.tail
    eocd = tail.rfind(b"PK\x05\x06")
    if eocd < 0:
        raise ReleaseError("artifact zip end-of-central-directory record not found")
    (
        _sig,
        disk,
        cd_disk,
        entries_disk,
        entries_total,
        cd_size,
        cd_offset,
        comment_len,
    ) = _unpack("<IHHHHIIH", tail, eocd)
    if eocd + 22 + comment_len != len(tail):
        raise ReleaseError("unexpected artifact zip comment layout")
    if disk != 0 or cd_disk != 0 or entries_disk != entries_total:
        raise ReleaseError("multi-disk artifact zips are not supported")
    if entries_total == 0 or entries_total == 0xFFFF or cd_size == 0xFFFFFFFF or cd_offset == 0xFFFFFFFF:
        raise ReleaseError("ZIP64 or empty artifacts are not supported")

    central = archive.read(cd_offset, cd_offset + cd_size - 1)
    entries: list[dict] = []
    pos = 0
    for _ in range(entries_total):
        if central[pos : pos + 4] != b"PK\x01\x02":
            raise ReleaseError("invalid artifact central directory entry")
        fields = _unpack("<IHHHHHHIIIHHHHHII", central, pos)
        method = fields[4]
        comp_size = fields[8]
        uncomp_size = fields[9]
        name_len = fields[10]
        extra_len = fields[11]
        comment_len = fields[12]
        local_offset = fields[16]
        name = central[pos + 46 : pos + 46 + name_len].decode("utf-8", "replace")
        entries.append(
            {
                "name": name,
                "method": method,
                "comp_size": comp_size,
                "uncomp_size": uncomp_size,
                "local_offset": local_offset,
            }
        )
        pos += 46 + name_len + extra_len + comment_len
    if pos != len(central):
        raise ReleaseError("artifact central directory size mismatch")
    return entries


def read_entry_data(archive: ZipTail, entry: dict) -> bytes:
    header = archive.read(entry["local_offset"], entry["local_offset"] + 29)
    if header[:4] != b"PK\x03\x04":
        raise ReleaseError("invalid artifact local file header")
    name_len, extra_len = _unpack("<HH", header, 26)
    data_start = entry["local_offset"] + 30 + name_len + extra_len
    data_end = data_start + entry["comp_size"] - 1
    raw = archive.read(data_start, data_end)
    if entry["method"] == 0:
        if len(raw) > MAX_CHECKSUM_OUTPUT:
            raise ReleaseError("checksum entry is too large")
        return raw
    if entry["method"] == 8:
        decompressor = zlib.decompressobj(-15)
        out = decompressor.decompress(raw, MAX_CHECKSUM_OUTPUT + 1)
        if len(out) > MAX_CHECKSUM_OUTPUT or decompressor.unconsumed_tail:
            raise ReleaseError("checksum entry is too large")
        out += decompressor.flush()
        if len(out) > MAX_CHECKSUM_OUTPUT:
            raise ReleaseError("checksum entry is too large")
        return out
    raise ReleaseError(f"unsupported zip compression method {entry['method']}")


def inspect_artifact(repo: str, artifact: dict, token: str) -> tuple[str, int, str]:
    archive_url = artifact_zip_url(repo, artifact["id"], token)
    archive = ZipTail(archive_url, artifact["size_in_bytes"])
    entries = read_archive_entries(archive)

    isos = [entry for entry in entries if entry["name"].lower().endswith(".iso")]
    checksums = [entry for entry in entries if entry["name"].lower().endswith(".sha256")]
    if len(isos) != 1 or len(checksums) != 1:
        raise ReleaseError(
            f"expected one .iso and one .sha256 in the iso artifact, found {len(isos)} and {len(checksums)}"
        )
    iso = isos[0]
    iso_name = iso["name"].rsplit("/", 1)[-1]
    iso_size = iso["uncomp_size"]
    if iso_size <= 0 or iso_size > ISO_LIMIT:
        raise ReleaseError(f"unexpected ISO size: {iso_size}")

    checksum_text = read_entry_data(archive, checksums[0]).decode("ascii", "strict")
    match = re.match(r"^([0-9a-fA-F]{64}) [ *](.+?)\s*$", checksum_text)
    if not match:
        raise ReleaseError("could not parse the artifact's .sha256 file")
    sha256 = match.group(1).lower()
    listed_name = match.group(2).rsplit("/", 1)[-1]
    if listed_name != iso_name:
        raise ReleaseError(f"checksum file lists {listed_name!r}, expected {iso_name!r}")
    return iso_name, iso_size, sha256


def resolve(run_id: str, repo: str, token: str, download_url: str | None) -> dict:
    if not REPO_RE.match(repo) or any(part in (".", "..") for part in repo.split("/")):
        raise ReleaseError("repo must have the form owner/name")
    if not RUN_ID_RE.match(run_id) or int(run_id) <= 0:
        raise ReleaseError("run ID must be a positive number")
    run = api_json(f"{API_URL}/repos/{repo}/actions/runs/{run_id}", token)
    if run.get("status") != "completed" or run.get("conclusion") != "success":
        raise ReleaseError(f"run {run_id} has not completed successfully")
    if run.get("path") != ".github/workflows/build.yml" or run.get("name") != "Build Eagle OS":
        raise ReleaseError(f"run {run_id} is not a Build Eagle OS run")
    if run.get("event") != "workflow_dispatch":
        raise ReleaseError(f"run {run_id} was not triggered by workflow_dispatch")
    if (run.get("head_repository") or {}).get("full_name") != repo:
        raise ReleaseError(f"run {run_id} was built from a different repository")
    if run.get("head_branch") != "main":
        raise ReleaseError(f"run {run_id} was built from {run.get('head_branch')!r}, not main")

    artifacts = api_json(f"{API_URL}/repos/{repo}/actions/runs/{run_id}/artifacts", token)
    matches = [item for item in artifacts.get("artifacts", []) if item.get("name") == "iso"]
    if not matches:
        raise ReleaseError(f"run {run_id} has no iso artifact")
    artifact = matches[0]
    if artifact.get("expired"):
        raise ReleaseError(f"the iso artifact for run {run_id} has expired")
    if not isinstance(artifact.get("id"), int) or not isinstance(artifact.get("size_in_bytes"), int):
        raise ReleaseError("iso artifact metadata is incomplete")

    filename, size_bytes, sha256 = inspect_artifact(repo, artifact, token)
    version, codename = parse_os_release()
    verify_iso_filename(filename, version)
    if download_url:
        target = validate_download_url(download_url, repo)
    else:
        target = f"https://github.com/{repo}/actions/runs/{run_id}/artifacts/{artifact['id']}"

    published = artifact.get("created_at") or ""
    if not re.match(r"^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}Z$", published):
        raise ReleaseError(f"unexpected artifact timestamp: {published!r}")

    return {
        "schemaVersion": 1,
        "version": version,
        "codename": codename,
        "filename": filename,
        "sizeBytes": size_bytes,
        "sha256": sha256,
        "publishedAt": published,
        "runId": run_id,
        "artifactId": str(artifact["id"]),
        "downloadUrl": target,
        "workflowUrl": f"https://github.com/{repo}/actions/workflows/build.yml",
        "source": "github-actions",
    }


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--run-id", required=True, help="successful Build Eagle OS workflow run ID")
    parser.add_argument("--download-url", help="optional https or root-relative ISO download URL")
    parser.add_argument("--output", type=Path, help="write manifest JSON here instead of stdout")
    parser.add_argument("--repo", default=os.environ.get("GITHUB_REPOSITORY", DEFAULT_REPO))
    args = parser.parse_args()

    token = os.environ.get("GH_TOKEN") or os.environ.get("GITHUB_TOKEN")
    if not token:
        fail("GH_TOKEN or GITHUB_TOKEN is required")
    try:
        manifest = resolve(args.run_id.strip(), args.repo, token, args.download_url)
    except ReleaseError as error:
        fail(str(error))

    text = json.dumps(manifest, indent=2, ensure_ascii=False) + "\n"
    if args.output:
        args.output.write_text(text, encoding="utf-8")
        print(f"Resolved run {manifest['runId']}: {manifest['filename']} ({manifest['sizeBytes']} bytes)")
    else:
        sys.stdout.write(text)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
