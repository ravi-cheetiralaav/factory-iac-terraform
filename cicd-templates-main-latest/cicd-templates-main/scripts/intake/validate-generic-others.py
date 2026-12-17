#!/usr/bin/env python3
"""Basic catch-all for Generic 'others': non-empty file with a name."""

from __future__ import annotations

import json
import sys
from pathlib import Path


def validate(path: Path) -> dict:
    if not path.name or path.name in {".", ".."}:
        return {"ok": False, "reason": "missing file name"}
    size = path.stat().st_size
    if size <= 0:
        return {"ok": False, "reason": "file is empty"}

    package_id = path.stem or path.name
    return {
        "ok": True,
        "reason": f"generic-others {path.name} ({size} bytes)",
        "package_id": package_id,
        "version": "",
    }


def main(argv: list[str]) -> int:
    if len(argv) != 2:
        print("Usage: validate-generic-others.py <file>", file=sys.stderr)
        return 2
    result = validate(Path(argv[1]))
    print(json.dumps(result))
    return 0 if result["ok"] else 1


if __name__ == "__main__":
    sys.exit(main(sys.argv))
