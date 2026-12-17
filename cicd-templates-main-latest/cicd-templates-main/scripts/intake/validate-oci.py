#!/usr/bin/env python3
"""Validate a Flux config archive for OCI intake.

One tar per tool. The file name is the artifact name and version:
  gitlab-config_1.2.0.tar
  xray-config_0.1.0.tar.gz
The version is the part after the last underscore. A colon is rejected.
The tar holds config files, not a container image.
"""

from __future__ import annotations

import json
import re
import sys
import tarfile
from pathlib import Path

FILENAME_RE = re.compile(
    r"^(?P<name>.+)_(?P<tag>[^_]+)\.(?:tar\.gz|tgz|tar)$",
    re.IGNORECASE,
)


def fail(reason: str) -> dict:
    return {"ok": False, "reason": reason}


def bad_member(name: str) -> bool:
    parts = name.replace("\\", "/").split("/")
    return name.startswith("/") or ".." in parts


def container_image_reason(archive: tarfile.TarFile) -> str:
    names = set()
    manifest_member = None
    for member in archive.getmembers():
        cleaned = member.name.lstrip("./")
        names.add(cleaned)
        if cleaned == "manifest.json" and member.isfile():
            manifest_member = member
    if "oci-layout" in names and "index.json" in names:
        return (
            "this is a container image (oci-layout and index.json). "
            "Use INGEST_PACKAGE_TYPE=docker"
        )
    if manifest_member is not None:
        handle = archive.extractfile(manifest_member)
        raw = handle.read(4096) if handle is not None else b""
        if b"RepoTags" in raw:
            return (
                "this is a docker save archive (manifest.json RepoTags). "
                "Use INGEST_PACKAGE_TYPE=docker"
            )
    return ""


def validate(path: Path) -> dict:
    match = FILENAME_RE.match(path.name)
    if match is None:
        return fail(
            "file name must be <name>_<version>.tar "
            "(version is the part after the last underscore). "
            "Example: gitlab-config_1.2.0.tar"
        )
    name = match.group("name")
    tag = match.group("tag")
    if "/" in name or "/" in tag or ":" in name or ":" in tag:
        return fail("name and version must not contain ':' or '/'")
    if not tarfile.is_tarfile(path):
        return fail("not a tar archive of config files")

    try:
        archive = tarfile.open(path, "r:*")
    except tarfile.TarError as exc:
        return fail(f"cannot read tar: {exc}")

    with archive:
        image_reason = container_image_reason(archive)
        if image_reason:
            return fail(image_reason)
        file_count = 0
        for member in archive.getmembers():
            if bad_member(member.name):
                return fail(f"tar member is not allowed: {member.name}")
            if member.isfile():
                file_count += 1
        if file_count == 0:
            return fail("tar contains no files")

    return {
        "ok": True,
        "reason": f"oci config {name}:{tag} ({file_count} files)",
        "package_id": name,
        "version": tag,
        "image_name": name,
        "image_tag": tag,
    }


def main(argv: list[str]) -> int:
    if len(argv) != 2:
        print("Usage: validate-oci.py <file>", file=sys.stderr)
        return 2
    result = validate(Path(argv[1]))
    print(json.dumps(result))
    return 0 if result["ok"] else 1


if __name__ == "__main__":
    sys.exit(main(sys.argv))
