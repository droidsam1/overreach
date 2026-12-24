#!/usr/bin/env python3
"""Build a numbered iPhone checklist, ten minutes at most, from the "Device check" sections of open issues.

The section format is defined in docs/device-checklist.md.
"""
import argparse
import json
import re
import subprocess
import sys
from pathlib import Path

LIMIT_MINUTES = 10
HEADING = re.compile(r"^##\s+Device check\s*$", re.I)
NEAR_HEADING = re.compile(r"^#+\s*Device checks?\b", re.I)
# Examples and hidden notes are not steps.
IGNORED = re.compile(r"^<!--.*?-->|^(```|~~~).*?^\1[^\n]*$", re.S | re.M)
ITEM = re.compile(r"^- \(([1-9]\d*) min\) Do: (.+?) Check: (.+)$")


def parse_items(body):
    """Return the (minutes, action, observation) items of the Device check section; empty without one."""
    items, inside, found, ruled = [], False, False, False
    text = IGNORED.sub("", (body or "").replace("\r\n", "\n"))
    for line in text.splitlines():
        line = line.rstrip()
        if HEADING.match(line):
            if found:
                raise ValueError("more than one Device check section")
            inside, found, ruled = True, True, False
        elif NEAR_HEADING.match(line):
            raise ValueError(f"write the heading as '## Device check', not '{line}'")
        elif re.match(r"^#{1,2}\s", line):
            inside = ruled = False
        elif inside and re.match(r"^---+$", line):
            inside, ruled = False, True
        elif ruled and ITEM.match(line):
            raise ValueError(f"item after a --- rule: {line}")
        elif inside and line:
            match = ITEM.match(line)
            if not match:
                raise ValueError(f"not a checklist item: {line}")
            items.append((int(match[1]), match[2].strip(), match[3].strip()))
    if found and not items:
        raise ValueError("Device check section has no items")
    return items


def build(issues):
    """Render the checklist. An issue's items stay together, so a safety step is never cut from its procedure."""
    included, deferred, total = [], [], 0
    for issue in sorted(issues, key=lambda issue: issue["number"]):
        try:
            items = parse_items(issue.get("body"))
            minutes = sum(item[0] for item in items)
            if minutes > LIMIT_MINUTES:
                raise ValueError(f"{minutes} minutes is over the {LIMIT_MINUTES}-minute limit")
        except ValueError as error:
            raise ValueError(f"#{issue['number']}: {error}") from error
        if not items:
            continue
        if total + minutes > LIMIT_MINUTES:
            deferred.append((issue["number"], minutes))
        else:
            total += minutes
            included += [(issue["number"], *item) for item in items]
    if not included:
        return "No open issue has a Device check section.\n"
    lines = [f"# iPhone device check ({total} of {LIMIT_MINUTES} minutes)", "",
             "Do the steps in order. If a check fails, stop the whole list and keep any backup file."]
    for step, (number, minutes, action, observation) in enumerate(included, 1):
        lines += ["", f"{step}. [#{number}, {minutes} min] Do: {action}", f"   Check: {observation}"]
    if deferred:
        lines += ["", "Left for another session (run with --issue):"]
        lines += [f"- #{number} ({minutes} min)" for number, minutes in deferred]
    return "\n".join(lines) + "\n"


def gh(*arguments):
    result = subprocess.run(["gh", *arguments], capture_output=True, encoding="utf-8", check=True)
    return json.loads(result.stdout)


def open_issues():
    """Only the owner's issues: anyone can open an issue on a public repository, and these are instructions."""
    owner = gh("repo", "view", "--json", "owner")["owner"]["login"]
    return gh("issue", "list", "--state", "open", "--author", owner, "--limit", "1000", "--json", "number,body")


def main(argv=None):
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("--issue", type=int, action="append", help="only this issue (repeatable)")
    parser.add_argument("--issues-file", type=Path, help='JSON list of {"number", "body"} instead of GitHub')
    args = parser.parse_args(argv)
    try:
        issues = json.loads(args.issues_file.read_text(encoding="utf-8")) if args.issues_file else open_issues()
        if args.issue:
            missing = set(args.issue) - {issue["number"] for issue in issues}
            if missing:
                raise ValueError(f"no open issue {', '.join(f'#{number}' for number in sorted(missing))}")
            issues = [issue for issue in issues if issue["number"] in args.issue]
        output = build(issues)
    except subprocess.CalledProcessError as error:
        print(error.stderr.strip(), file=sys.stderr)
        return 1
    except (OSError, ValueError) as error:
        print(error, file=sys.stderr)
        return 1
    print(output, end="")
    return 0


if __name__ == "__main__":
    sys.stdout.reconfigure(encoding="utf-8")
    sys.exit(main())
