#!/usr/bin/env python3
"""Basic Debian package check: .deb extension, non-empty, ar archive magic."""

from __future__ import annotations

import json
import re
import sys
from pathlib import Path

DEB_MAGIC = b"!<arch>\n"
# name_version_arch.deb
FILENAME_RE = re.compile(
    r"^(.+)_([^_]+)_([^_]+)\.deb$",
    re.IGNORECASE,
)


def validate(path: Path) -> dict:
    if path.suffix.lower() != ".deb":
        return {"ok": False, "reason": f"expected .deb, got {path.suffix or '(no extension)'}"}
    size = path.stat().st_size
    if size <= 0:
        return {"ok": False, "reason": "file is empty"}
    with path.open("rb") as handle:
        magic = handle.read(8)
    if magic != DEB_MAGIC:
        return {"ok": False, "reason": "not a Debian package (missing ar !<arch> magic)"}

    package_id = path.stem
    version = ""
    match = FILENAME_RE.match(path.name)
    if match:
        package_id, version, arch = match.groups()
        version = f"{version}_{arch}"

    return {
        "ok": True,
        "reason": f"debian {package_id}" + (f" {version}" if version else f" ({size} bytes)"),
        "package_id": package_id,
        "version": version,
    }


def main(argv: list[str]) -> int:
    if len(argv) != 2:
        print("Usage: validate-debian.py <file.deb>", file=sys.stderr)
        return 2
    result = validate(Path(argv[1]))
    print(json.dumps(result))
    return 0 if result["ok"] else 1


if __name__ == "__main__":
    sys.exit(main(sys.argv))
