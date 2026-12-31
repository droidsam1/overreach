#!/usr/bin/env python3
"""Merge a PR after independent review and CI pass for its head, then delete its branches.

Replaces `gh pr merge --delete-branch`, which fails after merging when `main` is checked out in another worktree.
A macOS job may be skipped only when scripts/ci_scope.py says the PR's files do not need it.
Steps: wait for CI, verify the review for that head, squash-merge, delete the remote branch, delete the local branch when no
worktree has it checked out, and print the command that removes the PR's worktree.

Usage: scripts/merge-pr.py [PR number | URL | branch]   (default: the current branch's PR)
       scripts/merge-pr.py --queue NUMBER@FULL_SHA ... [--rebase-behind]
Queue only trusted, handed-off PRs. Process in order, leaving branches for their owners.
Optional rebases run the PR's local checks in a disposable checkout. A failure stops the queue.
Exit codes: 0 merged, 1 checks failed or merge refused, 2 checks still pending at --timeout.
"""
import argparse
import json
import re
import subprocess
import sys
import tempfile
import time
from pathlib import Path

import ci_scope
from pr_checks import (ACCESSIBILITY_JOB, ADVISORY_JOBS, APPLE_JOB, CI_JOBS, SCOPE_JOB, latest_checks,
                       missing_jobs)
from review_record import latest_review

ROOT = Path(__file__).resolve().parent.parent
FAILED = {"FAILURE", "ERROR", "CANCELLED", "TIMED_OUT", "ACTION_REQUIRED", "STARTUP_FAILURE"}
PASSED = {"SUCCESS", "NEUTRAL", "SKIPPED"}
MAX_PR_FILES = 3000  # GitHub lists no more files than this for a PR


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
    fields = ("number,state,headRefName,headRefOid,title,url,mergeable,statusCheckRollup,"
              "baseRefName,isDraft,isCrossRepository,mergeStateStatus,body,changedFiles")
    args = ["pr", "view", "--json", fields] + ([pr] if pr else [])
    return json.loads(gh(*args)[1])


def require_review(data):
    number = data["number"]
    body = data.get("body") or ""
    if "Claimed with `scripts/claim-task.py`. Work in progress." in body:
        sys.exit(f"#{number}: complete the PR body before merging.")
    body = re.sub(r"<!--.*?(?:-->|\Z)", "", body, flags=re.DOTALL)
    section = re.search(r"^##[ \t]+What and why[ \t]*\r?\n(.*?)(?=^#{1,2}[ \t]|\Z)",
                        body, re.MULTILINE | re.DOTALL)
    if not section or not section[1].strip():
        sys.exit(f"#{number}: complete the PR body before merging.")
    _, output, _ = gh("api", "--paginate", "--slurp", f"repos/{{owner}}/{{repo}}/issues/{number}/comments")
    comments = [comment for page in json.loads(output) for comment in page]
    review = latest_review(comments, data["headRefOid"])
    if review is None or review["verdict"] != "pass":
        sys.exit(f"#{number}: a passing independent review is required for the current head.")

def pr_paths(data):
    """Old and new names of every file the PR changes, or None when the whole list cannot be read."""
    # A failed request is retried and then stops the script with the API error, not as a failed check.
    _, output, _ = gh("api", "--paginate", "--slurp", f"repos/{{owner}}/{{repo}}/pulls/{data['number']}/files")
    try:
        files = [file for page in json.loads(output) for file in page]
        if len(files) != data["changedFiles"] or len(files) >= MAX_PR_FILES:
            return None
        return [file[key] for file in files for key in ("filename", "previous_filename") if key in file]
    except (KeyError, TypeError, ValueError):
        return None


def skippable_jobs(data):
    """The skipped macOS jobs to accept: the scope job succeeded and the PR's files do not need them."""
    checks = latest_checks(data["statusCheckRollup"] or [])
    skipped = {check.get("name") for check in checks if check.get("conclusion") == "SKIPPED"}
    skipped &= {APPLE_JOB, ACCESSIBILITY_JOB}
    scopes = [check.get("conclusion") for check in checks if check.get("name") == SCOPE_JOB]
    if not skipped or not scopes or any(conclusion != "SUCCESS" for conclusion in scopes):
        return set()
    paths = pr_paths(data)
    if not paths:
        return set()
    apple, ui = ci_scope.scope(paths)
    return {job for job, needed in ((APPLE_JOB, apple), (ACCESSIBILITY_JOB, ui)) if job in skipped and not needed}


def check_state(rollup, skippable=frozenset(), advisory=None):
    """Return (state, failed names) where state is passed, failed or pending.

    A required job must succeed, unless it was skipped and is in `skippable`. An advisory job must still finish,
    but its failure is added to `advisory` instead of failing the PR.
    """
    if not rollup:
        return "pending", []
    failed, pending = [], False
    for check in latest_checks(rollup):
        name = check.get("name") or check.get("context") or "check"
        if "status" in check:  # GitHub Actions check run
            outcome = check.get("conclusion") if check["status"] == "COMPLETED" else None
        else:  # commit status
            outcome = {"PENDING": None, "EXPECTED": None}.get(check.get("state"), check.get("state"))
        if outcome is None:
            pending = True
        elif outcome in FAILED or (check.get("name") in CI_JOBS and outcome in PASSED - {"SUCCESS"}
                                   and not (outcome == "SKIPPED" and check.get("name") in skippable)):
            if check.get("name") not in ADVISORY_JOBS:
                failed.append(name)
            elif advisory is not None:
                advisory.append(f"{name} ({outcome.lower()})")
        elif outcome not in PASSED:
            pending = True
    if failed:
        return "failed", failed
    return ("pending" if pending else "passed"), []


def rebase(data):
    """Rebase one trusted head, without switching or resetting the owner's branch."""
    ref = "refs/heads/" + data["headRefName"]
    old = data["headRefOid"]

    def git(*args, cwd=ROOT):
        return subprocess.check_output(["git", *args], cwd=cwd, encoding="utf-8").strip()

    with tempfile.TemporaryDirectory() as directory:
        path = Path(directory) / "checkout"
        git("clone", "--no-local", "--no-checkout", "--single-branch", "--branch", data["headRefName"],
            git("remote", "get-url", "origin"), str(path))
        if git("rev-parse", "HEAD", cwd=path) != old:
            sys.exit("Remote head changed before rebase.")
        git("restore", "--source=HEAD", "--staged", "--worktree", ".", cwd=path)
        git("fetch", "origin", "refs/heads/main:refs/remotes/origin/main", cwd=path)
        base = git("rev-parse", "origin/main", cwd=path)
        git("-c", "rerere.enabled=false", "rebase", base, cwd=path)
        new = git("rev-parse", "HEAD", cwd=path)
        if new in {old, base}:
            sys.exit("Rebase produced no new PR head. Check the branch and base.")
        subprocess.run([sys.executable, "scripts/check-local.py"], cwd=path, check=True)
        git("push", f"--force-with-lease={ref}:{old}", "origin", f"{new}:{ref}", cwd=path)
        print(f"#{data['number']} rebased to {new}", flush=True)
        return new


def wait_for_checks(pr, interval, timeout, expected=None, update=False):
    deadline = time.monotonic() + timeout
    last = previous = None
    while True:
        data = view(pr)
        if data["isCrossRepository"]:
            sys.exit("Only same-repository PRs are supported.")
        if data["state"] != "OPEN":
            return data
        if data["isDraft"]:
            sys.exit(f"#{pr}: expected a ready PR in this repository.")
        if previous and data["headRefOid"] == previous and time.monotonic() < deadline:
            time.sleep(interval)
            continue
        if expected and (data["headRefOid"] != expected or data["baseRefName"] != "main"):
            sys.exit(f"#{pr}: head or base changed. Confirm the handoff again.")
        if data["mergeable"] == "CONFLICTING":
            sys.exit(f"#{pr}: conflict. Return to the branch owner for resolution.")
        if expected and data["mergeStateStatus"] == "BEHIND":
            if not update:
                sys.exit(f"#{pr}: behind main. Ask the owner to rebase or authorize --rebase-behind.")
            previous = expected
            try:
                expected = rebase(data)
            except subprocess.CalledProcessError as error:
                sys.exit(f"#{pr}: rebase, local checks or push failed ({error.returncode}). Return to owner.")
            update = False
            last = None
            continue
        advisory = []
        state, failed = check_state(data["statusCheckRollup"], skippable_jobs(data), advisory)
        if state == "passed" and missing_jobs(data["statusCheckRollup"]):
            state = "pending"
        if state != last:
            print(f"#{data['number']}: checks {state}", flush=True)
            last = state
        if state == "passed" and data["mergeable"] == "MERGEABLE":
            for check in advisory:
                print(f"WARN #{data['number']}: {check} did not pass and does not block the merge. "
                      f"Read it with `scripts/ci-failures.py {data['number']}`.", flush=True)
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
        if Path(path).resolve() == ROOT.resolve():
            print(f"WARN branch {branch} is checked out in the merge-pr.py repository ({path}); "
                  "keeping the local branch")
            return
        status = subprocess.run(["git", "-C", path, "status", "--porcelain"], capture_output=True,
                                text=True, check=True).stdout
        if status:
            print(f"WARN branch {branch} has uncommitted changes in {path}; keeping the worktree and local branch")
            return
        subprocess.run(["git", "worktree", "remove", "--", path], cwd=ROOT, check=True, capture_output=True)
        print(f"Removed clean worktree {path}")
    exists = subprocess.run(["git", "rev-parse", "--verify", "--quiet", f"refs/heads/{branch}"], cwd=ROOT,
                            capture_output=True).returncode == 0
    if exists:
        subprocess.run(["git", "branch", "-d", branch], cwd=ROOT, check=True, capture_output=True)
        print(f"Deleted local branch {branch}")


def merge(pr, interval, timeout, expected=None, update=False):
    data = wait_for_checks(pr, interval, timeout, expected, update)
    number = str(data["number"])
    if data["state"] == "CLOSED":
        sys.exit(f"#{number} is closed without merging.")
    if data["state"] == "OPEN":
        require_review(data)
        code, out, err = gh("pr", "merge", number, "--squash", "--match-head-commit",
                            data["headRefOid"], check=False)
        if code != 0 and view(number)["state"] != "MERGED":
            sys.exit(f"#{number}: merge refused: {err or out}")
        print(f"Merged #{number}: {data['title']}", flush=True)
    else:
        print(f"#{number} was already merged")
    if not expected:
        clean_up(data["headRefName"])


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("pr", nargs="?", help="PR number, URL or branch (default: current branch)")
    parser.add_argument("--queue", nargs="+", help="authorized PRs in order, each NUMBER@FULL_SHA")
    parser.add_argument("--rebase-behind", action="store_true", help="allow one clean rebase per queued PR")
    parser.add_argument("--interval", type=int, default=30, help="Seconds between check polls")
    parser.add_argument("--timeout", type=int, default=3600, help="Seconds to wait for pending checks")
    args = parser.parse_args()

    if min(args.interval, args.timeout) < 1:
        parser.error("interval and timeout must be positive")
    if args.queue:
        if args.pr or not all(re.fullmatch(r"[1-9]\d*@[0-9a-f]{40}", item) for item in args.queue):
            parser.error("use --queue NUMBER@FULL_SHA ... without a positional PR")
        for item in args.queue:
            number, head = item.split("@")
            merge(number, args.interval, args.timeout, head, args.rebase_behind)
    elif args.rebase_behind:
        parser.error("--rebase-behind requires --queue")
    else:
        merge(args.pr, args.interval, args.timeout)
    return 0


if __name__ == "__main__":
    sys.stdout.reconfigure(errors="backslashreplace")
    sys.exit(main())
