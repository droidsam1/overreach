#!/usr/bin/env python3
"""Post an independent review for the current head of a pull request."""

import argparse
import json
import subprocess
import sys
from pathlib import Path

from review_record import render_review


def post_review(pr, record, run=subprocess.run):
    body = render_review(record)
    result = run(["gh", "pr", "view", pr, "--json", "headRefOid"],
                 check=True, capture_output=True, encoding="utf-8")
    if record["headSha"] != json.loads(result.stdout)["headRefOid"]:
        raise ValueError("review headSha does not match the current PR head")
    run(["gh", "pr", "comment", pr, "--body-file", "-"], input=body, check=True, encoding="utf-8")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("pr", help="pull request number")
    parser.add_argument("file", type=Path, help="review record as JSON")
    args = parser.parse_args()
    if not args.pr.isascii() or not args.pr.isdecimal() or int(args.pr) == 0:
        parser.error("PR must be a positive pull request number")
    try:
        post_review(args.pr, json.loads(args.file.read_text(encoding="utf-8")))
    except (OSError, ValueError, subprocess.CalledProcessError) as error:
        print(f"post-review: {error}", file=sys.stderr)
        if isinstance(error, subprocess.CalledProcessError) and error.stderr:
            print(error.stderr.rstrip(), file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
