#!/usr/bin/env python3
"""Basic Windows EXE check: .exe extension, non-empty, MZ header."""

from __future__ import annotations

import json
import re
import sys
from pathlib import Path

MZ_MAGIC = b"MZ"
FILENAME_RE = re.compile(
    r"^(.+?)[-_](\d+(?:\.\d+)*)(?:[-_].*)?\.exe$",
    re.IGNORECASE,
)


def validate(path: Path) -> dict:
    if path.suffix.lower() != ".exe":
        return {"ok": False, "reason": f"expected .exe, got {path.suffix or '(no extension)'}"}
    size = path.stat().st_size
    if size <= 0:
        return {"ok": False, "reason": "file is empty"}
    with path.open("rb") as handle:
        magic = handle.read(2)
    if magic != MZ_MAGIC:
        return {"ok": False, "reason": "not a Windows EXE (missing MZ header)"}

    package_id = path.stem
    version = ""
    match = FILENAME_RE.match(path.name)
    if match:
        package_id, version = match.groups()

    return {
        "ok": True,
        "reason": f"exe {package_id}" + (f" {version}" if version else f" ({size} bytes)"),
        "package_id": package_id,
        "version": version,
    }


def main(argv: list[str]) -> int:
    if len(argv) != 2:
        print("Usage: validate-exe.py <file.exe>", file=sys.stderr)
        return 2
    result = validate(Path(argv[1]))
    print(json.dumps(result))
    return 0 if result["ok"] else 1


if __name__ == "__main__":
    sys.exit(main(sys.argv))
