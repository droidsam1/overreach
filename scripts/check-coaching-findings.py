#!/usr/bin/env python3
"""Recount the editorial scores in the coaching review. No provider or network access."""

import argparse
import re
from collections import Counter
from pathlib import Path

DOCS = Path(__file__).resolve().parents[1] / "docs"
REPORT = DOCS / "coaching-findings.md"
DIMENSIONS = ("Feasibility", "Goal and data", "Evidence", "Clarity", "Uncertainty")
GROUPS = {
    "Strength": ("S",),
    "Running": ("R",),
    "Lift day": ("L",),
    "Run day": ("D",),
    "Set pairs": ("Set",),
    "Recovery": ("L", "D", "Set"),
}


def read_scores(document):
    rows = {}
    sources = set(re.findall(r"^\| ([SRD]\d+) \|", document, re.M))
    for line in document.splitlines():
        if not re.match(r"^\| (S|R|L|D|Set)\.", line):
            continue
        case, grades, action, decision, codes = map(str.strip, line.strip("|").split("|"))
        if case in rows or not re.fullmatch("[PFU]{5}", grades):
            raise ValueError(f"Duplicate case or invalid rating: {case} {grades}")
        if not action or not decision or not codes or set(codes.split()) - sources:
            raise ValueError(f"Missing action, decision or source for {case}")
        rows[case] = grades
    return rows


def case_labels(report, header):
    lines = report.read_text(encoding="utf-8").splitlines()
    start = next((i for i, line in enumerate(lines) if line.startswith(header)), None)
    if start is None:
        raise ValueError(f"Missing table {header} in {report}")
    for line in lines[start + 2:]:
        if not line.startswith("|"):
            break
        yield line.split("|")[1].strip().split()[0].rstrip(",")


def verify_coverage(paths, rows):
    strength, running, recovery = paths
    expected = [f"S.{case}" for case in case_labels(strength, "| Case and logged RPE")]
    expected.extend(f"R.{case}" for case in case_labels(running, "| Case and fixture"))
    for case in case_labels(recovery, "| Case and change"):
        expected.extend([f"L.{case}", f"D.{case}"])
    expected.extend(f"Set.{case}" for case in case_labels(recovery, "| Logged effort"))
    if len(set(expected)) != len(expected) or set(expected) != rows.keys():
        difference = sorted(set(expected) ^ rows.keys())
        raise ValueError(f"Duplicate or unmatched replay cases: {difference}")


def tally(column):
    counts = Counter(column)
    passed, failed = counts["P"], counts["F"]
    return f"{passed}/{passed + failed} · {failed}F · {counts['U']}U"


def summary(rows):
    for name, prefixes in GROUPS.items():
        scores = [grades for case, grades in rows.items() if case.split(".")[0] in prefixes]
        yield f"| {name} | {len(scores)} | " + " | ".join(map(tally, zip(*scores))) + " |"
    yield f"| All | {len(rows)} | " + " | ".join(map(tally, zip(*rows.values()))) + " |"


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--reports", nargs=3, type=Path, metavar=("STRENGTH", "RUNNING", "RECOVERY"),
                        help="Also match the cases against the three local review tables")
    args = parser.parse_args()
    document = REPORT.read_text(encoding="utf-8")
    rows = read_scores(document)
    if len(rows) != 48:
        raise ValueError(f"Expected 48 decisions, found {len(rows)}")
    if args.reports:
        verify_coverage(args.reports, rows)
    calculated = "\n".join(summary(rows))
    print(calculated)
    for index, name in enumerate(DIMENSIONS):
        for status in ("F", "U"):
            cases = [case for case, grades in rows.items() if grades[index] == status]
            print(f"{name} {status}: {', '.join(cases) or '—'}")
    if calculated not in document:
        raise ValueError("The published counts differ from the case ratings")


if __name__ == "__main__":
    try:
        main()
    except (OSError, ValueError) as error:
        raise SystemExit(str(error)) from error
