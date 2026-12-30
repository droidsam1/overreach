#!/usr/bin/env python3
"""Print the review tier and matching paths for committed changes since the merge base."""

import argparse
import re
import subprocess
import sys
from collections import Counter
from fnmatch import fnmatchcase

OWNER_RULES = {
    "evidence register": ("docs/evidence.md",),
    "recommendation rules": (
        "Packages/OverreachCore/Sources/Analytics/*",
        "Packages/OverreachCore/Sources/TrainingServices/*",
    ),
    "health advice": (
        "App/Resources/Localizable.xcstrings",
        "Packages/OverreachCore/Sources/Presentation/*/*Pain*.swift",
        "Packages/OverreachCore/Sources/Presentation/PresentationKit/HealthAdviceText.swift",
        "Packages/OverreachCore/Sources/Presentation/PresentationKit/ReadinessReasonText.swift",
        "Packages/OverreachKit/Sources/FeatureToday/*Pain*.swift",
    ),
    "persistence": ("Packages/OverreachKit/Sources/Persistence/*",),
    "backup format and fixtures": (
        "Packages/OverreachCore/Sources/Domain/*Backup.swift",
        "Packages/OverreachCore/Tests/*/*Backup*.swift",
        "Packages/OverreachKit/Tests/*/*Backup*.swift",
    ),
    # The Swift wire contract is spread across the module and its published JSON schemas.
    "AI exchange schemas": ("Packages/OverreachCore/Sources/AIExchange/*", "docs/schemas/*"),
    "agent guardrails": (
        "AGENTS.md", "CODING_STANDARDS.md", ".agents/*", ".claude/*", ".codex/*",
        "scripts/hooks/*", "scripts/check-repo.py", "scripts/check-local.py",
    ),
    "CI workflows": (".github/workflows/*",),
    "merge and claim": ("scripts/merge-pr.py", "scripts/claim-task.py", "scripts/check-task-claim.py"),
    "review gate inputs": ("scripts/review-tier.py", "scripts/review_record.py", "scripts/post-review.py",
                           "scripts/pr_checks.py", "scripts/ship-review.py",
                           "scripts/ci_scope.py"),
}
EVIDENCE_KEY = re.compile(r'EvidenceReference\(\s*key:\s*"([^"]+)"')
HEALTH_WORDING = r"[Cc]linician|[Mm]edical advice|[Dd]iagnos|[Rr]ed flags?|[Ss]ymptoms?|[Ii]llness|[Pp]ain|[Ss]oreness"


def git(*args):
    return subprocess.check_output(["git", *args], encoding="utf-8", errors="surrogateescape")


def review_tier(base, head="HEAD"):
    ancestor = git("merge-base", base, head).strip()
    diff = ("diff", "--no-renames", "--no-ext-diff")
    paths = set(git(*diff, "--name-only", "-z", ancestor, head).split("\0")) - {""}
    owner_paths = {
        path for path in paths
        if any(fnmatchcase(path, pattern) for patterns in OWNER_RULES.values() for pattern in patterns)
    }
    for path in sorted(paths - owner_paths):
        if not path.endswith(".swift"):
            continue
        before = git("ls-tree", ancestor, "--", f":(literal){path}")
        after = git("ls-tree", head, "--", f":(literal){path}")
        old_keys = EVIDENCE_KEY.findall(git("show", f"{ancestor}:{path}")) if before else []
        new_keys = EVIDENCE_KEY.findall(git("show", f"{head}:{path}")) if after else []
        if Counter(old_keys) != Counter(new_keys):
            owner_paths.add(path)
    health_paths = git(*diff, "--name-only", "-z", "-G", HEALTH_WORDING, ancestor, head, "--", "*.swift")
    owner_paths.update(set(health_paths.split("\0")) - {""})
    return ("owner" if owner_paths else "agent"), sorted(owner_paths)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--base", default="origin/main", help="branch or commit to compare against")
    args = parser.parse_args()
    try:
        tier, paths = review_tier(args.base)
    except subprocess.CalledProcessError:
        return 1
    print(tier)
    for path in paths:
        print(path)
    return 0


if __name__ == "__main__":
    sys.exit(main())
