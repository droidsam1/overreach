#!/usr/bin/env python3
"""A `fix(...)` PR adds or changes a test, so the bug it fixes cannot come back unnoticed.

Passes when the PR title is not a fix, its scope has nothing to test (ci, docs, build, deps, l10n), the diff
against the base touches a test file, or the PR body has a line `No regression test: <reason>`.

Reads the title and body from PR_TITLE and PR_BODY (CI), otherwise from the current branch's PR via `gh`.
Without a PR it passes with a note.

Usage: scripts/check-fix-tests.py [--base origin/main]
"""
import argparse
import json
import os
import re
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
FIX = re.compile(r"^fix(?:\(([^)]*)\))?!?:")
UNTESTABLE_SCOPES = {"ci", "docs", "build", "deps", "l10n"}
WAIVER = re.compile(r"^\s*No regression test:\s*\S", re.M | re.I)


def is_test(path):
    return "/Tests/" in path or path.startswith("App/UITests/") or re.match(r"scripts/test-[^/]+\.py$", path)


def pull_request():
    if "PR_TITLE" in os.environ:
        return os.environ["PR_TITLE"], os.environ.get("PR_BODY", "")
    try:
        result = subprocess.run(["gh", "pr", "view", "--json", "title,body"], cwd=ROOT, capture_output=True)
    except OSError:
        return None
    if result.returncode != 0:
        return None
    data = json.loads(result.stdout)
    return data["title"], data["body"] or ""


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--base", default="origin/main")
    args = parser.parse_args()

    pr = pull_request()
    if pr is None:
        print("SKIP fix-tests: no PR for this branch yet; CI checks it on the PR.")
        return 0
    title, body = pr
    match = FIX.match(title)
    scopes = {scope.strip() for scope in (match.group(1) or "").split(",")} if match else set()
    if not match or (scopes and scopes <= UNTESTABLE_SCOPES):
        print("PASS fix-tests: not a fix that needs a test")
        return 0
    if WAIVER.search(body):
        print("PASS fix-tests: waived in the PR body")
        return 0
    common = subprocess.check_output(["git", "merge-base", args.base, "HEAD"], cwd=ROOT, text=True).strip()
    paths = subprocess.check_output(["git", "diff", "--name-only", common, "HEAD"], cwd=ROOT, text=True).split()
    tests = [path for path in paths if is_test(path)]
    if tests:
        print(f"PASS fix-tests: {len(tests)} test file(s) changed")
        return 0
    print("FAIL fix-tests: this fix changes no test. Add a test that fails without the fix (Presentation or Core "
          "tests reach most bugs; App/UITests for a flow). If nothing can test it, add a line to the PR body: "
          "`No regression test: <reason>`.")
    return 1


if __name__ == "__main__":
    sys.exit(main())
