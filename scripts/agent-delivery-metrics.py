#!/usr/bin/env python3
"""Report merged task PR delivery metrics using GitHub evidence only.

Usage: scripts/agent-delivery-metrics.py --since YYYY-MM-DD --out FILE
The required check names are read from current base-branch protection. GitHub does
not expose historical protection here. Unprovable initial heads remain unknown.
"""
import argparse
import json
import re
import subprocess
from datetime import datetime, timezone
from urllib.parse import quote

TASK = re.compile(r"^\s*Task:\s*\S", re.I | re.M)
FIX = re.compile(r"^fix\([^)]+\):", re.I)


def gh(path, paginate=False):
    args = ["gh", "api", path]
    if paginate:
        args += ["--paginate", "--slurp"]
    result = subprocess.run(args, capture_output=True, encoding="utf-8", check=True)
    data = json.loads(result.stdout)
    return data


def timestamp(value):
    return datetime.fromisoformat(value.replace("Z", "+00:00"))


def pages(path):
    return [item for page in gh(path, True) for item in page]


def runs(path):
    return [run for page in gh(path, True) for run in page["workflow_runs"]]


def evidence(repo, pr):
    """Return (first-pass result, added commit count); None means missing evidence."""
    number = pr["number"]
    root = f"repos/{repo}"
    try:
        timeline = pages(f"{root}/issues/{number}/timeline?per_page=100")
        if any(event.get("event") == "head_ref_force_pushed" for event in timeline):
            return None, None
        branch = quote(pr["head"]["ref"], safe="")
        history = runs(f"{root}/actions/runs?event=pull_request&branch={branch}&per_page=100")
        def belongs(run):
            associations = run.get("pull_requests", [])
            if associations:
                return any(p["number"] == number for p in associations)
            # GitHub can omit PR associations after the branch is deleted.
            # The branch filter, repository and PR lifetime constrain fallback
            # candidates; the opening-head proof below still applies.
            head_repo = (pr["head"].get("repo") or {}).get("full_name")
            run_repo = (run.get("head_repository") or {}).get("full_name")
            return bool(head_repo and head_repo == run_repo and pr.get("merged_at")
                        and pr["created_at"] <= run["created_at"] <= pr["merged_at"])

        history = [run for run in history if belongs(run)]
        if not history:
            return None, None
        # Runs may start seconds after opening. Accept the earliest run only
        # when it matches the first recorded PR commit, or was created in the
        # opening second. Otherwise the opening head cannot be established.
        earliest = min(run["created_at"] for run in history)
        heads = {run["head_sha"] for run in history if run["created_at"] == earliest}
        if len(heads) != 1:
            return None, None
        initial = heads.pop()
        if earliest != pr["created_at"]:
            commits = pages(f"{root}/pulls/{number}/commits?per_page=100")
            if not commits or commits[0]["sha"] != initial:
                return None, None
        final = pr["head"]["sha"]
        if initial == final:
            added = 0
        else:
            try:
                comparison = gh(f"{root}/compare/{initial}...{final}")
                added = comparison["ahead_by"] if comparison["status"] == "ahead" else None
            except (subprocess.CalledProcessError, KeyError, ValueError):
                added = None
        try:
            required = gh(f"{root}/branches/{quote(pr['base']['ref'], safe='')}/protection/required_status_checks")
            names = set(required["contexts"])
            if not names:
                return None, added
            # Select the earliest run per workflow and inspect attempt one even after reruns.
            workflows = {}
            for run in sorted(history, key=lambda r: (r["created_at"], r["id"])):
                if run["head_sha"] == initial:
                    workflows.setdefault(run["workflow_id"], run)
            results = {}
            for run in workflows.values():
                jobs = [job for page in gh(f"{root}/actions/runs/{run['id']}/attempts/1/jobs?per_page=100", True)
                        for job in page["jobs"]]
                for job in jobs:
                    if job["name"] in names:
                        results.setdefault(job["name"], []).append(job.get("conclusion"))
            if any(len(results.get(name, [])) != 1 for name in names):
                return None, added
            conclusions = [results[name][0] for name in names]
            if any(c not in {"success", "failure", "timed_out", "action_required"} for c in conclusions):
                return None, added
            return all(c == "success" for c in conclusions), added
        except (subprocess.CalledProcessError, KeyError, ValueError):
            return None, added
    except (subprocess.CalledProcessError, KeyError, ValueError):
        return None, None


def report(repo, since):
    pulls = pages(f"repos/{repo}/pulls?state=closed&sort=updated&direction=desc&per_page=100")
    rows = []
    for pr in pulls:
        if not pr.get("merged_at") or timestamp(pr["merged_at"]) < since or not TASK.search(pr.get("body") or ""):
            continue
        first, added = evidence(repo, pr)
        seconds = (timestamp(pr["merged_at"]) - timestamp(pr["created_at"])).total_seconds()
        rows.append({"number": pr["number"], "first_pass": first, "follow_up_commits": added,
                     "claim_seconds": seconds, "fix": bool(FIX.match(pr["title"]))})
    known_ci = [r["first_pass"] for r in rows if r["first_pass"] is not None]
    known_commits = [r["follow_up_commits"] for r in rows if r["follow_up_commits"] is not None]
    return {"since": since.date().isoformat(), "repository": repo,
            "required_checks_policy": "current branch protection", "merged_task_prs": len(rows),
            "first_pass": {"green": sum(known_ci), "denominator": len(known_ci),
                           "unknown": len(rows) - len(known_ci)},
            "follow_up_commits": {"count": sum(known_commits), "denominator": len(known_commits),
                                  "unknown": len(rows) - len(known_commits)},
            "claim_seconds": {"total": sum(r["claim_seconds"] for r in rows), "denominator": len(rows)},
            "fix_share": {"count": sum(r["fix"] for r in rows), "denominator": len(rows)}, "prs": rows}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--since", required=True, type=lambda s: datetime.strptime(s, "%Y-%m-%d").replace(tzinfo=timezone.utc)
                        if re.fullmatch(r"\d{4}-\d{2}-\d{2}", s) else parser.error("expected YYYY-MM-DD"))
    parser.add_argument("--out", required=True)
    args = parser.parse_args()
    repo = subprocess.check_output(["gh", "repo", "view", "--json", "nameWithOwner", "--jq", ".nameWithOwner"],
                                   encoding="utf-8").strip()
    with open(args.out, "w", encoding="utf-8") as output:
        json.dump(report(repo, args.since), output, indent=2)
        output.write("\n")


if __name__ == "__main__":
    main()
