---
name: review
description: Review an Overreach diff or pull request against CODING_STANDARDS.md. Use when asked to review code, a branch or a PR.
---

# Review

Start in a fresh context. Use the fixed-head diff, the issue and repository docs as the handoff.
Read the code and run checks at that head. Keep the implementer's conversation out of the reviewer context.

1. For a PR, verify the checked-out SHA against `gh pr view <number> --json headRefOid`.
   Diff that commit from its merge base with the target branch. Use `origin/main` for a local branch.
   Done when you have the list of changed files.
2. Run `python3 scripts/check-local.py` (Windows: `py -3 scripts/check-local.py`). Report its failures as they
   are; skip the rules it covers in the next step.
3. Read the sections of [CODING_STANDARDS.md](../../../CODING_STANDARDS.md) that match the changed files and
   check each changed hunk against them. Try to break the change with a counterexample, including failure or
   retry paths where relevant. Open surrounding code only when a hunk depends on it.
   Independently derive affected consumers from the user outcome, linked reports and repository search. Compare
   that list with the PR's surface map and evidence; use #861 as a counterexample by checking History against
   calendar and Today, with coaching effects still deferred to #862. Follow
   [task intent and surface coverage](../../../CODING_STANDARDS.md#task-intent-and-surface-coverage).
4. Report findings most severe first, each with `file:line`, the rule it breaks and a concrete fix. Say plainly
   when there are none. Done when every changed file was checked against its sections.

## Evidence review

When the diff adds or changes a recommendation rule or health wording ([ADR-0052](../../../docs/adr/0052-evidence-review-instead-of-clinical-sign-off.md)):

1. Try to refute each rule and wording against robust sources: meta-analyses, systematic reviews, RCTs, position
   stands, consensus statements and expert committees (IOC, ACSM, ECSS, IFOMPT, BJSM), recognised practitioner guidance.
2. Check that a threshold with no evidence behind it is labelled a heuristic in code and in `docs/evidence.md`.
3. Check that red flags escalate to "see a clinician" and that nothing diagnoses.
4. Check that the card shows `HealthAdviceText.disclaimer`.
5. Record the sources checked, proposed changes and residual uncertainty in the PR and evidence entry.
   Done when each rule and wording has a verdict.

## Review record

End the review with one JSON block. Use the full reviewed commit SHA from `git rev-parse HEAD`:

```json
{"format":"overreach.review","version":1,"headSha":"<full sha>","reviewer":"<harness and model>",
 "verdict":"changes","findings":[{"severity":"blocking","file":"path/to/file","line":1,"rule":"…","fix":"…"}]}
```

Use a repository-relative path and a one-based line for each finding. Use `blocking` for a finding that
must be fixed before merge and `minor` for other findings. Use `pass` exactly when no finding is
`blocking`. Use an empty findings array if there are none. Save the JSON object as a file for
`python3 scripts/post-review.py PR FILE`.
