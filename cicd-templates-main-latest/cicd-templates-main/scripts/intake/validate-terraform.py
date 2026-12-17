#!/usr/bin/env python3
"""Inspect a Terraform provider zip (filename or binary inside). Does not install."""

from __future__ import annotations

import json
import re
import sys
import zipfile
from pathlib import Path

FILENAME_RE = re.compile(
    r"^(?:terraform-provider-)?([A-Za-z0-9][\w-]*)_(\d+\.\d+\.\d+[^_]*)_([a-z0-9]+)_([a-z0-9]+)\.zip$",
    re.IGNORECASE,
)
INNER_RE = re.compile(r"(?:^|/)terraform-provider-([^/_]+)(?:_|$)", re.IGNORECASE)


def validate(path: Path) -> dict:
    if path.suffix.lower() != ".zip":
        return {"ok": False, "reason": f"expected provider .zip, got {path.suffix or '(no extension)'}"}
    if path.stat().st_size <= 0:
        return {"ok": False, "reason": "file is empty"}

    name = version = os_name = arch = ""
    match = FILENAME_RE.match(path.name)
    if match:
        name, version, os_name, arch = match.groups()

    try:
        with zipfile.ZipFile(path) as archive:
            bad = archive.testzip()
            if bad is not None:
                return {"ok": False, "reason": f"corrupt zip member {bad}"}
            members = archive.namelist()
    except zipfile.BadZipFile:
        return {"ok": False, "reason": "not a zip archive"}

    if not name:
        for member in members:
            inner = INNER_RE.search(member)
            if inner:
                name = inner.group(1)
                break
        if not name:
            return {
                "ok": False,
                "reason": "not a terraform provider zip (name terraform-provider-<name>_<ver>_<os>_<arch>.zip)",
            }

    package_id = name
    detail = f"terraform provider {package_id}"
    if version:
        detail = f"{detail} {version}"
    if os_name and arch:
        detail = f"{detail} {os_name}_{arch}"
    return {
        "ok": True,
        "reason": detail,
        "package_id": package_id,
        "version": version,
    }


def main(argv: list[str]) -> int:
    if len(argv) != 2:
        print("Usage: validate-terraform.py <provider.zip>", file=sys.stderr)
        return 2
    result = validate(Path(argv[1]))
    print(json.dumps(result))
    return 0 if result["ok"] else 1


if __name__ == "__main__":
    sys.exit(main(sys.argv))
