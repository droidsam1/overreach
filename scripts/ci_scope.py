#!/usr/bin/env python3
"""Decide which macOS CI jobs a change needs (ADR-0080).

`apple` is false only when every changed path is on the safe list; `ui` is true when the change can alter what the
accessibility audit sees. Anything unknown, including an empty or unreadable diff, runs the jobs.
scripts/merge-pr.py applies the same rules before it accepts a skipped job.

Usage: scripts/ci_scope.py --event pull_request --base origin/main
Writes `apple=true|false` and `ui=true|false` to $GITHUB_OUTPUT and to standard output.
"""
import argparse
import os
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
SAFE_DIRECTORIES = ("docs/", ".agents/", ".claude/", ".codex/", "scripts/")
# On the safe list by directory or extension, yet read by the macOS job or by a Swift test.
NEEDS_APPLE_DIRECTORIES = ("docs/examples/", "docs/fixtures/", "docs/schemas/", "scripts/fixtures/run-walk/")
NEEDS_APPLE_FILES = frozenset({
    "docs/evidence.md",
    "scripts/ci_scope.py",
    "scripts/new-lint-warnings.py",
    "scripts/test-ui.sh",
})
UI_DIRECTORIES = (
    "App/",
    "Packages/OverreachCore/Sources/Presentation/",
    "Packages/OverreachKit/Sources/DesignSystem/",
    "Packages/OverreachKit/Sources/DomainDisplay/",
    "Packages/OverreachKit/Sources/Feature",
)
UI_FILES = frozenset({".github/workflows/ci.yml", "scripts/ci_scope.py", "scripts/test-ui.sh"})


def is_safe(path):
    """Whether a change to this path cannot affect the result of a macOS job."""
    if path in NEEDS_APPLE_FILES or path.startswith(NEEDS_APPLE_DIRECTORIES):
        return False
    # Markdown inside the app or a package could be bundled as a resource.
    return path.startswith(SAFE_DIRECTORIES) or (path.endswith(".md") and not path.startswith(("App/", "Packages/")))


def affects_ui(path):
    return path.startswith(UI_DIRECTORIES) or path in UI_FILES or path.rsplit("/", 1)[-1] == "Package.swift"


def scope(paths):
    """(apple, ui) for a pull request's changed paths, old and new names of renames included."""
    if not paths:
        return True, True
    return not all(map(is_safe, paths)), any(map(affects_ui, paths))


def changed_paths(base):
    """Paths changed since the merge base with `base`, or None when git cannot tell."""
    # --no-renames lists a rename as its deleted old name and its added new name.
    command = ["git", "diff", "--name-only", "--no-renames", "-z", f"{base}...HEAD", "--"]
    try:
        output = subprocess.run(command, cwd=ROOT, capture_output=True, check=True).stdout
    except (OSError, subprocess.CalledProcessError) as error:
        print(f"Could not read the diff, running every job: {error}", file=sys.stderr)
        return None
    return [path for path in output.decode("utf-8", errors="surrogateescape").split("\0") if path]


def event_scope(event, base):
    if event == "push":
        return True, False  # main: the nightly workflow runs the whole accessibility audit
    if event != "pull_request" or not base:
        return True, True
    return scope(changed_paths(base))


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--event", required=True, help="GitHub event name")
    parser.add_argument("--base", help="base ref of a pull request")
    args = parser.parse_args()
    apple, ui = event_scope(args.event, args.base)
    lines = f"apple={str(apple).lower()}\nui={str(ui).lower()}\n"
    print(lines, end="")
    if output := os.environ.get("GITHUB_OUTPUT"):
        with open(output, "a", encoding="utf-8") as file:
            file.write(lines)
    return 0


if __name__ == "__main__":
    sys.exit(main())
