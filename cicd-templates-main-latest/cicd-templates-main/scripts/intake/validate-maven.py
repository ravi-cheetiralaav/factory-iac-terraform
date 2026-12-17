#!/usr/bin/env python3
"""Inspect a Maven .jar or .pom and return GAV layout path (same idea as Dependency_management script 02)."""

from __future__ import annotations

import json
import re
import sys
import zipfile
import xml.etree.ElementTree as ET
from pathlib import Path

# Old parent POMs use HTML entities such as &oslash;. XML does not define those.
_UNDEFINED_ENTITY = re.compile(r"&(?!amp;|lt;|gt;|quot;|apos;|#)\w+;")


def local_name(tag: str) -> str:
    if "}" in tag:
        return tag.split("}", 1)[1]
    return tag


def parse_properties(text: str) -> dict[str, str]:
    values: dict[str, str] = {}
    for raw in text.splitlines():
        line = raw.strip()
        if not line or line.startswith("#") or "=" not in line:
            continue
        key, _, value = line.partition("=")
        values[key.strip()] = value.strip()
    return values


def child_text(parent: ET.Element, wanted: str) -> str:
    for child in list(parent):
        if local_name(child.tag).lower() == wanted and child.text:
            return child.text.strip()
    return ""


def gav_from_pom(root: ET.Element) -> tuple[str, str, str]:
    group = child_text(root, "groupid")
    artifact = child_text(root, "artifactid")
    version = child_text(root, "version")
    parent = None
    for child in list(root):
        if local_name(child.tag).lower() == "parent":
            parent = child
            break
    if parent is not None:
        group = group or child_text(parent, "groupid")
        version = version or child_text(parent, "version")
    return group, artifact, version


def repo_relpath(group: str, artifact: str, version: str, filename: str) -> str:
    return f"{group.replace('.', '/')}/{artifact}/{version}/{filename}"


def pom_root(path: Path) -> ET.Element:
    text = path.read_text(encoding="utf-8")
    try:
        return ET.fromstring(text)
    except ET.ParseError:
        return ET.fromstring(_UNDEFINED_ENTITY.sub(" ", text))


def validate_pom(path: Path) -> dict:
    try:
        root = pom_root(path)
    except ET.ParseError as exc:
        return {"ok": False, "reason": f"invalid pom xml: {exc}"}
    except OSError as exc:
        return {"ok": False, "reason": f"cannot read pom: {exc}"}
    group, artifact, version = gav_from_pom(root)
    if not group or not artifact or not version:
        return {"ok": False, "reason": "pom missing groupId, artifactId, or version"}
    return {
        "ok": True,
        "reason": f"maven pom {group}:{artifact}:{version}",
        "package_id": f"{group}:{artifact}",
        "version": version,
        "repo_relpath": repo_relpath(group, artifact, version, path.name),
    }


def jar_result(group: str, artifact: str, version: str, filename: str, reason: str) -> dict:
    return {
        "ok": True,
        "reason": reason,
        "package_id": f"{group}:{artifact}",
        "version": version,
        "repo_relpath": repo_relpath(group, artifact, version, filename),
    }


def gav_from_pom_file(path: Path) -> tuple[str, str, str] | None:
    try:
        root = pom_root(path)
    except (ET.ParseError, OSError):
        return None
    group, artifact, version = gav_from_pom(root)
    if not group or not artifact or not version:
        return None
    return group, artifact, version


def find_sibling_pom(path: Path) -> Path | None:
    exact = path.with_suffix(".pom")
    if exact.is_file():
        return exact
    # Classifier jars sit next to the main pom: foo-1.2.3-no_aop.jar + foo-1.2.3.pom.
    stem = path.stem
    matches = [pom for pom in path.parent.glob("*.pom") if stem.startswith(pom.stem + "-")]
    if len(matches) == 1:
        return matches[0]
    return None


def validate_jar(path: Path) -> dict:
    props: dict[str, str] | None = None
    try:
        with zipfile.ZipFile(path) as archive:
            bad = archive.testzip()
            if bad is not None:
                return {"ok": False, "reason": f"corrupt zip member {bad}"}
            props_names = [
                name
                for name in archive.namelist()
                if name.replace("\\", "/").lower().endswith("pom.properties")
                and "/maven/" in name.replace("\\", "/").lower()
            ]
            if props_names:
                props = parse_properties(archive.read(props_names[0]).decode("utf-8", errors="replace"))
    except zipfile.BadZipFile:
        return {"ok": False, "reason": "not a zip/jar archive"}

    sibling = find_sibling_pom(path)
    sibling_gav = gav_from_pom_file(sibling) if sibling is not None else None

    if props is not None:
        group = props.get("groupId", "").strip()
        artifact = props.get("artifactId", "").strip()
        version = props.get("version", "").strip()
        if not group or not artifact or not version:
            return {"ok": False, "reason": "pom.properties missing groupId, artifactId, or version"}
        # Shaded jars keep the original library's pom.properties. The pom beside
        # the jar is the coordinate Maven requests, so that GAV wins.
        if sibling is not None and sibling_gav and sibling_gav != (group, artifact, version):
            sg, sa, sv = sibling_gav
            return jar_result(
                sg,
                sa,
                sv,
                path.name,
                (
                    f"maven jar {sg}:{sa}:{sv} (GAV from {sibling.name}; "
                    f"jar pom.properties said {group}:{artifact}:{version})"
                ),
            )
        return jar_result(group, artifact, version, path.name, f"maven jar {group}:{artifact}:{version}")

    # Maven resolves the jar from the POM coordinate. Many jars (junit 4.13.2
    # included) ship no META-INF/maven/.../pom.properties. The sibling POM is enough.
    if sibling_gav:
        group, artifact, version = sibling_gav
        return jar_result(
            group,
            artifact,
            version,
            path.name,
            f"maven jar {group}:{artifact}:{version} (GAV from {sibling.name})",
        )

    return {
        "ok": False,
        "reason": "jar has no META-INF/maven/.../pom.properties and no sibling .pom (cannot derive GAV)",
    }


def validate(path: Path) -> dict:
    suffix = path.suffix.lower()
    if path.stat().st_size <= 0:
        return {"ok": False, "reason": "file is empty"}
    if suffix == ".pom":
        return validate_pom(path)
    if suffix == ".jar":
        return validate_jar(path)
    return {"ok": False, "reason": f"expected .jar or .pom, got {path.suffix or '(no extension)'}"}


def main(argv: list[str]) -> int:
    if len(argv) != 2:
        print("Usage: validate-maven.py <file.jar|file.pom>", file=sys.stderr)
        return 2
    result = validate(Path(argv[1]))
    print(json.dumps(result))
    return 0 if result["ok"] else 1


if __name__ == "__main__":
    sys.exit(main(sys.argv))
