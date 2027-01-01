#!/usr/bin/env python3
"""Claim a task before writing code: pick it, open the claiming draft PR and confirm nobody claimed it first.

The window between reading docs/priorities.md and opening the claiming PR is where two agents pick the same task.
This script keeps it to seconds and resolves the race the same way for everyone: the older PR keeps the task
(scripts/check-task-claim.py applies the same rule in CI).

Usage:
  scripts/claim-task.py --next                 # first unclaimed "Ready to implement" task, then unlisted issues
  scripts/claim-task.py <issue URL | #N | docs/<file>.md#anchor>
  scripts/claim-task.py --none "<reason>"      # work outside the backlog (a user request)
Options:
  --worktree        create a sibling worktree without switching the current checkout
  --here            claim the current branch and its commits instead of a new branch from origin/main
  --branch NAME     branch name (default: task/<task>)
  --title TITLE     PR title (default: "chore(claim): <task>"; rename it when the work is ready)
  --trailer TEXT    line appended to the claim commit message (repeatable), e.g. a Co-Authored-By line
  --wait SECONDS    pause before the final check, so a PR opened at the same moment is visible (default 20)
  --dry-run         show the task --next would claim and why earlier tasks were skipped
  --batch COUNT     reserve up to 2 or 3 ready tasks with --next --worktree

Prints `CLAIMED <task> #<PR> <branch>`, the worktree path when requested, and the priorities item.
Exits 1 when nothing could be claimed.
"""
import argparse
import importlib.util
import json
import re
import secrets
import subprocess
import sys
import time
from datetime import datetime, timezone
from pathlib import Path

from priority_queue import ready_issues, unlisted_issues

ROOT = Path(__file__).resolve().parent.parent
_spec = importlib.util.spec_from_file_location("check_task_claim", ROOT / "scripts/check-task-claim.py")
claims = importlib.util.module_from_spec(_spec)
_spec.loader.exec_module(claims)

MAX_ATTEMPTS = 5
SELECTOR_FILES = (
    "scripts/claim-task.py",
    "scripts/check-task-claim.py",
    "scripts/priority_queue.py",
)


def git(*args, cwd=None, check=True):
    result = subprocess.run(["git", *args], cwd=cwd or ROOT, capture_output=True, encoding="utf-8")
    if check and result.returncode != 0:
        raise RuntimeError(result.stderr.strip() or f"git {' '.join(args)} failed")
    return result.stdout.strip()


def stale_selector_files():
    """List selector files that differ from origin/main in this checkout."""
    changed = []
    for path in SELECTOR_FILES:
        result = subprocess.run(
            ["git", "diff", "--quiet", "origin/main", "--", path], cwd=ROOT, capture_output=True
        )
        if result.returncode == 1:
            changed.append(path)
        elif result.returncode != 0:
            detail = result.stderr.decode("utf-8", errors="replace").strip()
            raise RuntimeError(detail or f"could not compare {path} with origin/main")
    return changed


def gh_write(method, path, fields):
    """REST only: GraphQL (`gh pr …`) is refused in some agent sandboxes."""
    args = ["gh", "api", "-X", method, path]
    for name, value in fields.items():
        if isinstance(value, bool):
            args += ["-F", f"{name}={str(value).lower()}"]
        else:
            args += ["-f", f"{name}={value}"]
    result = subprocess.run(args, cwd=ROOT, capture_output=True, encoding="utf-8")
    if result.returncode != 0:
        # gh prints the API's reason (for example the validation errors of a 422) on stdout.
        detail = " ".join(part.strip() for part in (result.stderr, result.stdout) if part.strip())
        raise RuntimeError(f"{detail or f'gh api {path} failed'}\nIf gh cannot open the PR here, open it as a draft "
                           "with the GitHub tool; its body starts with `Task: <link>`.")
    return json.loads(result.stdout or "{}")


def next_task(owner, repo, priorities, skip):
    """Return the first available issue and the reasons earlier rows were skipped."""
    claimed = {}
    for pull in sorted(open_pulls(owner, repo), key=claims.claim_order):
        claimed.setdefault(claims.task_key(pull.get("body")), pull)

    skipped = []
    for task in priorities:
        key = f"#{task.number}"
        if key in claimed:
            reason = f"claimed by PR #{claimed[key]['number']}"
        elif key in skip:
            reason = "already attempted this run"
        else:
            endpoint = f"repos/{owner}/{repo}/issues/{task.number}"
            issue = claims.gh(endpoint)
            if issue["state"] != "open":
                reason = "closed"
            elif issue.get("sub_issues_summary", {}).get("total", 0):
                reason = "umbrella issue with sub-issues"
            else:
                dependencies = claims.gh(f"{endpoint}/dependencies/blocked_by?per_page=100", paginate=True)
                blockers = [f"#{dependency['number']}" for dependency in dependencies
                            if dependency["state"] == "open"]
                if not blockers:
                    return task, skipped
                reason = "blocked by " + ", ".join(blockers)
        skipped.append(f"SKIP {key} - {reason}")
    return None, skipped


def claim_details(owner, repo, number, now=None):
    """Describe a skipped claim without affecting which task is selected."""
    endpoint = f"repos/{owner}/{repo}"
    try:
        pull = claims.gh(f"{endpoint}/pulls/{number}")
    except (RuntimeError, OSError, ValueError):
        return "state unknown, inactivity unknown, CI unknown"
    state = "draft" if pull.get("draft") else "ready"
    try:
        updated = claims.timestamp(pull["updated_at"])
        hours = max(0, ((now or datetime.now(timezone.utc)) - updated).total_seconds() // 3600)
        age = f"{int(hours)}h without activity"
    except (KeyError, TypeError, ValueError):
        age = "inactivity unknown"
    sha = (pull.get("head") or {}).get("sha")
    ci = "unknown"
    if sha:
        try:
            runs = claims.gh(f"{endpoint}/commits/{sha}/check-runs?per_page=100").get("check_runs", [])
            status = claims.gh(f"{endpoint}/commits/{sha}/status")
            statuses = status.get("state") if status.get("total_count", 0) else None
            conclusions = [run.get("conclusion") for run in runs]
            if statuses in ("failure", "error") or any(
                value in ("failure", "timed_out", "cancelled", "action_required", "startup_failure")
                for value in conclusions
            ):
                ci = "failing"
            elif any(run.get("status") != "completed" for run in runs) or statuses == "pending":
                ci = "pending"
            elif runs or statuses == "success":
                ci = "passing"
            else:
                ci = "no checks"
        except (RuntimeError, OSError, ValueError):
            pass
    return f"{state}, {age}, CI {ci}"


def describe_skip(reason, owner, repo):
    """Enrich displayed skips only; unavailable diagnostics never block selection."""
    match = re.fullmatch(r"(SKIP #\d+ - claimed by PR #(\d+))", reason)
    if not match:
        return reason
    return f"{reason} ({claim_details(owner, repo, match.group(2))})"


def slugify(text):
    return re.sub(r"[^a-z0-9]+", "-", text.lower()).strip("-")[:40] or "work"


def open_pulls(owner, repo):
    return claims.gh(f"repos/{owner}/{repo}/pulls?state=open&per_page=100", paginate=True)


def claim(owner, repo, link, args, slug):
    """Opens the draft PR from the requested checkout."""
    checkout = ROOT
    if args.here:
        branch = git("branch", "--show-current")
        if branch in ("", "main"):
            raise RuntimeError("--here needs a feature branch, not main or a detached HEAD.")
    elif args.worktree:
        suffix = secrets.token_hex(4)
        checkout = ROOT.parent / f"overreach-{slug}-{suffix}"
        branch = args.branch or f"task/{slug}-{suffix}"
        git("worktree", "add", "-b", branch, str(checkout), "origin/main")
        print(f"WORKTREE {checkout}", flush=True)
    else:
        branch = args.branch or "task/" + slug
        git("checkout", "-B", branch, "origin/main")
    if not args.here:
        message = f"chore(claim): {slug}"
        if args.trailer:
            message += "\n\n" + "\n".join(args.trailer)
        git("commit", "--allow-empty", "-m", message, cwd=checkout)
    git("-c", "push.negotiate=true", "push", "-u", "origin", branch, cwd=checkout)
    body = f"Task: {link}\n\nClaimed with `scripts/claim-task.py`. Work in progress."
    return gh_write("POST", f"repos/{owner}/{repo}/pulls", {
        "title": args.title or f"chore(claim): {slug}", "head": branch, "base": "main", "body": body, "draft": True,
    }) | {"branch": branch}


def first_claim(owner, repo, pull, key):
    """Return the oldest open claim that predates this one."""
    mine = claims.claim_order(pull)
    candidates = [
        other for other in open_pulls(owner, repo)
        if claims.task_key(other.get("body")) == key and claims.claim_order(other) < mine
    ]
    return min(candidates, key=claims.claim_order, default=None)


def claim_conflict(owner, repo, pull, key):
    """Explain why a newly opened claim must be withdrawn, if any."""
    if re.fullmatch(r"#\d+", key):
        issue = claims.gh(f"repos/{owner}/{repo}/issues/{key[1:]}")
        if issue["state"] != "open":
            return f"Issue {key} is closed."
        if issue.get("sub_issues_summary", {}).get("total", 0):
            return f"Issue {key} is an umbrella issue with sub-issues."
    winner = first_claim(owner, repo, pull, key)
    if winner:
        return f"PR #{winner['number']} claimed {key} first."
    return None


def withdraw(owner, repo, pull, reason):
    gh_write("PATCH", f"repos/{owner}/{repo}/pulls/{pull['number']}", {"state": "closed"})
    gh_write("POST", f"repos/{owner}/{repo}/issues/{pull['number']}/comments", {
        "body": f"Withdrawn: {reason}",
    })


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    target = parser.add_mutually_exclusive_group(required=True)
    target.add_argument("task", nargs="?", help="issue URL, #N or docs/<file>.md#anchor")
    target.add_argument("--next", action="store_true", help="the first unclaimed task in docs/priorities.md")
    target.add_argument("--none", metavar="REASON", help="work outside the backlog")
    checkout = parser.add_mutually_exclusive_group()
    checkout.add_argument("--here", action="store_true")
    checkout.add_argument("--worktree", action="store_true")
    parser.add_argument("--branch")
    parser.add_argument("--title")
    parser.add_argument("--trailer", action="append", default=[])
    parser.add_argument("--wait", type=float, default=20)
    parser.add_argument("--dry-run", action="store_true")
    parser.add_argument("--batch", type=int, choices=(2, 3))
    args = parser.parse_args()
    if args.dry_run and not args.next:
        parser.error("--dry-run requires --next")
    if args.batch and not (args.next and args.worktree and not args.dry_run and not args.branch):
        parser.error("--batch requires --next --worktree and cannot be used with --dry-run or --branch")

    try:
        owner, repo = claims.repository()
        git("fetch", "--quiet", "origin", "main")
        if args.next:
            stale = stale_selector_files()
            if stale:
                print("STALE - --next requires selector files from origin/main; changed: " + ", ".join(stale)
                      + ". Run it from a fresh origin/main checkout; no task or PR was created.")
                return 1
        if args.none:
            pull = claim(owner, repo, f"none — {args.none}", args, slugify(args.none))
            print(f"CLAIMED none #{pull['number']} {pull['branch']}")
            return 0
        priorities = []
        if args.next:
            markdown = git("show", "origin/main:docs/priorities.md")
            open_issues = claims.gh(f"repos/{owner}/{repo}/issues?state=open&per_page=100", paginate=True)
            priorities = ready_issues(markdown) + unlisted_issues(markdown, open_issues)
        skip = set()
        remaining = args.batch or 1
        races = 0
        while races < MAX_ATTEMPTS:
            item = ""
            if args.next:
                task, skipped = next_task(owner, repo, priorities, skip)
                if args.dry_run or task is None:
                    if task is None:
                        print("NONE - nothing claimable: open issues are claimed, blocked, umbrellas, held or excluded (docs/priorities.md).")
                    else:
                        print(f"NEXT #{task.number}\n{task.row}")
                    for reason in skipped:
                        print(describe_skip(reason, owner, repo))
                    return 0 if task is not None or remaining < (args.batch or 1) else 1
                link, key, item = task.url, f"#{task.number}", task.row
            else:
                link = args.task
                key = claims.task_key(f"Task: {link}")
                taken = [pull for pull in open_pulls(owner, repo) if claims.task_key(pull.get("body")) == key]
                if taken:
                    print(f"TAKEN - #{taken[0]['number']} already claims {key}. Choose another task.")
                    return 1
            pull = claim(owner, repo, link, args, slugify(key))
            time.sleep(args.wait)
            reason = claim_conflict(owner, repo, pull, key)
            if reason is None:
                print(f"CLAIMED {key} #{pull['number']} {pull['branch']}")
                if item:
                    print(item)
                remaining -= 1
                if remaining == 0:
                    return 0
                skip.add(key)
                races = 0
                continue
            withdraw(owner, repo, pull, reason)
            print(f"LOST - {reason} Claim PR #{pull['number']} is closed.")
            if not args.next or args.here or (args.worktree and args.branch):
                return 1
            skip.add(key)
            races += 1
        print("NONE - too many races in a row. Ask the user.")
        return 1
    except (RuntimeError, OSError, ValueError) as error:
        print(f"FAIL claim - {error}")
        return 1


if __name__ == "__main__":
    sys.stdout.reconfigure(encoding="utf-8", errors="replace")
    sys.exit(main())
