#!/usr/bin/env python3
"""Adapt Codex tool events to the shared repository guardrails."""

import json
from pathlib import Path
import runpy
import sys

HOOKS = Path(__file__).resolve().parent
PROTECTION = runpy.run_path(str(HOOKS / "protect-coaching-files.py"))
REASON = PROTECTION["REASON"]


def patch_paths(command):
    """Include both sides of moves as well as added, updated and deleted files."""
    prefixes = ("*** Add File: ", "*** Update File: ", "*** Delete File: ", "*** Move to: ")
    for line in command.splitlines():
        for prefix in prefixes:
            if line.startswith(prefix):
                yield line[len(prefix):]
                break


def main(event):
    if event.get("hook_event_name") == "Stop":
        return runpy.run_path(str(HOOKS / "check-on-stop.py"))["main"]()
    tool = event.get("tool_name")
    args = event.get("tool_input") or {}
    cwd = event.get("cwd") or "."
    command = args.get("command") or ""
    if tool == "apply_patch":
        denied = any(PROTECTION["protected"](path, cwd) for path in patch_paths(command))
    elif tool == "Bash":
        denied = PROTECTION["bash_writes"](command, cwd)
    else:
        denied = False
    if denied:
        print(REASON, file=sys.stderr)
        return 2
    return 0


if __name__ == "__main__":
    event = json.loads(sys.stdin.buffer.read().decode("utf-8"))
    # The shared Stop check reads its event from stdin.
    if event.get("hook_event_name") == "Stop":
        import io
        sys.stdin = io.StringIO(json.dumps(event))
    sys.exit(main(event))
