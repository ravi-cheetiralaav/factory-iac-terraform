#!/usr/bin/env python3
"""Inspect a .nupkg without installing it: zip + .nuspec id/version."""

from __future__ import annotations

import json
import sys
import zipfile
import xml.etree.ElementTree as ET
from pathlib import Path


def local_name(tag: str) -> str:
    if "}" in tag:
        return tag.split("}", 1)[1]
    return tag


def read_metadata(root: ET.Element) -> tuple[str, str]:
    package_id = ""
    version = ""
    for child in root.iter():
        name = local_name(child.tag).lower()
        if name == "id" and child.text and not package_id:
            package_id = child.text.strip()
        if name == "version" and child.text and not version:
            version = child.text.strip()
    return package_id, version


def validate(path: Path) -> dict:
    if path.suffix.lower() != ".nupkg":
        return {"ok": False, "reason": f"expected .nupkg, got {path.suffix or '(no extension)'}"}
    if path.stat().st_size <= 0:
        return {"ok": False, "reason": "file is empty"}
    try:
        with zipfile.ZipFile(path) as archive:
            bad = archive.testzip()
            if bad is not None:
                return {"ok": False, "reason": f"corrupt zip member {bad}"}
            nuspecs = [name for name in archive.namelist() if name.lower().endswith(".nuspec")]
            if not nuspecs:
                return {"ok": False, "reason": "no .nuspec inside nupkg"}
            root = ET.fromstring(archive.read(nuspecs[0]))
    except zipfile.BadZipFile:
        return {"ok": False, "reason": "not a zip/nupkg archive"}
    except ET.ParseError as exc:
        return {"ok": False, "reason": f"invalid nuspec xml: {exc}"}

    package_id, version = read_metadata(root)
    if not package_id or not version:
        return {"ok": False, "reason": "nuspec missing id or version"}
    return {
        "ok": True,
        "reason": f"nuget {package_id} {version}",
        "package_id": package_id,
        "version": version,
    }


def main(argv: list[str]) -> int:
    if len(argv) != 2:
        print("Usage: validate-nuget.py <file.nupkg>", file=sys.stderr)
        return 2
    result = validate(Path(argv[1]))
    print(json.dumps(result))
    return 0 if result["ok"] else 1


if __name__ == "__main__":
    sys.exit(main(sys.argv))
