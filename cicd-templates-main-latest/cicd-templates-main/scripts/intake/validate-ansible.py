#!/usr/bin/env python3
"""Inspect an Ansible collection or role archive. Does not install to galaxy."""

from __future__ import annotations

import json
import sys
import tarfile
from pathlib import Path


def local_basename(name: str) -> str:
    return name.replace("\\", "/").rstrip("/").split("/")[-1].lower()


def top_level_yaml_fields(text: str) -> dict[str, str]:
    fields: dict[str, str] = {}
    for raw in text.splitlines():
        line = raw.split("#", 1)[0].rstrip()
        if not line or line[0] in " \t":
            continue
        if ":" not in line:
            continue
        key, _, value = line.partition(":")
        fields[key.strip()] = value.strip().strip("'\"")
    return fields


def read_member(archive: tarfile.TarFile, member: tarfile.TarInfo) -> str:
    handle = archive.extractfile(member)
    if handle is None:
        return ""
    with handle:
        return handle.read().decode("utf-8", errors="replace")


def archive_kind(path: Path) -> str:
    name = path.name.lower()
    if name.endswith(".tar.gz"):
        return ".tar.gz"
    if name.endswith(".tgz"):
        return ".tgz"
    if name.endswith(".tar"):
        return ".tar"
    return path.suffix.lower() or "(no extension)"


def validate(path: Path) -> dict:
    kind = archive_kind(path)
    if kind not in {".tar.gz", ".tgz", ".tar"}:
        return {"ok": False, "reason": f"expected .tar.gz/.tgz collection or role, got {kind}"}
    if path.stat().st_size <= 0:
        return {"ok": False, "reason": "file is empty"}

    galaxy_text = ""
    manifest_text = ""
    role_meta = False
    names: list[str] = []
    try:
        with tarfile.open(path) as archive:
            members = [m for m in archive.getmembers() if m.isfile()]
            names = [m.name.replace("\\", "/") for m in members]
            for member in members:
                base = local_basename(member.name)
                lowered = member.name.replace("\\", "/").lower()
                if base == "galaxy.yml" and not galaxy_text:
                    galaxy_text = read_member(archive, member)
                elif base == "manifest.json" and not manifest_text:
                    manifest_text = read_member(archive, member)
                elif lowered.endswith("meta/main.yml"):
                    role_meta = True
    except tarfile.TarError:
        return {"ok": False, "reason": "not a tar/tgz archive"}

    namespace = name = version = ""
    kind = ""

    if manifest_text:
        try:
            data = json.loads(manifest_text)
        except json.JSONDecodeError as exc:
            return {"ok": False, "reason": f"invalid MANIFEST.json: {exc}"}
        info = data.get("collection_info") if isinstance(data, dict) else None
        if isinstance(info, dict):
            namespace = str(info.get("namespace") or "").strip()
            name = str(info.get("name") or "").strip()
            version = str(info.get("version") or "").strip()
            kind = "collection"

    if not name and galaxy_text:
        fields = top_level_yaml_fields(galaxy_text)
        namespace = fields.get("namespace", namespace)
        name = fields.get("name", "")
        version = fields.get("version", "")
        kind = "collection"

    if not name and role_meta:
        name = path.name.split(".")[0]
        return {"ok": True, "reason": f"ansible role {name}", "package_id": name, "version": ""}

    if not name:
        has_roles_layout = any("/tasks/" in n or n.endswith("/tasks/main.yml") for n in names)
        if has_roles_layout:
            name = path.name.split(".")[0]
            return {"ok": True, "reason": f"ansible role {name}", "package_id": name, "version": ""}
        return {"ok": False, "reason": "no galaxy.yml, MANIFEST.json, or role meta/main.yml in archive"}

    package_id = f"{namespace}.{name}" if namespace else name
    reason = f"ansible {kind} {package_id}".strip()
    if version:
        reason = f"{reason} {version}"
    return {"ok": True, "reason": reason, "package_id": package_id, "version": version}


def main(argv: list[str]) -> int:
    if len(argv) != 2:
        print("Usage: validate-ansible.py <collection-or-role.tgz>", file=sys.stderr)
        return 2
    result = validate(Path(argv[1]))
    print(json.dumps(result))
    return 0 if result["ok"] else 1


if __name__ == "__main__":
    sys.exit(main(sys.argv))
