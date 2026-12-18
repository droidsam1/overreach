---
name: ship-next
description: Claim and implement the next available Overreach priority in an isolated worktree. Use for /ship-next or a request to implement the next Overreach task.
---

# Implement the next Overreach priority

1. Fetch `origin/main`, then run `python3 scripts/claim-task.py --next --worktree` (`py -3` on Windows) from a
   checkout whose selector files match `origin/main`. The script checks this and exits `STALE` before creating a
   worktree or PR when run from old code. If stale, create a temporary detached worktree at `origin/main`, run the
   selector there, and remove that temporary checkout after it prints the task `WORKTREE`. Wait for `CLAIMED` and use
   the last task `WORKTREE` path in every command that follows. If the script reports `NONE` or fails, report why and
   any worktree or PR it created.
   The selector revalidates draft claims, closes obsolete claims it opened, and tries the next priority.
2. Read the current claimed issue and the [repository guide](../../../AGENTS.md) in the task worktree.
   Read prior merged PRs for the issue when present. An open issue can still have work after a partial merge.
   For related implementation steps follow [implement-batch](../implement-batch/SKILL.md).
   Implement the remaining acceptance criteria. If the claim is a tracker or requires a device or release
   operation, close the empty draft you opened and report the queue entry that needs correction.
3. Run the required checks and finish the claimed draft PR using the repository guide. Before merging, remove the
   completed row from `docs/priorities.md` and close the issue in the same PR, as required by that guide. Report the
   issue, PR and check status. This invocation covers one task.

## CI and merge

- **Checks only.** Run `python3 scripts/watch-prs.py 123 124` once for the batch. Report green and stop.
- **Authorized merge.** Run `python3 scripts/merge-pr.py 123` once. It waits for CI, squash-merges, and deletes the
  remote branch and its clean local task worktree/branch. If the worktree has uncommitted changes, it keeps the
  worktree and local branch and reports the path.
- **Authorized batch.** Collect trusted owners’ explicit handoffs. Run one coordinator from a trusted checkout
  with `python3 scripts/merge-pr.py --queue 123@<full-sha> 124@<full-sha>` in dependency order. Replace the
  placeholders. Each PR waits its turn before updating. Owners leave the branches idle and handle cleanup.
  Add `--rebase-behind` only with permission to rewrite those branches and run their code. It tries one clean
  rebase per outdated PR in a temporary clone, runs local checks, pushes with a lease and awaits fresh CI.
- **Wait.** Keep the process running. Use the longest blocking wait available. In Codex, loop over
  `tools.write_stdin` with empty input and a long timeout inside one `functions.exec` call until exit.
  Let the script poll GitHub. Skip parallel status queries, log reads and short sleep loops.
- **Stop.** On timeout, report pending checks. On failure, use `scripts/ci-failures.py` for failed CI.
  Return conflicts or a changed head to the owner. Resume the remaining queue with confirmed SHAs.
  For a retro, `scripts/session-usage.py --thread ID --phases` estimates work, repair and monitoring tokens.
