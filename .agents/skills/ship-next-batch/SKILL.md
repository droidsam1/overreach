---
name: ship-next-batch
description: Reserve and ship up to three independent Overreach priorities with explicit GPT-6 Luna workers. Use for a parallel batch of next priorities.
---

# Ship the next Overreach priorities in parallel

Run from the coordinator checkout. Use `py -3` on Windows and `python3` elsewhere.
Keep one row per task with issue, PR, worktree, checked head, review and CI status.

1. **Reserve before delegating.** Check that the harness can select `gpt-6-luna` explicitly. If unavailable,
   report the limit before reserving. Run `python3 scripts/claim-task.py --next --worktree --batch 3`
   for three tasks or pass `--batch 2` for two. Use the fresh-checkout procedure from
   [ship-next](../ship-next/SKILL.md) if the selector reports `STALE`. Pair each `CLAIMED` line
   with its preceding `WORKTREE` line. Continue with confirmed claims on a partial batch and report
   any incomplete reservations. Use priority order and stagger claims with overlapping implementation
   files. Confirm the affected modules from the issues before starting workers.
2. **Implement.** Start at most two workers with fresh contexts and explicit `gpt-6-luna` selection.
   Record the effective model from the harness when available. Resolve a mismatch before dispatching more work.
   Pass each its issue, draft PR, absolute worktree, acceptance criteria and relevant checks.
   Start at step 2 of [ship-next](../ship-next/SKILL.md) in the assigned worktree. Ask each worker to
   implement, run checks, complete the draft description, push and return the PR, full SHA and check
   results. The worker stops at handoff. Keep orchestration, review and CI with the coordinator.
   Dispatch the third reserved task when an implementation slot is free. Reuse its original worker
   for repairs when possible. Each worker implements its claimed task directly in one context.
3. **Review fixed heads.** For each checked handoff run `python3 scripts/ship-review.py prepare PR SHA`.
   Give a fresh independent reviewer the issue, PR, returned checkout, SHA and record path.
   Use [review](../review/SKILL.md) and the model routing in [ship-next](../ship-next/SKILL.md).
   The reviewer verifies the assigned checkout with `verify-review-checkout.py` and writes the review
   JSON to the assigned record path. Run `python3 scripts/ship-review.py finish PR SHA CHECKOUT`.
   Exit 3 returns blocking findings for one grouped repair. Review the new pushed SHA in a fresh
   context. A passing record is posted against the current PR head by the script.
4. **Follow CI once for the batch.** For each final reviewed head pass `PR@FULL_SHA` to one
   `python3 scripts/watch-prs.py` process. Use the waiting and failure procedure in
   [ship-next](../ship-next/SKILL.md#ci-and-merge). Send CI failures to the owning worker and repeat
   review and CI for any replacement head. Follow the same merge procedure if authorized.
   Report each issue, PR, model, reviewed SHA, CI state and any unresolved blocker.
