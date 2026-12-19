# Contributing to Overreach

Thanks for your interest! Overreach is a small project; these rules keep it maintainable.

## Before you start

- Read [`AGENTS.md`](AGENTS.md) for the module layout and dependency rules, and [`CODING_STANDARDS.md`](CODING_STANDARDS.md) for the coding rules.
- For anything bigger than a bug fix, open an issue first so we can agree on the approach.
- Architectural changes need an ADR in `docs/adr/` (copy the template in `0000-template.md`).

## Workflow

1. Fork and create a branch: `feat/short-description`, `fix/short-description` or `docs/...`.
2. Keep pull requests focused: one feature or fix per PR.
3. Write tests for logic in `OverreachCore`. Cover screen behavior in Presentation tests.
   Include a SwiftUI preview for UI changes.
4. Run the compact local check before pushing: `python3 scripts/check-local.py` (Windows: `py -3 ...`). It also
   registers merge drivers for the changelog and String Catalogs. Check the output for skipped checks.
   Without SwiftLint or Docker, local lint checks only the length of changed lines. CI runs the full rules.
5. Use [Conventional Commits](https://www.conventionalcommits.org/): include a scope in commits and PR
   titles, for example `feat(plan): preview a training week` or `fix(history): preserve imported rides`.
   A fix needs a regression test. If a test is impractical, explain why in the PR body using
   `No regression test: <reason>`.
6. Update `CHANGELOG.md` under *Unreleased* when the change is user-visible.

### For agents with repository write access

Open a clone of Overreach in Codex and enter `$ship-next`, or use `/ship-next` in Claude Code. The
[project skill](.agents/skills/ship-next/SKILL.md) ships with the repository. Reserving a task requires GitHub
CLI authentication and permission to push a branch and open a draft PR on the repository.

For a named task, run `python3 scripts/claim-task.py <issue-url>` from a fresh checkout. The oldest open PR
claiming the task wins. For a read-only queue lookup, use `python3 scripts/claim-task.py --next --dry-run`.
For two or three independent priorities, follow [ship-next-batch](.agents/skills/ship-next-batch/SKILL.md).
Each task has its own branch and PR. Fork contributors can use the regular workflow above.

### Parallel PRs

When open PRs change the same files, fetch both current branch heads and preview their merge with
`git merge-tree --write-tree origin/branch-a origin/branch-b`. This leaves the checkout intact. If the preview
reports conflicts, agree on the integration order and rerun it after either head changes.

### CI and merge

Every PR needs green CI and an independent adversarial review with no blocking findings on the same
commit. Follow the [review procedure](.agents/skills/review/SKILL.md) and post the record with
`python3 scripts/post-review.py 123 review.json`. Replace 123 with the PR number throughout.

Run `python3 scripts/watch-prs.py 123` to follow checks. Inspect failures with
`python3 scripts/ci-failures.py 123`. After a push, repeat review and checks for the new head.

Leave the PR for a maintainer unless authorized to merge. With authorization, mark it ready and run
`python3 scripts/merge-pr.py 123`. See [CI and merge](.agents/skills/ship-next/SKILL.md#ci-and-merge)
for coordinated merges and branch cleanup.

## Code guidelines

- Swift 6 with strict concurrency; no warnings.
- Features never import other features or concrete data modules — depend on `Domain` protocols.
- Views only render (ADR-0014): logic, filtering and rule texts go in the feature's presentation module in
  `OverreachCore`, with tests.
- All metrics are optional; handle missing data gracefully.
- User-facing strings go through the String Catalog in English, Spanish and Galician (ADR-0015).
- Accessibility: support Dynamic Type and VoiceOver in every new view.
- No secrets, personal data or real health exports in the repository. Use anonymised fixtures.

## Contributor agreement

By contributing, you agree that your contribution is licensed under the project's license and that the
maintainer may relicense the project in the future. (The exact license is still being decided; this
section will be updated with a DCO or CLA when it is.)

## Code of conduct

This project follows the [Code of Conduct](CODE_OF_CONDUCT.md).
