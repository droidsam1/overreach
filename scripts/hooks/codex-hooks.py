"""Adapt supported Codex events to the shared repository checks."""

import json
from pathlib import Path
import re
import runpy
import sys


HERE = Path(__file__).resolve().parent
PATCH_TARGET = re.compile(r"^\*\*\* (?:(?:Add|Delete|Update) File|Move to): (.+)$", re.MULTILINE)


def main(event):
    if event.get("hook_event_name") == "Stop":
        stop = runpy.run_path(str(HERE / "check-on-stop.py"))
        return stop["check_on_stop"](event)
    if event.get("hook_event_name") != "PreToolUse":
        return 0

    protection = runpy.run_path(str(HERE / "protect-coaching-files.py"))
    cwd = event.get("cwd", str(HERE.parents[1]))
    command = event.get("tool_input", {}).get("command", "")
    tool = event.get("tool_name")
    reason = None
    if tool == "apply_patch":
        for path in PATCH_TARGET.findall(command):
            reason = protection["protected_reason"](path.strip(), cwd)
            if reason:
                break
    elif tool == "Bash":
        reason = protection["bash_reason"](command, cwd)
    if reason:
        print(reason, file=sys.stderr)
        return 2
    return 0


if __name__ == "__main__":
    sys.exit(main(json.load(sys.stdin.buffer)))
