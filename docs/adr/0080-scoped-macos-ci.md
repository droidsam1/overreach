# 0080 — Run macOS CI only for what a change can affect

- **Status:** Accepted
- **Date:** 2026-12-30

## Context

The macOS jobs are the slowest part of CI. They ran for every PR, built the app and then built it again to test
it, ran the whole accessibility audit and uploaded the full result bundle every time.

## Decision

- `scripts/ci_scope.py` decides, on Linux, which macOS jobs a PR needs. The build and test job is skipped only
  when every changed path is on a safe list (documentation, agent files, scripts that job does not run). The audit
  runs only when UI paths, a package manifest or its own machinery changed. Unknown paths and unreadable diffs run
  both. A push to `main` runs the build and tests, not the audit.
- A PR is always compared with `main`, whatever its base, and a change to `ci.yml` or `ci_scope.py` runs both jobs.
- The jobs depend on the scope job and run unless it said no. A skipped required check passes branch protection, so
  `scripts/merge-pr.py` accepts a skip only if the scope job succeeded and it reaches the same answer from the PR's
  file list.
- A PR audits light with default text and dark with accessibility text on iPhone 16. The nightly workflow runs all
  four configurations on iPhone 16 and iPhone 16 Plus.
- The app and UI tests are built once (`build-for-testing`, then `test-without-building`).
- A passing job uploads the exported attachments; a failing one uploads the full `.xcresult`, which holds them.

## Amendment (2026-12-31): the audit does not block merges

The audit kept failing on simulator timeouts and on findings that differed between runs, so unrelated PRs could not
merge. `scripts/merge-pr.py` still waits for it, and prints a warning instead of refusing when it does not pass.
Branch protection does not require it. Make it blocking again once it is stable (https://github.com/droidsam1/overreach/issues/1193).

## Consequences

- An accessibility regression can merge if the warning is ignored: read the failed audit of a PR that changes UI.

- A finding specific to dark with default text, light with accessibility text, or caused by a change outside the
  UI paths, appears in the nightly run after the merge.
- A test or build that starts reading a documentation or script file must take it off the safe list;
  `scripts/test-ci-scope.py` checks the paths Swift code names as string literals.
- PRs checked before the scope job existed have no skipped jobs and merge as before.
