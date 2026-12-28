#!/usr/bin/env python3
"""Helper utilities for JSONC-safe config merging and Openbox rc.xml patching."""

import argparse
import json
import os
import re
import shutil
import sys
import tempfile
import xml.etree.ElementTree as ET


def strip_jsonc(text: str) -> str:
    """Strip // line comments, /* */ block comments, and trailing commas outside strings."""
    out: list[str] = []
    i = 0
    n = len(text)
    in_string = False

    while i < n:
        ch = text[i]
        if in_string:
            out.append(ch)
            if ch == "\\" and i + 1 < n:
                out.append(text[i + 1])
                i += 2
                continue
            if ch == '"':
                in_string = False
            i += 1
            continue

        if ch == '"':
            in_string = True
            out.append(ch)
            i += 1
            continue

        if ch == "/" and i + 1 < n:
            nxt = text[i + 1]
            if nxt == "/":
                i += 2
                while i < n and text[i] != "\n":
                    i += 1
                continue
            if nxt == "*":
                i += 2
                while i + 1 < n and not (text[i] == "*" and text[i + 1] == "/"):
                    if text[i] == "\n":
                        out.append("\n")
                    i += 1
                i += 2
                continue

        out.append(ch)
        i += 1

    cleaned = "".join(out)

    # Remove trailing commas before } or ] outside double-quoted strings.
    result: list[str] = []
    i = 0
    n = len(cleaned)
    in_string = False

    while i < n:
        ch = cleaned[i]
        if in_string:
            result.append(ch)
            if ch == "\\" and i + 1 < n:
                result.append(cleaned[i + 1])
                i += 2
                continue
            if ch == '"':
                in_string = False
            i += 1
            continue

        if ch == '"':
            in_string = True
            result.append(ch)
            i += 1
            continue

        if ch == ",":
            j = i + 1
            while j < n and cleaned[j] in " \t\r\n":
                j += 1
            if j < n and cleaned[j] in "}]":
                i += 1
                continue

        result.append(ch)
        i += 1

    return "".join(result)


def atomic_write_with_backup(path: str, content: str) -> None:
    """Create a .bak copy of path (if it exists) and atomically replace path."""
    parent = os.path.dirname(os.path.abspath(path)) or "."
    if os.path.exists(path):
        shutil.copy2(path, f"{path}.bak")

    fd, tmp_path = tempfile.mkstemp(prefix=".tmp-", dir=parent)
    try:
        with os.fdopen(fd, "w", encoding="utf-8", newline="\n") as fh:
            fh.write(content)
        if os.path.exists(path):
            shutil.copymode(path, tmp_path)
        os.replace(tmp_path, path)
    except Exception:
        try:
            os.unlink(tmp_path)
        except OSError:
            pass
        raise


def cmd_merge_json(args: argparse.Namespace) -> int:
    with open(args.defaults_file, "r", encoding="utf-8") as fh:
        defaults = json.load(fh)
    if not isinstance(defaults, dict):
        print(f"Defaults file is not a JSON object: {args.defaults_file}", file=sys.stderr)
        return 1

    with open(args.target_file, "r", encoding="utf-8-sig") as fh:
        raw_target = fh.read()

    stripped = strip_jsonc(raw_target)
    try:
        target = json.loads(stripped)
    except json.JSONDecodeError as exc:
        print(f"Failed to parse target JSON/JSONC ({args.target_file}): {exc}", file=sys.stderr)
        return 1

    if not isinstance(target, dict):
        print(f"Target file is not a JSON object: {args.target_file}", file=sys.stderr)
        return 1

    if args.keys:
        keys = [k.strip() for k in args.keys.split(",") if k.strip()]
    else:
        keys = list(defaults.keys())

    added: list[str] = []
    for key in keys:
        if key not in defaults:
            continue
        if key not in target:
            target[key] = defaults[key]
            added.append(key)

    if not added:
        print("UNCHANGED")
        return 0

    rendered = json.dumps(target, indent=2, ensure_ascii=False) + "\n"
    atomic_write_with_backup(args.target_file, rendered)
    print(f"UPDATED: {', '.join(added)}")
    return 0


DIALOG_RULE_BLOCK = """  <!-- antigravity-dialog-rules -->
  <application type="dialog">
    <decor>yes</decor>
    <maximized>no</maximized>
    <layer>above</layer>
    <focus>yes</focus>
    <position force="yes">
      <x>center</x>
      <y>center</y>
    </position>
  </application>
"""


def cmd_patch_openbox_rc(args: argparse.Namespace) -> int:
    rc_path = args.rc_xml_file
    with open(rc_path, "r", encoding="utf-8") as fh:
        content = fh.read()

    if "antigravity-dialog-rules" in content:
        print("UNCHANGED")
        return 0

    updated = content

    # Ensure <focusNew>yes</focusNew> inside <focus>...</focus>
    focus_pattern = re.compile(r"(<focus\b[^>]*>)(.*?)(</focus>)", re.DOTALL)
    focus_match = focus_pattern.search(updated)
    if focus_match:
        focus_open, focus_body, focus_close = focus_match.groups()
        if re.search(r"<focusNew\b[^>]*>.*?</focusNew>", focus_body, re.DOTALL):
            new_focus_body = re.sub(
                r"<focusNew\b[^>]*>.*?</focusNew>",
                "<focusNew>yes</focusNew>",
                focus_body,
                count=1,
                flags=re.DOTALL,
            )
        else:
            new_focus_body = f"{focus_body}\n  <focusNew>yes</focusNew>\n"
        updated = (
            updated[: focus_match.start()]
            + focus_open
            + new_focus_body
            + focus_close
            + updated[focus_match.end() :]
        )

    # Insert dialog application rule before </applications>, or create section before </openbox_config>
    if "</applications>" in updated:
        updated = updated.replace(
            "</applications>",
            f"{DIALOG_RULE_BLOCK}</applications>",
            1,
        )
    elif "</openbox_config>" in updated:
        apps_block = f"<applications>\n{DIALOG_RULE_BLOCK}</applications>\n"
        updated = updated.replace(
            "</openbox_config>",
            f"{apps_block}</openbox_config>",
            1,
        )
    else:
        print(f"Unsupported Openbox rc.xml structure: {rc_path}", file=sys.stderr)
        return 1

    try:
        ET.fromstring(updated)
    except ET.ParseError as exc:
        print(f"Patched XML is invalid ({rc_path}): {exc}", file=sys.stderr)
        return 1

    atomic_write_with_backup(rc_path, updated)
    print("UPDATED")
    return 0


def main() -> int:
    parser = argparse.ArgumentParser(description="Antigravity container config helper")
    subparsers = parser.add_subparsers(dest="command", required=True)

    merge_parser = subparsers.add_parser("merge-json", help="Merge missing default keys into JSON/JSONC")
    merge_parser.add_argument("target_file")
    merge_parser.add_argument("defaults_file")
    merge_parser.add_argument("--keys", default="", help="Comma-separated subset of keys to manage")
    merge_parser.set_defaults(func=cmd_merge_json)

    rc_parser = subparsers.add_parser("patch-openbox-rc", help="Ensure Openbox dialog rules and focusNew")
    rc_parser.add_argument("rc_xml_file")
    rc_parser.set_defaults(func=cmd_patch_openbox_rc)

    args = parser.parse_args()
    return args.func(args)


if __name__ == "__main__":
    sys.exit(main())
