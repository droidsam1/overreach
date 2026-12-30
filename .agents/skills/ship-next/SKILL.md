---
name: ship-next
description: Claim and implement the next available Overreach priority in an isolated worktree. Use for /ship-next. For multiple priorities use ship-next-batch.
---

# Implement the next Overreach priority

For two or three independent priorities, follow [ship-next-batch](../ship-next-batch/SKILL.md).

Before claiming, create a tracked plan (use a checklist if no plan tool is available) with these milestones:

- Claim recorded with issue, draft PR and task worktree.
- Acceptance criteria implemented and the draft PR description completed.
- Required local checks passed and the checked commit pushed.
- Independent review passed and posted for the pushed commit.
- CI green for that commit, and merge confirmed when authorized.

Update the plan with evidence as each milestone completes. After `CLAIMED`, continue directly to implementation
in the same turn. Before sending a final response, check every milestone. If work remains, continue from the
first incomplete milestone. End early only for an explicit stop, an ineligible claim, a concrete blocker you
cannot resolve, or a required authorization. Report the first incomplete milestone and why it cannot proceed.

1. Fetch `origin/main`, then run `python3 scripts/claim-task.py --next --worktree` (`py -3` on Windows) from a
   checkout whose selector files match `origin/main`. The script checks this and exits `STALE` before creating a
   worktree or PR when run from old code. If stale, create a temporary detached worktree at `origin/main`, run the
   selector there, and remove that temporary checkout after it prints the task `WORKTREE`. Wait for `CLAIMED` and use
   the last task `WORKTREE` path in every command that follows. If the script reports `NONE` or fails, report why and
   any worktree or PR it created.
   The selector revalidates draft claims, closes obsolete claims it opened, and tries the next priority.
2. Read the current claimed issue and the [repository guide](../../../AGENTS.md) in the task worktree.
   Read prior merged PRs for the issue when present. An open issue can still have work after a partial merge.
   Before implementation, capture the original user outcome, search for the concept's consumers, and map affected
   surfaces, shared owners, intentional differences, deferrals and evidence in the PR. If context is missing, use
   linked reports and state assumptions. Follow [task intent and surface coverage](../../../CODING_STANDARDS.md#task-intent-and-surface-coverage).
   For related implementation steps follow [implement-batch](../implement-batch/SKILL.md).
   Implement the remaining acceptance criteria. If the claim is a tracker or requires a device or release
   operation, close the empty draft you opened and report the queue entry that needs correction.
   If that issue was `UNLISTED`, open a PR that links it under "Needs a person or an iPhone" or "Deferred" in
   `docs/priorities.md`; `--next` picks it again until that merges.
3. Run the required checks and finish the claimed draft PR using the repository guide. Before merging, remove the
   completed row from `docs/priorities.md` and close the issue in the same PR, as required by that guide. Report the
   issue, PR and check status. This invocation covers one task.
4. Push the checked commit and classify it with `python3 scripts/review-tier.py --base origin/main`. Run
   [review](../review/SKILL.md) in a fresh subagent at that SHA. Hand over the diff, issue and repository docs
   in an isolated checkout. Prefer a cheaper model for bounded agent-tier diffs (GPT-6 Luna in Codex). Use a stronger available model
   for owner-tier, complex or uncertain reviews, and a different model from the implementer when practical.
   Pass the reviewer the absolute checkout path and full pushed SHA. Set the working directory explicitly for
   every repository command. Before reading the diff or running checks, run
   `python3 scripts/verify-review-checkout.py ASSIGNED_PATH EXPECTED_SHA` from the assigned checkout
   (`py -3` on Windows), and confirm the PR head is the same SHA. On a mismatch, correct the checkout and repeat
   verification. Include the verified path and SHA in the handoff so the coordinator can check both before
   posting the review record.
   Fix blocking findings, rerun checks, and repeat the fresh review on the new SHA. Post the final record with
   `python3 scripts/post-review.py PR FILE`. A posted pass finishes this step.

## CI and merge

- **Checks only.** Run `python3 scripts/watch-prs.py 123 124` once for the batch. Report green and stop.
- **Authorized merge.** Mark the PR ready and run `python3 scripts/merge-pr.py 123`. The passing review
  and green CI must match the head for either risk tier. A failed accessibility audit only warns (ADR-0080): if
  the PR changes UI, read its findings and fix those it caused. It squash-merges and deletes the
  remote branch and its clean local task worktree/branch. If the worktree has uncommitted changes, it keeps the
  worktree and local branch and reports the path.
- **Authorized batch.** Collect trusted owners’ explicit handoffs. Run one coordinator from a trusted checkout
  with `python3 scripts/merge-pr.py --queue 123@<full-sha> 124@<full-sha>` in dependency order. Replace the
  placeholders. Each PR waits its turn before updating. Owners leave the branches idle and handle cleanup.
  Add `--rebase-behind` only with permission to rewrite those branches and run their code. It tries one clean
  rebase per outdated PR in a temporary clone and pushes with a lease. Review and post against the new head
  before resuming the queue.
- **Wait.** Keep the process running. Use the longest blocking wait available. In Codex, loop over
  `tools.write_stdin` with empty input and a long timeout inside one `functions.exec` call until exit.
  Let the script poll GitHub. Skip parallel status queries, log reads and short sleep loops.
- **Stop.** On timeout, report pending checks. On failure, use `scripts/ci-failures.py` for failed CI.
  Return conflicts or a changed head to the owner. Resume the remaining queue with confirmed SHAs.
  For a retro, `scripts/session-usage.py --thread ID --phases` estimates work, repair and monitoring tokens.
