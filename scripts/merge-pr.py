#!/usr/bin/env python3
"""Merge a PR once its checks pass, then delete its branches.

Replaces `gh pr merge --delete-branch`, which fails after merging when `main` is checked out in another worktree.
Steps: wait for the checks on the PR head, squash-merge, delete the remote branch, delete the local branch when no
worktree has it checked out, and print the command that removes the PR's worktree.

Usage: scripts/merge-pr.py [PR number | URL | branch]   (default: the current branch's PR)
Exit codes: 0 merged, 1 checks failed or merge refused, 2 checks still pending at --timeout.
"""
import argparse
import json
import subprocess
import sys
import time
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
FAILED = {"FAILURE", "ERROR", "CANCELLED", "TIMED_OUT", "ACTION_REQUIRED", "STARTUP_FAILURE"}
PASSED = {"SUCCESS", "NEUTRAL", "SKIPPED"}


def gh(*args, check=True):
    for attempt in range(3):
        result = subprocess.run(["gh", *args], cwd=ROOT, capture_output=True)
        out = result.stdout.decode("utf-8", errors="replace")
        err = result.stderr.decode("utf-8", errors="replace").strip()
        if result.returncode == 0 or not check:
            return result.returncode, out, err
        if "auth login" in err or "401" in err:
            sys.exit("gh is not authenticated. Run `gh auth status`; if the token is bad, ask the user to run "
                     "`gh auth login`.")
        if attempt == 2 or not any(word in err.lower() for word in ("http 5", "timeout", "connection")):
            sys.exit(f"gh {' '.join(args)} failed: {err}")
        time.sleep(5 * (attempt + 1))


def view(pr):
    fields = "number,state,headRefName,title,url,mergeable,statusCheckRollup"
    args = ["pr", "view", "--json", fields] + ([pr] if pr else [])
    return json.loads(gh(*args)[1])


def check_state(rollup):
    """Return (state, failed names) where state is passed, failed or pending."""
    if not rollup:
        return "pending", []
    failed, pending = [], False
    for check in rollup:
        name = check.get("name") or check.get("context") or "check"
        if "status" in check:  # GitHub Actions check run
            outcome = check.get("conclusion") if check["status"] == "COMPLETED" else None
        else:  # commit status
            outcome = {"PENDING": None, "EXPECTED": None}.get(check.get("state"), check.get("state"))
        if outcome is None:
            pending = True
        elif outcome in FAILED:
            failed.append(name)
        elif outcome not in PASSED:
            pending = True
    if failed:
        return "failed", failed
    return ("pending" if pending else "passed"), []


def wait_for_checks(pr, interval, timeout):
    deadline = time.monotonic() + timeout
    last = None
    while True:
        data = view(pr)
        if data["state"] != "OPEN":
            return data
        state, failed = check_state(data["statusCheckRollup"])
        if state != last:
            print(f"#{data['number']}: checks {state}", flush=True)
            last = state
        if state == "passed":
            return data
        if state == "failed":
            sys.exit(f"#{data['number']}: failed checks: {', '.join(failed)}. "
                     f"Read them with `scripts/ci-failures.py {data['number']}`.")
        if time.monotonic() > deadline:
            hint = (" No checks were reported: push a commit to start CI." if not data["statusCheckRollup"] else "")
            print(f"#{data['number']}: checks still pending after {timeout}s.{hint}")
            sys.exit(2)
        time.sleep(interval)


def worktrees():
    """Map branch name to worktree path."""
    out = subprocess.run(["git", "worktree", "list", "--porcelain"], cwd=ROOT, capture_output=True,
                         text=True, check=True).stdout
    result, path = {}, None
    for line in out.splitlines():
        if line.startswith("worktree "):
            path = line[len("worktree "):]
        elif line.startswith("branch refs/heads/"):
            result[line[len("branch refs/heads/"):]] = path
    return result


def clean_up(branch):
    code, _, err = gh("api", "-X", "DELETE", f"repos/{{owner}}/{{repo}}/git/refs/heads/{branch}", check=False)
    if code == 0:
        print(f"Deleted remote branch {branch}")
    elif "Reference does not exist" in err or "404" in err or "422" in err:
        print(f"Remote branch {branch} was already deleted")
    else:
        print(f"WARN could not delete remote branch {branch}: {err}")

    path = worktrees().get(branch)
    if path:
        print(f"Branch {branch} is checked out in {path}. When you are done there, remove it from another "
              f"directory with: git worktree remove {path} && git branch -D {branch}")
        return
    exists = subprocess.run(["git", "rev-parse", "--verify", "--quiet", f"refs/heads/{branch}"], cwd=ROOT,
                            capture_output=True).returncode == 0
    if exists:
        subprocess.run(["git", "branch", "-D", branch], cwd=ROOT, check=True, capture_output=True)
        print(f"Deleted local branch {branch}")


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("pr", nargs="?", help="PR number, URL or branch (default: current branch)")
    parser.add_argument("--interval", type=int, default=30, help="Seconds between check polls")
    parser.add_argument("--timeout", type=int, default=3600, help="Seconds to wait for pending checks")
    args = parser.parse_args()

    data = wait_for_checks(args.pr, args.interval, args.timeout)
    number, branch = str(data["number"]), data["headRefName"]
    if data["state"] == "CLOSED":
        sys.exit(f"#{number} is closed without merging.")
    if data["state"] == "OPEN":
        if data["mergeable"] == "CONFLICTING":
            sys.exit(f"#{number} conflicts with its base. Rebase on origin/main, run check-local.py and push.")
        code, out, err = gh("pr", "merge", number, "--squash", check=False)
        if code != 0 and view(number)["state"] != "MERGED":
            sys.exit(f"#{number}: merge refused: {err or out}")
        print(f"Merged #{number}: {data['title']}")
    else:
        print(f"#{number} was already merged")
    clean_up(branch)
    return 0


if __name__ == "__main__":
    sys.stdout.reconfigure(errors="backslashreplace")
    sys.exit(main())
