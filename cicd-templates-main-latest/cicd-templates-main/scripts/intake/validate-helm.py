#!/usr/bin/env python3
"""Inspect a packaged Helm chart (.tgz). Does not run helm or deploy."""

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
    if kind not in {".tar.gz", ".tgz"}:
        return {"ok": False, "reason": f"expected helm chart .tgz/.tar.gz, got {kind}"}
    if path.stat().st_size <= 0:
        return {"ok": False, "reason": "file is empty"}

    chart_text = ""
    try:
        with tarfile.open(path) as archive:
            members = [m for m in archive.getmembers() if m.isfile()]
            for member in members:
                if local_basename(member.name) == "chart.yaml":
                    chart_text = read_member(archive, member)
                    break
    except tarfile.TarError:
        return {"ok": False, "reason": "not a tar/tgz archive"}

    if not chart_text:
        return {"ok": False, "reason": "no Chart.yaml in archive (not a packaged helm chart)"}

    fields = top_level_yaml_fields(chart_text)
    name = fields.get("name", "").strip()
    version = fields.get("version", "").strip()
    if not name or not version:
        return {"ok": False, "reason": "Chart.yaml missing name or version"}

    return {
        "ok": True,
        "reason": f"helm chart {name} {version}",
        "package_id": name,
        "version": version,
        "repo_relpath": f"{name}/{path.name}",
    }


def main(argv: list[str]) -> int:
    if len(argv) != 2:
        print("Usage: validate-helm.py <chart.tgz>", file=sys.stderr)
        return 2
    result = validate(Path(argv[1]))
    print(json.dumps(result))
    return 0 if result["ok"] else 1


if __name__ == "__main__":
    sys.exit(main(sys.argv))
