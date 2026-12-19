#!/usr/bin/env python3
"""Prepare an isolated PR review and publish its passing record."""

import argparse
import json
import subprocess
import sys
import tempfile
from pathlib import Path

from review_record import SHA, validate_review

SCRIPTS = Path(__file__).resolve().parent
ROOT = SCRIPTS.parent


def run(*args, cwd=ROOT, capture=False):
    return subprocess.run(args, cwd=cwd, check=True, text=True, encoding="utf-8", capture_output=capture)


def prepare(pr, sha):
    head = run("gh", "pr", "view", pr, "--json", "headRefOid", capture=True)
    if json.loads(head.stdout)["headRefOid"] != sha:
        raise ValueError(f"PR #{pr} has moved from {sha}")
    folder = Path(tempfile.mkdtemp(prefix=f"overreach-review-{pr}-{sha[:7]}-")).resolve()
    checkout = folder / "checkout"
    try:
        run("git", "worktree", "add", "--quiet", "--detach", str(checkout), sha)
        tier = run(sys.executable, str(SCRIPTS / "review-tier.py"), cwd=checkout, capture=True)
    except subprocess.CalledProcessError:
        if checkout.exists():
            run("git", "worktree", "remove", str(checkout))
        folder.rmdir()
        raise
    print(json.dumps({"checkout": str(checkout), "record": str(folder / "review.json"),
                      "headSha": sha, "tier": tier.stdout.splitlines()[0]}))


def finish(pr, sha, directory):
    checkout = directory.resolve(strict=True)
    if checkout.name != "checkout" or not checkout.parent.name.startswith(f"overreach-review-{pr}-{sha[:7]}-"):
        raise ValueError("use the checkout created by ship-review prepare for this PR and SHA")
    run(sys.executable, str(SCRIPTS / "verify-review-checkout.py"), str(checkout), sha, cwd=checkout)
    record_path = checkout.parent / "review.json"
    record = json.loads(record_path.read_text(encoding="utf-8"))
    validate_review(record)
    if record["headSha"] != sha:
        raise ValueError("review record does not match the assigned SHA")
    if record["verdict"] == "pass":
        run(sys.executable, str(SCRIPTS / "post-review.py"), pr, str(record_path))
        print(f"PASS #{pr} {sha}", flush=True)
    else:
        print(json.dumps(record, ensure_ascii=True), flush=True)
    try:
        run("git", "worktree", "remove", str(checkout))
        record_path.unlink()
        checkout.parent.rmdir()
    except (OSError, subprocess.CalledProcessError) as error:
        print(f"Review complete. Cleanup pending at {checkout.parent}: {error}", file=sys.stderr)
    return 0 if record["verdict"] == "pass" else 3


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    phases = parser.add_subparsers(dest="phase", required=True)
    prepare_args = phases.add_parser("prepare")
    finish_args = phases.add_parser("finish")
    for phase in (prepare_args, finish_args):
        phase.add_argument("pr")
        phase.add_argument("sha")
    finish_args.add_argument("checkout", type=Path)
    args = parser.parse_args()
    if not args.pr.isascii() or not args.pr.isdecimal() or int(args.pr) == 0 or not SHA.fullmatch(args.sha):
        parser.error("Provide a positive PR number and a full lowercase commit SHA.")
    try:
        if args.phase == "finish":
            return finish(args.pr, args.sha, args.checkout)
        prepare(args.pr, args.sha)
        return 0
    except (OSError, ValueError, subprocess.CalledProcessError) as error:
        parser.exit(1, f"ship-review: {error}\n")


if __name__ == "__main__":
    sys.exit(main())
