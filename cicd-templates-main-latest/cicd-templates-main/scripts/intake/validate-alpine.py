#!/usr/bin/env python3
"""Basic Alpine package check: .apk extension, gzip control tar, .PKGINFO."""

from __future__ import annotations

import gzip
import io
import json
import sys
import tarfile
from pathlib import Path, PurePosixPath

GZIP_MAGIC = b"\x1f\x8b"
ZIP_MAGIC = b"PK\x03\x04"


def _pkginfo_fields(payload: bytes) -> dict[str, str]:
    fields: dict[str, str] = {}
    for line in payload.decode("utf-8", errors="replace").splitlines():
        if "=" not in line:
            continue
        key, value = line.split("=", 1)
        fields[key.strip()] = value.strip()
    return fields


def validate(path: Path) -> dict:
    if path.suffix.lower() != ".apk":
        return {"ok": False, "reason": f"expected .apk, got {path.suffix or '(no extension)'}"}
    size = path.stat().st_size
    if size <= 0:
        return {"ok": False, "reason": "file is empty"}
    with path.open("rb") as handle:
        magic = handle.read(4)
    if magic.startswith(ZIP_MAGIC):
        return {"ok": False, "reason": "Android package (zip); Alpine packages are gzip"}
    if not magic.startswith(GZIP_MAGIC):
        return {"ok": False, "reason": "not an Alpine package (missing gzip magic)"}

    try:
        with gzip.open(path, "rb") as compressed:
            control = compressed.read()
        with tarfile.open(fileobj=io.BytesIO(control), mode="r:") as archive:
            pkginfo = None
            for member in archive.getmembers():
                # lstrip("./") would turn ".PKGINFO" into "PKGINFO".
                if PurePosixPath(member.name).name != ".PKGINFO":
                    continue
                extracted = archive.extractfile(member)
                pkginfo = extracted.read() if extracted is not None else b""
                break
    except (OSError, tarfile.TarError, EOFError) as exc:
        return {"ok": False, "reason": f"not an Alpine package ({exc.__class__.__name__})"}

    if pkginfo is None:
        return {"ok": False, "reason": "not an Alpine package (control tar has no .PKGINFO)"}

    fields = _pkginfo_fields(pkginfo)
    package_id = fields.get("pkgname") or path.stem
    version = fields.get("pkgver", "")
    reason = f"alpine {package_id}" + (f" {version}" if version else f" ({size} bytes)")
    return {
        "ok": True,
        "reason": reason,
        "package_id": package_id,
        "version": version,
    }


def main(argv: list[str]) -> int:
    if len(argv) != 2:
        print("Usage: validate-alpine.py <file.apk>", file=sys.stderr)
        return 2
    result = validate(Path(argv[1]))
    print(json.dumps(result))
    return 0 if result["ok"] else 1


if __name__ == "__main__":
    sys.exit(main(sys.argv))
