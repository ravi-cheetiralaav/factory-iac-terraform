#!/usr/bin/env python3
"""Basic RPM check: .rpm extension, non-empty, RPM lead magic."""

from __future__ import annotations

import json
import re
import sys
from pathlib import Path

RPM_MAGIC = b"\xed\xab\xee\xdb"
# name-version-release.arch.rpm (loose)
FILENAME_RE = re.compile(
    r"^(.+)-([^-]+)-([^-]+)\.([^.]+)\.rpm$",
    re.IGNORECASE,
)


def validate(path: Path) -> dict:
    if path.suffix.lower() != ".rpm":
        return {"ok": False, "reason": f"expected .rpm, got {path.suffix or '(no extension)'}"}
    size = path.stat().st_size
    if size <= 0:
        return {"ok": False, "reason": "file is empty"}
    with path.open("rb") as handle:
        magic = handle.read(4)
    if magic != RPM_MAGIC:
        return {"ok": False, "reason": "not an RPM (missing RPM lead magic)"}

    package_id = path.stem
    version = ""
    match = FILENAME_RE.match(path.name)
    if match:
        package_id, version, release, arch = match.groups()
        version = f"{version}-{release}.{arch}"

    return {
        "ok": True,
        "reason": f"rpm {package_id}" + (f" {version}" if version else f" ({size} bytes)"),
        "package_id": package_id,
        "version": version,
    }


def main(argv: list[str]) -> int:
    if len(argv) != 2:
        print("Usage: validate-rpm.py <file.rpm>", file=sys.stderr)
        return 2
    result = validate(Path(argv[1]))
    print(json.dumps(result))
    return 0 if result["ok"] else 1


if __name__ == "__main__":
    sys.exit(main(sys.argv))
