#!/usr/bin/env python3
"""Inspect a docker save / OCI image tar. Does not load into a daemon."""

from __future__ import annotations

import json
import re
import sys
import tarfile
from pathlib import Path

FILENAME_RE = re.compile(
    r"^(?P<name>.+)[_-](?P<tag>[A-Za-z0-9][\w.-]*)\.(?:tar\.gz|tgz|tar)$",
    re.IGNORECASE,
)


def archive_kind(path: Path) -> str:
    name = path.name.lower()
    if name.endswith(".tar.gz"):
        return ".tar.gz"
    if name.endswith(".tgz"):
        return ".tgz"
    if name.endswith(".tar"):
        return ".tar"
    return path.suffix.lower() or "(no extension)"


def member_bytes(archive: tarfile.TarFile, name: str) -> bytes | None:
    wanted = name.replace("\\", "/").lstrip("./")
    for member in archive.getmembers():
        if not member.isfile():
            continue
        current = member.name.replace("\\", "/").lstrip("./")
        if current == wanted or current.endswith("/" + wanted):
            handle = archive.extractfile(member)
            if handle is None:
                return None
            with handle:
                return handle.read()
    return None


def member_names(archive: tarfile.TarFile) -> list[str]:
    names: list[str] = []
    for member in archive.getmembers():
        if member.isfile():
            names.append(member.name.replace("\\", "/").lstrip("./"))
    return names


def parse_ref(raw: str) -> tuple[str, str]:
    ref = (raw or "").strip()
    if not ref or ref == "<none>:<none>" or ref.startswith("sha256:"):
        return "", ""
    if "://" in ref:
        ref = ref.split("://", 1)[1]
    if "/" in ref:
        first, rest = ref.split("/", 1)
        if "." in first or ":" in first or first == "localhost":
            ref = rest
    if ref.startswith("library/"):
        ref = ref[len("library/") :]
    if ":" in ref:
        name, tag = ref.rsplit(":", 1)
    else:
        name, tag = ref, "latest"
    name = name.strip("/")
    return name, tag


def from_filename(path: Path) -> tuple[str, str]:
    match = FILENAME_RE.match(path.name)
    if not match:
        return "", ""
    name = match.group("name").replace("_", "/").strip("/")
    if name.startswith("library/"):
        name = name[len("library/") :]
    return name, match.group("tag")


def validate(path: Path) -> dict:
    kind = archive_kind(path)
    if kind not in {".tar", ".tar.gz", ".tgz"}:
        return {"ok": False, "reason": f"expected docker save .tar/.tar.gz, got {kind}"}
    if path.stat().st_size <= 0:
        return {"ok": False, "reason": "file is empty"}

    try:
        with tarfile.open(path, mode="r:*") as archive:
            names = member_names(archive)
            manifest_raw = member_bytes(archive, "manifest.json")
            index_raw = member_bytes(archive, "index.json")
            oci_layout = member_bytes(archive, "oci-layout")
    except tarfile.TarError:
        return {"ok": False, "reason": "not a tar archive (docker save or OCI layout)"}

    name = tag = ""
    fmt = ""

    if manifest_raw:
        try:
            manifest = json.loads(manifest_raw.decode("utf-8"))
        except (UnicodeDecodeError, json.JSONDecodeError) as exc:
            return {"ok": False, "reason": f"invalid docker manifest.json: {exc}"}
        if not isinstance(manifest, list) or not manifest:
            return {"ok": False, "reason": "docker manifest.json is empty"}
        first = manifest[0] if isinstance(manifest[0], dict) else {}
        if not first.get("Config") or not first.get("Layers"):
            return {"ok": False, "reason": "docker manifest.json missing Config or Layers"}
        tags = first.get("RepoTags") or []
        if isinstance(tags, list) and tags:
            name, tag = parse_ref(str(tags[0]))
        fmt = "docker-archive"

    elif oci_layout is not None or index_raw is not None:
        if not index_raw:
            return {"ok": False, "reason": "OCI layout missing index.json"}
        try:
            json.loads(index_raw.decode("utf-8"))
        except (UnicodeDecodeError, json.JSONDecodeError) as exc:
            return {"ok": False, "reason": f"invalid OCI index.json: {exc}"}
        fmt = "oci-archive"

    else:
        return {"ok": False, "reason": "not a docker save tar (no manifest.json) or OCI image (no oci-layout/index.json)"}

    if not name:
        name, tag = from_filename(path)
    if not name:
        return {"ok": False, "reason": "no RepoTags in archive and filename is not <name>_<tag>.tar"}
    if not tag:
        tag = "latest"

    image_ref = f"{name}:{tag}"
    return {
        "ok": True,
        "reason": f"docker {fmt} {image_ref}",
        "package_id": name,
        "version": tag,
        "image_name": name,
        "image_tag": tag,
        "image_ref": image_ref,
        "archive_format": fmt,
        "repo_relpath": path.name,
        "members": len(names),
    }


def main(argv: list[str]) -> int:
    if len(argv) != 2:
        print("Usage: validate-docker.py <image.tar|image.tar.gz>", file=sys.stderr)
        return 2
    result = validate(Path(argv[1]))
    print(json.dumps(result))
    return 0 if result["ok"] else 1


if __name__ == "__main__":
    sys.exit(main(sys.argv))
