#!/usr/bin/env python3
"""Run the offline checks once and send failures back to the agent."""
import json
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]


def check_on_stop(event):
    if event.get("stop_hook_active"):
        return 0
    try:
        result = subprocess.run(
            [sys.executable, "scripts/check-local.py", "--fast"], cwd=ROOT,
            stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True, errors="replace",
        )
    except OSError as error:
        print(f"Could not run scripts/check-local.py --fast: {error}", file=sys.stderr)
        return 2
    if result.returncode:
        print("Fix the failures and rerun python3 scripts/check-local.py --fast.", file=sys.stderr)
        print(result.stdout.strip(), file=sys.stderr)
        return 2
    return 0


if __name__ == "__main__":
    sys.exit(check_on_stop(json.load(sys.stdin.buffer)))
