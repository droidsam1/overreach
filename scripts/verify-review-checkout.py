#!/usr/bin/env python3
"""Verify the reviewer is in the assigned worktree at the assigned commit."""

import argparse
from pathlib import Path
import re
import subprocess


def git(*args):
    return subprocess.check_output(["git", *args], text=True, encoding="utf-8").strip()


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("worktree", type=Path, help="Absolute path supplied by the coordinator")
    parser.add_argument("sha", help="Full commit SHA supplied by the coordinator")
    args = parser.parse_args()
    if not args.worktree.is_absolute() or not re.fullmatch(r"[a-f0-9]{40}", args.sha):
        parser.error("Provide an absolute worktree path and a full lowercase commit SHA.")
    try:
        assigned = args.worktree.resolve(strict=True)
        root = Path(git("rev-parse", "--show-toplevel")).resolve(strict=True)
        cwd = Path.cwd().resolve()
        head = git("rev-parse", "HEAD")
    except (OSError, RuntimeError, subprocess.CalledProcessError) as error:
        parser.exit(1, f"Could not verify review checkout: {error}\n")
    if cwd != assigned or root != assigned or head != args.sha:
        parser.exit(1, f"Expected checkout {assigned} at {args.sha}; found {root} at {head} (cwd {cwd}).\n")
    print(f"Verified review checkout {root} at {head}.")


if __name__ == "__main__":
    main()
