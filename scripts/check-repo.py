#!/usr/bin/env python3
"""Repository rules that agents and humans would otherwise have to remember.

Checks:
- ADR files are named NNNN-title.md, numbers are unique, and each heading starts with its number.
- The frozen v1 backup fixture (ADR-0018) is unchanged.
- Every released version in CHANGELOG.md has highlights in ReleaseNotes.all ("What's new").
- Shared agent skills in .agents/skills and .claude/skills are identical.
- Relative links in agent guidance resolve.
- No Python bytecode is tracked.
- Presentation accesses shared training rules and sources through TrainingServices.
- The week-day vocabulary (`plannedRun`, `plannedStrength`…) is declared once in Domain and DesignSystem, and
  `WeekDayKind` is built from a `WeekDayState` only in DomainDisplay, so Today and Plan cannot draw it differently.
- Every evidence key used in code has an entry in docs/evidence.md (ADR-0012).
- Every row under "Ready to implement" in docs/priorities.md names one unique issue.

Usage: scripts/check-repo.py
"""
import hashlib
import re
import subprocess
import sys
from pathlib import Path

from priority_queue import ready_issues

ROOT = Path(__file__).resolve().parent.parent
ADR_DIR = ROOT / "docs/adr"
BACKUP_V1_TESTS = ROOT / "Packages/OverreachCore/Tests/DomainTests/BackupFormatV1Tests.swift"
BACKUP_V1_SHA256 = "011b6d69cad5b15ffff4dd7d71851d8016950a4cf8fa785ec4e89674cb83afb6"
RELEASE_NOTES = ROOT / "Packages/OverreachCore/Sources/Presentation/OnboardingPresentation/WhatsNewModel.swift"
SKILL_MIRRORS = (ROOT / ".agents/skills", ROOT / ".claude/skills")
AGENT_GUIDES = ["AGENTS.md", "CLAUDE.md", "CODING_STANDARDS.md"]
LINK = re.compile(r"\]\(([^)#\s]+)(?:#[^)]*)?\)")
EVIDENCE_KEY = re.compile(r"EvidenceReference\(\s*key:\s*\"([^\"]+)\"")


def text(path):
    return path.read_text(encoding="utf-8").replace("\r\n", "\n")


def adrs():
    problems, seen = [], {}
    for path in sorted(ADR_DIR.glob("*.md")):
        match = re.fullmatch(r"(\d{4})-[a-z0-9-]+\.md", path.name)
        if not match:
            problems.append(f"ADR file name is not NNNN-title.md: docs/adr/{path.name}")
            continue
        number = match.group(1)
        if number in seen:
            problems.append(f"ADR {number} is used twice: {seen[number]} and {path.name}. "
                            "Rebase on origin/main and take the next free number.")
        seen[number] = path.name
        heading = text(path).lstrip().split("\n", 1)[0]
        if number != "0000" and not heading.startswith(f"# {number} — "):
            problems.append(f"ADR heading does not start with '# {number} — ': docs/adr/{path.name}")
    return problems


def backup_fixture():
    match = re.search(r'static let fixture = #"""\n(.*?)\n\s*"""#', text(BACKUP_V1_TESTS), re.S)
    if not match:
        return [f"Frozen v1 backup fixture not found in {BACKUP_V1_TESTS.relative_to(ROOT)}"]
    digest = hashlib.sha256(match.group(1).encode()).hexdigest()
    if digest != BACKUP_V1_SHA256:
        return ["The frozen v1 backup fixture changed (ADR-0018). Restore it: make new fields optional or "
                "add a migration step in BackupCodec.migrate instead."]
    return []


def release_notes():
    released = re.findall(r"^## \[(\d+\.\d+\.\d+)\]", text(ROOT / "CHANGELOG.md"), re.M)
    noted = set(re.findall(r'ReleaseNotes\(version:\s*"([^"]+)"', text(RELEASE_NOTES)))
    return [f"CHANGELOG releases {version} but ReleaseNotes.all has no highlights for it"
            for version in released if version not in noted]


def skills():
    first, second = SKILL_MIRRORS
    files = lambda root: {p.relative_to(root) for p in root.rglob("*") if p.is_file()} if root.is_dir() else set()
    problems = []
    for relative in sorted(files(first) | files(second)):
        a, b = first / relative, second / relative
        if not (a.is_file() and b.is_file()) or a.read_bytes().replace(b"\r\n", b"\n") != \
                b.read_bytes().replace(b"\r\n", b"\n"):
            problems.append(f"Skill copies differ: .agents/skills/{relative} and .claude/skills/{relative}. "
                            "Edit one and copy it to the other.")
    return problems


def links():
    guides = [ROOT / name for name in AGENT_GUIDES]
    for root in SKILL_MIRRORS:
        guides += sorted(root.rglob("*.md")) if root.is_dir() else []
    problems = []
    for guide in guides:
        if not guide.is_file():
            problems.append(f"Missing agent guide: {guide.relative_to(ROOT)}")
            continue
        for target in LINK.findall(text(guide)):
            if "://" not in target and not (guide.parent / target).exists():
                problems.append(f"Broken link in {guide.relative_to(ROOT)}: {target}")
    return problems


def bytecode():
    tracked = subprocess.run(["git", "ls-files", "*.pyc", "*/__pycache__/*"], cwd=ROOT,
                             capture_output=True, text=True).stdout.split()
    return [f"Python bytecode is tracked: {path}" for path in tracked]


def training_services_boundary():
    presentation = ROOT / "Packages/OverreachCore/Sources/Presentation"
    direct_call = re.compile(
        r"\.(?:runs\s*\(\s*from:|dailyMetrics\s*\(\s*in:)"
        r"|\b(?:DeloadDetection|DeloadAdvisor)\s*\."
        r"|\b(?:StallDetection\s*\.\s*status|ReadinessRules\s*\.\s*readiness)\b"
    )
    problems = []
    for path in sorted(presentation.rglob("*.swift")):
        source = text(path)
        for match in direct_call.finditer(source):
            line = source.count("\n", 0, match.start()) + 1
            problems.append(f"{path.relative_to(ROOT)}:{line}: use TrainingServices for this training question.")
    return problems


WEEK_DAY_VOCABULARY = {
    "Packages/OverreachCore/Sources/Domain/WeekDayState.swift",
    "Packages/OverreachKit/Sources/DesignSystem/WeekStrip.swift",
}


def week_day_vocabulary():
    """A new enum of per-day states is how Today and Plan drifted apart (#543): reuse WeekDayState."""
    declaration = re.compile(r"^\s*case\s+(?!\.)[A-Za-z][A-Za-z, ]*\bplannedRun\b", re.M)
    problems = []
    for path in sorted((ROOT / "Packages").rglob("*.swift")):
        relative = path.relative_to(ROOT).as_posix()
        if "/Tests/" in relative or relative in WEEK_DAY_VOCABULARY:
            continue
        if declaration.search(text(path)):
            problems.append(f"{relative}: do not declare another planned-run day state; use WeekDayState (Domain).")
    return problems


def evidence_keys():
    registered = set(re.findall(r"^###\s+`([^`]+)`", text(ROOT / "docs/evidence.md"), re.M))
    problems = []
    for path in sorted((ROOT / "Packages").rglob("*.swift")):
        relative = path.relative_to(ROOT)
        if ".build" in relative.parts or "Tests" in relative.parts:
            continue
        for key in sorted(set(EVIDENCE_KEY.findall(text(path))) - registered):
            problems.append(f"{relative}: evidence key `{key}` has no entry in docs/evidence.md. "
                            "Research it and add one before the rule ships (ADR-0012).")
    return problems


def priorities():
    try:
        ready_issues(text(ROOT / "docs/priorities.md"))
    except ValueError as error:
        return str(error).splitlines()
    return []


def main():
    problems = adrs() + backup_fixture() + release_notes() + skills() + links() + bytecode()
    problems += training_services_boundary() + week_day_vocabulary() + evidence_keys() + priorities()
    print("\n".join(problems) or "Repository rules hold.")
    return 1 if problems else 0


if __name__ == "__main__":
    sys.exit(main())
