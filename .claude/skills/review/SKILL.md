---
name: review
description: Review an Overreach diff or pull request against CODING_STANDARDS.md. Use when asked to review code, a branch or a PR.
---

# Review

1. Get the diff: `git diff $(git merge-base origin/main HEAD)` for a branch, or `gh pr diff <number>` for a PR.
   Done when you have the list of changed files.
2. Run `python3 scripts/check-local.py` (Windows: `py -3 scripts/check-local.py`). Report its failures as they
   are; skip the rules it covers in the next step.
3. Read the sections of [CODING_STANDARDS.md](../../../CODING_STANDARDS.md) that match the changed files and
   check each changed hunk against them. Open surrounding code only when a hunk depends on it.
4. Report findings most severe first, each with `file:line`, the rule it breaks and a concrete fix. Say plainly
   when there are none. Done when every changed file was checked against its sections.

## Evidence review

When the diff adds or changes a recommendation rule or health wording ([ADR-0052](../../../docs/adr/0052-evidence-review-instead-of-clinical-sign-off.md)):

1. Try to refute each rule and wording against robust sources: meta-analyses, systematic reviews, RCTs, position
   stands, consensus statements and expert committees (IOC, ACSM, ECSS, IFOMPT, BJSM), recognised practitioner guidance.
2. Check that a threshold with no evidence behind it is labelled a heuristic in code and in `docs/evidence.md`.
3. Check that red flags escalate to "see a clinician" and that nothing diagnoses.
4. Check that the card shows `HealthAdviceText.disclaimer`.
5. Report the sources checked, what you would change and the residual uncertainty. Done when each rule and wording has
   a verdict.
