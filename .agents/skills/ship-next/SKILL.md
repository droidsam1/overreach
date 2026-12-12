---
name: ship-next
description: Claim and implement the next available Overreach priority in an isolated worktree. Use for /ship-next or a request to implement the next Overreach task.
---

# Implement the next Overreach priority

1. From the Overreach repository, run `python3 scripts/claim-task.py --next --worktree` (`py -3` on Windows).
   Wait for `CLAIMED`. Use the last `WORKTREE` path in every command that follows.
   If the script reports `NONE` or fails, report its reason and any worktree or PR it created.
2. Read the claimed issue and the [repository guide](../../../AGENTS.md) in the new worktree. Implement the issue
   against its acceptance criteria. Use the priority list and claim script when choosing a task.
3. Run the required checks and finish the claimed draft PR using the repository guide. Report the issue, PR
   and check status. This invocation covers one task.

## CI and merge

- **Checks only.** Run `python3 scripts/watch-prs.py 123 124` once for the batch. Report green and stop.
- **Authorized merge.** Run `python3 scripts/merge-pr.py 123` once. It waits for CI and squash-merges.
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
