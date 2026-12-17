#!/usr/bin/env python3
"""Intake results JSON/Markdown helper. Status values are additive per file."""

from __future__ import annotations

import json
import os
import sys
from datetime import datetime, timezone
from typing import Any

VALID_STATUSES = {
    "downloaded",
    "validation_failed",
    "validated",
    "publish_skipped_exists",
    "published",
    "publish_failed",
    "scan_failed",
    "scan_passed",
    "promoted",
    "promote_failed",
    "already_trusted",
    "blocked_sibling",
}


def results_path() -> str:
    path = os.environ.get("INTAKE_RESULTS_JSON", "").strip()
    if not path:
        work = os.environ.get("INTAKE_WORK_DIR", "intake-work")
        path = os.path.join(work, "results.json")
    return path


def report_path() -> str:
    path = os.environ.get("INTAKE_REPORT_MD", "").strip()
    if not path:
        work = os.environ.get("INTAKE_WORK_DIR", "intake-work")
        path = os.path.join(work, "intake-report.md")
    return path


def load() -> dict[str, Any]:
    path = results_path()
    if not os.path.isfile(path):
        return {
            "package_type": os.environ.get("INGEST_PACKAGE_TYPE", ""),
            "source_uri": os.environ.get("INGEST_SOURCE_URI", ""),
            "updated_at": "",
            "items": [],
        }
    with open(path, encoding="utf-8") as handle:
        return json.load(handle)


def save(data: dict[str, Any]) -> None:
    path = results_path()
    os.makedirs(os.path.dirname(path) or ".", exist_ok=True)
    data["updated_at"] = datetime.now(timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")
    with open(path, "w", encoding="utf-8") as handle:
        json.dump(data, handle, indent=2)
        handle.write("\n")


def find_item(data: dict[str, Any], name: str) -> dict[str, Any] | None:
    for item in data["items"]:
        if item.get("name") == name:
            return item
    return None


def cmd_init() -> int:
    data = {
        "package_type": os.environ.get("INGEST_PACKAGE_TYPE", ""),
        "source_uri": os.environ.get("INGEST_SOURCE_URI", ""),
        "updated_at": "",
        "items": [],
    }
    save(data)
    print(f"[INFO] Initialized results at {results_path()}")
    return 0


def cmd_add(name: str, status: str, reason: str = "", **extra: str) -> int:
    if status not in VALID_STATUSES:
        print(f"[ERROR] Invalid status '{status}'", file=sys.stderr)
        return 1
    data = load()
    item = find_item(data, name)
    if item is None:
        item = {"name": name, "status": status, "reason": reason}
        data["items"].append(item)
    else:
        item["status"] = status
        if reason:
            item["reason"] = reason
        elif status not in {
            "validation_failed",
            "publish_failed",
            "scan_failed",
            "promote_failed",
            "blocked_sibling",
        }:
            item["reason"] = reason
    for key, value in extra.items():
        if value != "":
            item[key] = value
    save(data)
    return 0


def cmd_list_status(*statuses: str) -> int:
    wanted = set(statuses)
    data = load()
    for item in data["items"]:
        if item.get("status") in wanted:
            print(item["name"])
    return 0


def maven_module_key(name: str) -> str:
    lower = name.lower()
    for suffix in (".pom", ".jar", ".war", ".ear", ".aar"):
        if lower.endswith(suffix):
            return name[: -len(suffix)]
    return name


def cmd_block_maven_siblings() -> int:
    """Keep a Maven GAV together: if jar/pom of the same module failed, do not continue the rest."""
    blocking = {"validation_failed", "publish_failed", "scan_failed"}
    leave = {"already_trusted", "promoted", "blocked_sibling"}
    data = load()
    groups: dict[str, list[dict[str, Any]]] = {}
    for item in data.get("items", []):
        groups.setdefault(maven_module_key(item.get("name") or ""), []).append(item)

    blocked = 0
    for members in groups.values():
        blockers = [m for m in members if m.get("status") in blocking]
        if not blockers:
            continue
        src = blockers[0]
        reason = (
            f"same Maven GAV as {src.get('name')} ({src.get('status')}); "
            "not promoting a partial coordinate"
        )
        for item in members:
            if item.get("status") in blocking or item.get("status") in leave:
                continue
            item["status"] = "blocked_sibling"
            item["reason"] = reason
            print(item.get("name") or "")
            blocked += 1
    if blocked:
        save(data)
    return 0


def cmd_report() -> int:
    data = load()
    items = data.get("items", [])
    def scan_waived(item: dict[str, Any]) -> bool:
        return str(item.get("scan_waived") or "").lower() in {"1", "true", "yes"}

    promoted = [i for i in items if i.get("status") in {"promoted", "already_trusted"}]
    still_q = [
        i
        for i in items
        if i.get("status")
        in {"published", "scan_failed", "scan_passed", "promote_failed", "publish_skipped_exists", "blocked_sibling"}
    ]
    failed = [
        i
        for i in items
        if i.get("status")
        in {"validation_failed", "publish_failed", "scan_failed", "promote_failed", "blocked_sibling"}
        or scan_waived(i)
    ]
    incomplete = [i for i in items if i.get("status") in {"downloaded", "validated"}]

    lines = [
        "# Artifact intake report",
        "",
        f"- Package type: `{data.get('package_type', '')}`",
        f"- Source: `{data.get('source_uri', '')}`",
        f"- Generated (UTC): `{data.get('updated_at', '')}`",
        "",
        "## Counts",
        "",
        f"- Total files: **{len(items)}**",
        f"- Promoted to trusted: **{len(promoted)}**",
        f"- Remain in quarantine: **{len(still_q)}**",
        f"- Incomplete (not published yet): **{len(incomplete)}**",
        f"- Failed (validation/publish/scan/promote): **{len(failed)}**",
        "",
        "## Per file",
        "",
        "| File | Status | Detail |",
        "| --- | --- | --- |",
    ]
    for item in items:
        reason = (item.get("reason") or "").replace("|", "\\|")
        lines.append(f"| `{item.get('name', '')}` | `{item.get('status', '')}` | {reason} |")
    lines.append("")

    text = "\n".join(lines)
    path = report_path()
    os.makedirs(os.path.dirname(path) or ".", exist_ok=True)
    with open(path, "w", encoding="utf-8") as handle:
        handle.write(text)

    # GitLab job logs do not render Markdown; print a plain block for the console.
    print("========== Artifact intake report ==========")
    print(f"Package type : {data.get('package_type', '')}")
    print(f"Source       : {data.get('source_uri', '')}")
    print(f"Generated    : {data.get('updated_at', '')}")
    print("--------------------------------------------")
    print(f"Total files             : {len(items)}")
    print(f"Promoted to trusted     : {len(promoted)}")
    print(f"Remain in quarantine    : {len(still_q)}")
    print(f"Incomplete (not published yet): {len(incomplete)}")
    print(f"Failed                  : {len(failed)}")
    print("--------------------------------------------")
    if not items:
        print("No files processed.")
    else:
        name_w = max(4, max(len(str(i.get("name", ""))) for i in items))
        status_w = max(6, max(len(str(i.get("status", ""))) for i in items))
        print(f"{'FILE'.ljust(name_w)}  {'STATUS'.ljust(status_w)}  DETAIL")
        for item in items:
            print(
                f"{str(item.get('name', '')).ljust(name_w)}  "
                f"{str(item.get('status', '')).ljust(status_w)}  "
                f"{item.get('reason') or ''}"
            )
    print("============================================")
    print(f"[INFO] Markdown report: {path}")
    if failed:
        print("[INFO] One or more files failed; pipeline should fail after this report.")
        return 1
    if not items:
        print("[ERROR] No files were processed.", file=sys.stderr)
        return 1
    return 0


def main(argv: list[str]) -> int:
    if len(argv) < 2:
        print(
            "Usage: results.py init|add|list-status|block-maven-siblings|report [args]",
            file=sys.stderr,
        )
        return 2
    cmd = argv[1]
    if cmd == "init":
        return cmd_init()
    if cmd == "add":
        if len(argv) < 4:
            print("Usage: results.py add <name> <status> [reason] [key=value...]", file=sys.stderr)
            return 2
        extra: dict[str, str] = {}
        reason = ""
        for token in argv[4:]:
            if "=" in token and token.split("=", 1)[0].isidentifier():
                key, value = token.split("=", 1)
                extra[key] = value
            else:
                reason = token if not reason else f"{reason} {token}"
        return cmd_add(argv[2], argv[3], reason, **extra)
    if cmd == "list-status":
        if len(argv) < 3:
            print("Usage: results.py list-status <status> [status...]", file=sys.stderr)
            return 2
        return cmd_list_status(*argv[2:])
    if cmd == "block-maven-siblings":
        return cmd_block_maven_siblings()
    if cmd == "report":
        return cmd_report()
    print(f"[ERROR] Unknown command {cmd}", file=sys.stderr)
    return 2


if __name__ == "__main__":
    sys.exit(main(sys.argv))
