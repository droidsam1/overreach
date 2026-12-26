#!/usr/bin/env python3
"""Claude Code Stop hook: run the fast local checks before the agent ends its turn.

Exit 2 hands the failures back to the agent. It does so once: when the turn already continues because of a Stop hook
(`stop_hook_active`), the hook passes. It checks the checkout it lives in, not other worktrees.
"""

import json
import os
from pathlib import Path
import subprocess
import sys

CHECK = Path(__file__).resolve().parents[1] / "check-local.py"
# Below the hook timeout in .claude/settings.json, so a stuck check is reported instead of killed silently.
TIMEOUT_SECONDS = 100


def main():
    try:
        event = json.load(sys.stdin)
    except ValueError:
        event = {}
    if event.get("stop_hook_active"):
        return 0
    command = [sys.executable, str(CHECK), "--fast"]
    # UTF-8 mode through the environment also reaches check-repo.py, which check-local.py starts.
    environment = {**os.environ, "PYTHONUTF8": "1"}
    try:
        result = subprocess.run(
            command, env=environment, stdin=subprocess.DEVNULL, capture_output=True, encoding="utf-8", errors="replace",
            timeout=TIMEOUT_SECONDS,
        )
    except subprocess.TimeoutExpired:
        output = f"The checks did not finish in {TIMEOUT_SECONDS} seconds."
    else:
        if result.returncode == 0:
            return 0
        output = (result.stdout + result.stderr).strip()
    print(f"Fast local checks failed. Fix what this session's changes caused and report the rest to the user. "
          f"Rerun: `python3 scripts/check-local.py --fast` (Windows: `py -3`).\n{output}", file=sys.stderr)
    return 2


if __name__ == "__main__":
    sys.stderr.reconfigure(encoding="utf-8", errors="backslashreplace")
    sys.exit(main())
