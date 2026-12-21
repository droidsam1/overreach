#!/usr/bin/env python3
"""Render a short device checklist from GitHub issue JSON."""

from __future__ import annotations

import argparse
import json
import re
import sys
from pathlib import Path

MAX_MINUTES = 10
SECTION = re.compile(r"^##\s+Device check\s*$", re.IGNORECASE | re.MULTILINE)
ITEM = re.compile(r"^-\s+Action:\s*(.*?)\s*\|\s*Observe:\s*(.*?)\s*\|\s*Minutes:\s*(\d+)\s*$")


def load_issues(path: Path) -> list[dict]:
    raw = sys.stdin.buffer.read() if str(path) == "-" else path.read_bytes()
    value = json.loads(raw.decode("utf-8-sig"))
    if isinstance(value, dict):
        value = value.get("items", [value])
    if not isinstance(value, list):
        raise ValueError("input must be a GitHub issue object or list of issue objects")
    return value


def checklist(issues: list[dict]) -> list[tuple[int, str, str, int]]:
    rows = []
    total = 0
    for issue in sorted(issues, key=lambda item: int(item.get("number", 0))):
        if issue.get("state", "open") != "open" or issue.get("pull_request") is not None:
            continue
        body = issue.get("body") or ""
        match = SECTION.search(body)
        if not match:
            continue
        tail = body[match.end():]
        tail = re.split(r"^##\s+", tail, maxsplit=1, flags=re.MULTILINE)[0]
        for line in tail.splitlines():
            line = line.strip()
            parsed = ITEM.match(line)
            if not parsed:
                if line.startswith("- Action:"):
                    raise ValueError(f"issue #{issue.get('number')}: expected Action, Observe and Minutes fields")
                continue
            action, observation, minutes = parsed.groups()
            minutes = int(minutes)
            if not action or not observation or minutes < 0:
                raise ValueError(f"issue #{issue.get('number')}: action, observation and non-negative minutes required")
            if total + minutes > MAX_MINUTES:
                return rows
            total += minutes
            rows.append((int(issue.get("number", 0)), action, observation, minutes))
    return rows


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("issues", type=Path, help="GitHub issue JSON file, synthetic fixture, or - for stdin")
    args = parser.parse_args()
    try:
        rows = checklist(load_issues(args.issues))
    except (OSError, json.JSONDecodeError, ValueError) as error:
        print(f"device-checklist: {error}", file=sys.stderr)
        return 2
    if not rows:
        print("No open issues contain a valid Device check section.", file=sys.stderr)
        return 1
    print("# iPhone device check (10 minutes maximum)\n")
    for index, (number, action, observation, minutes) in enumerate(rows, 1):
        duration = f"{minutes} min" if minutes else "setup before the timer"
        print(f"{index}. [ ] Issue #{number}: {action} (observe: {observation}; {duration})")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
