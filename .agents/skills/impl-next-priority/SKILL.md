---
name: impl-next-priority
description: Claim and implement the next available Overreach priority in an isolated worktree. Use for /impl-next-priority or a request to implement the next Overreach task.
---

# Implement the next Overreach priority

1. From the Overreach repository, run `python3 scripts/claim-task.py --next --worktree` (`py -3` on Windows).
   Wait for `CLAIMED`. Use the last `WORKTREE` path in every command that follows.
   If the script reports `NONE` or fails, report its reason and any worktree or PR it created.
2. Read the claimed issue and the [repository guide](../../../AGENTS.md) in the new worktree. Implement the issue
   against its acceptance criteria. Use the priority list and claim script when choosing a task.
3. Run the required checks and finish the claimed draft PR using the repository guide. Report the issue, PR
   and check status. This invocation covers one task.
