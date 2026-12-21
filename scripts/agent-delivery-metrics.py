#!/usr/bin/env python3
"""Write aggregate delivery metrics for PRs merged since a UTC date (inclusive).

Run with authenticated gh. Rates and means exclude unknown PRs. CI uses the
repository's required CI jobs on attempt 1 of the first proven push. Expired
history, ambiguous pushes and incomplete results reduce coverage.
"""
import argparse
import importlib.util
import json
import re
import subprocess
from datetime import date
from pathlib import Path
from urllib.parse import urlencode

from pr_checks import CI_JOBS

ROOT = Path(__file__).resolve().parent.parent
_spec = importlib.util.spec_from_file_location("check_task_claim", ROOT / "scripts/check-task-claim.py")
claims = importlib.util.module_from_spec(_spec)
_spec.loader.exec_module(claims)


def api(path, *, paginate=False):
    command = ["gh", "api", "repos/{owner}/{repo}/" + path]
    if paginate:
        command += ["--paginate", "--slurp"]
    result = subprocess.run(command, cwd=ROOT, capture_output=True, encoding="utf-8")
    if result.returncode:
        if "HTTP 404" in result.stderr:
            return None
        raise RuntimeError(result.stderr.strip() or f"gh api {path} failed")
    return json.loads(result.stdout)


def records(path, key=None, **params):
    pages = api(path + "?" + urlencode(dict(params, per_page=100)), paginate=True)
    if not pages:
        return None
    if key is None:
        return [item for page in pages for item in page]
    items = [item for page in pages for item in page[key]]
    # Actions searches can be truncated even after following all page links.
    if any(page["total_count"] != len(items) for page in pages):
        return None
    return items


def first_run(pull):
    head = pull["head"]
    if not head.get("repo"):
        return None
    runs = records("actions/workflows/ci.yml/runs", "workflow_runs", event="pull_request", branch=head["ref"])
    # GitHub can drop pull_requests associations after a branch is deleted.
    # Scope the immutable run data to this source repo, branch and PR lifetime.
    candidates = [
        run for run in runs or []
        if run["event"] == "pull_request" and run["head_branch"] == head["ref"]
        and (run.get("head_repository") or {}).get("id") == head["repo"]["id"]
        and pull["created_at"] <= run["created_at"] <= pull["merged_at"]
        and (not run["pull_requests"] or any(pr["number"] == pull["number"] for pr in run["pull_requests"]))
    ]
    if not candidates:
        return None
    candidates.sort(key=lambda run: run["created_at"])
    first = candidates[0]
    if len(candidates) > 1 and first["created_at"] == candidates[1]["created_at"]:
        return None

    # A surviving run alone cannot prove it was first. An all-zero predecessor
    # records creation of the ref. A PR event's nested head can change later.
    if not first.get("check_suite_id"):
        return None
    suite = api(f"check-suites/{first['check_suite_id']}") or {}
    if suite.get("before") != "0" * 40 or not first.get("head_sha") or suite.get("after") != first["head_sha"]:
        return None
    events = records(f"issues/{pull['number']}/events")
    kinds = {event["event"] for event in events or []}
    if "merged" not in kinds or "head_ref_force_pushed" in kinds:
        return None
    return first


def first_pass(run):
    jobs = records(f"actions/runs/{run['id']}/attempts/1/jobs", "jobs")
    required = [job for job in jobs or [] if job["name"] in CI_JOBS]
    if len(required) != len(CI_JOBS) or {job["name"] for job in required} != CI_JOBS:
        return None
    for job in required:
        if job.get("head_sha") != run["head_sha"] or job.get("status") != "completed":
            return None
        if job.get("conclusion") not in {"success", "failure", "timed_out"}:
            return None
    return all(job["conclusion"] == "success" for job in required)


def follow_ups(pull, initial):
    final = pull["head"]["sha"]
    if initial == final:
        return 0
    commits = records(f"pulls/{pull['number']}/commits")
    # GitHub caps this endpoint at 250 commits. Avoid counting a partial graph.
    if not commits or len(commits) >= 250:
        return None
    parents = {commit["sha"]: [p["sha"] for p in commit["parents"]] for commit in commits}

    def ancestors(sha):
        seen = set()
        pending = [sha]
        while pending:
            current = pending.pop()
            if current in parents and current not in seen:
                seen.add(current)
                pending.extend(parents[current])
        return seen

    # Subtract the entire initial push, including any earlier commits on it.
    # Restrict both walks to the PR so a base update cannot import main's work.
    merged = ancestors(final)
    if initial not in merged or len(merged) != len(commits):
        return None
    return len(merged - ancestors(initial))


def metric(values, size, *, rate=False):
    count = len(values)
    total = sum(values)
    coverage = {"denominator": count, "missing": size - count}
    if rate:
        return {**coverage, "count": total, "rate": total / count if count else None}
    return {**coverage, "total": total if count else None, "mean": total / count if count else None}


def collect(since):
    closed = records("pulls", state="closed")
    if closed is None:
        raise RuntimeError("Unable to read merged pull requests")
    pulls = [pull for pull in closed if pull.get("merged_at") and pull["merged_at"][:10] >= since]
    size = len(pulls)
    passes, additions, seconds, fixes = [], [], [], []
    for pull in pulls:
        if pull.get("title"):
            fixes.append(bool(re.match(r"^fix\([^\s()]+\):", pull["title"])))
        if claims.task_key(pull.get("body")):
            elapsed = claims.timestamp(pull["merged_at"]) - claims.timestamp(pull["created_at"])
            seconds.append(int(elapsed.total_seconds()))
        run = first_run(pull)
        if not run:
            continue
        added = follow_ups(pull, run["head_sha"])
        if added is None:
            # A disconnected graph could hide a rewritten head.
            continue
        additions.append(added)
        if (passed := first_pass(run)) is not None:
            passes.append(passed)
    return {
        "since": since,
        "merged_prs": size,
        "ci_first_pass": {**metric(passes, size, rate=True), "failed": passes.count(False)},
        "follow_up_commits": metric(additions, size),
        "claim_to_merge_seconds": metric(seconds, size),
        "fix_share": metric(fixes, size, rate=True),
    }


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--since", required=True, metavar="YYYY-MM-DD", type=date.fromisoformat)
    parser.add_argument("--out", required=True, type=Path)
    args = parser.parse_args()
    try:
        report = collect(args.since.isoformat())
        args.out.write_text(json.dumps(report, indent=2) + "\n", encoding="utf-8")
    except (OSError, RuntimeError) as error:
        parser.error(str(error))


if __name__ == "__main__":
    main()
