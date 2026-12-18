#!/usr/bin/env python3
"""Check or regenerate the physical line budget for Swift source files."""

import argparse
import json
import subprocess
import sys
from pathlib import Path, PurePosixPath

ROOT = Path(__file__).resolve().parent.parent
BUDGET = "scripts/file-size-budget.json"
LIMIT = 500
WRITE_COMMAND = "python3 scripts/file-size-budget.py --write"


def is_source(path):
    parts = PurePosixPath(path).parts
    return path.endswith(".swift") and (
        (len(parts) >= 3 and parts[:2] == ("App", "Sources"))
        or (len(parts) >= 4 and parts[0] == "Packages" and parts[2] == "Sources")
    )


def git(root, *args):
    return subprocess.check_output(["git", *args], cwd=root)


def line_count(content):
    return len(content.splitlines())


def source_sizes(root):
    paths = git(root, "ls-files", "--cached", "--others", "--exclude-standard", "-z")
    return {
        path: line_count((root / path).read_bytes())
        for path in paths.decode("utf-8").split("\0")
        if is_source(path) and (root / path).is_file()
    }


def read_budget(content):
    budget = json.loads(content)
    if not isinstance(budget, dict):
        raise ValueError(f"{BUDGET} must contain a JSON object")
    for path, limit in budget.items():
        if not is_source(path) or type(limit) is not int or limit <= LIMIT:
            raise ValueError(f"Invalid budget for {path!r}: {limit!r}")
    return budget


def base_budget(root, base, paths):
    entries = git(root, "ls-tree", "-r", "--name-only", "-z", base, "--", BUDGET, "App/Sources", "Packages")
    files = set(entries.decode("utf-8").split("\0"))
    if BUDGET in files:
        return read_budget(git(root, "show", f"{base}:{BUDGET}"))

    # Bootstrap against source sizes on main before the first budget lands.
    return {path: line_count(git(root, "show", f"{base}:{path}")) for path in paths if path in files}


def check(root, base):
    sizes = source_sizes(root)
    budget = read_budget((root / BUDGET).read_bytes())
    baseline = base_budget(root, base, budget)
    errors = []
    for path, limit in sorted(budget.items()):
        previous = baseline.get(path, LIMIT)
        if limit > previous:
            errors.append(f"{path}: budget increased from {previous} to {limit} against {base}")
    for path, size in sorted(sizes.items()):
        limit = budget.get(path, LIMIT)
        if size > limit:
            errors.append(f"{path}: {size} lines exceeds the {limit}-line limit")

    undersized = [path for path, limit in budget.items() if sizes.get(path, 0) < limit]
    if undersized:
        print(f"Lower or remove budgets for smaller or deleted files with `{WRITE_COMMAND}`.")
        errors.extend(f"{path}: budget exceeds current file size ({sizes.get(path, 0)} lines, budget {budget[path]})"
                      for path in sorted(undersized))
    for error in errors:
        print(error, file=sys.stderr)
    return bool(errors)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    mode = parser.add_mutually_exclusive_group(required=True)
    mode.add_argument("--check", action="store_true")
    mode.add_argument("--write", action="store_true")
    parser.add_argument("--base", default="origin/main", help="Git ref for budget comparisons")
    args = parser.parse_args()
    try:
        if args.write:
            budget = {path: size for path, size in source_sizes(ROOT).items() if size > LIMIT}
            (ROOT / BUDGET).write_bytes((json.dumps(budget, indent=2, sort_keys=True) + "\n").encode("utf-8"))
            return 0
        return check(ROOT, args.base)
    except (OSError, ValueError, subprocess.CalledProcessError) as error:
        print(error, file=sys.stderr)
        return 1


if __name__ == "__main__":
    sys.exit(main())
