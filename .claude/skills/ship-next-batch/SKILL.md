---
name: ship-next-batch
description: Coordinate two or three ready Overreach priorities and measure cost against separate runs.
---

# Ship the next Overreach priorities in parallel

Run from the coordinator checkout. Use `py -3` on Windows and `python3` elsewhere.
Keep one row per task with issue, PR, worktree, checked head, review and CI status.
Choose models by role using the harness's available models. Keep planning, architecture and final decisions
with the coordinator. Prefer a different model for independent review when practical.

| Harness | Coordinator | Light worker | Escalation |
| --- | --- | --- | --- |
| Codex | Current stronger model | GPT-6 Luna when available | GPT-6.2 Sol when available |
| Claude Code | Current stronger model | Available cheaper coding model | Available stronger model |
| Other | Current session | Available cheaper coding model | Available stronger model |

If a named model is unavailable, choose an available cheaper coding model for the light worker and a
stronger model for escalation. If selection or delegation is unavailable, use the current session.
Record the effective model when known. Escalate unresolved architecture or correctness questions
to the coordinator.
Record models and review outcomes for every run. When explicitly evaluating the Luna workflow, use the
[comparison procedure](../../../docs/implementation-evals.md#two-task-workflow-comparison). Use the
harness's supported usage reports and mark unavailable data as incomplete. When the harness exposes quota,
snapshot both usage windows before reservation and after the batch.

1. **Reserve before delegating.** Check available roles and record the chosen models or session fallback.
   Run `python3 scripts/claim-task.py --next --worktree --batch 3`
   for three tasks or pass `--batch 2` for two. Use the fresh-checkout procedure from
   [ship-next](../ship-next/SKILL.md) if the selector reports `STALE`. Pair each `CLAIMED` line
   with its preceding `WORKTREE` line. Continue with confirmed claims on a partial batch and report
   any incomplete reservations. Confirm the affected modules from the issues before starting workers.
   Dispatch in priority order and run overlapping implementations sequentially.
2. **Implement.** Start at most two workers with fresh contexts and the available light model.
   Record the effective model from the harness when available. Resolve a mismatch before dispatching more work.
   Pass each its issue, draft PR, absolute worktree, acceptance criteria and relevant checks.
   Start at step 2 of [ship-next](../ship-next/SKILL.md) in the assigned worktree. Ask each worker to
   implement, run checks, complete the draft description, push and return the PR, full SHA and check
   results. The worker stops at handoff. Keep orchestration, review and CI with the coordinator.
   Dispatch the third reserved task when an implementation slot is free. Reuse its original worker
   for repairs when possible. Each worker implements its claimed task directly in one context.
   Keep routine decisions, repairs and follow-up with the worker. For an unresolved product or architectural
   tradeoff, or a correctness blocker after one focused repair, ask the available escalation model one bounded question in
   a fresh context. Send the competing options, relevant evidence and smallest reproducer in one handoff.
   Apply the decision with the worker or current session and record the reason for escalation.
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
   Report each issue, PR, model, reviewed SHA, CI state, unresolved blocker and the root session ID
   for usage reporting. Include any separate escalation or review session IDs.
