---
name: implement-batch
description: Prepare, implement and verify several related edits within one Overreach task using a shared model context.
---

# Implement a bounded batch

Use the coordinating model for planning, architectural decisions and final review. When model
selection is available, prefer a stronger coordinator for these steps (GPT-6.X in Codex).

1. **Prepare once.** Read the issue and owning modules. Group edits with the same owner and shared context.
   For each behavior record its file and symbol, inputs, observable output, valid domain, one boundary
   and the focused test command. Resolve product decisions before handoff.
2. **Check the tests.** For a fix reproduce the failure on the parent. Include an independent check such
   as a known numerical example, an invariant, a real caller or an invalid input within scope. Check
   that a plausible wrong implementation fails. Keep acceptance expectations fixed during repair.
3. **Implement together.** Where delegation is available, give one worker (GPT-6 Luna in Codex, the
   harness's cheaper coding model elsewhere) the contracts, relevant source, tests and allowed paths
   together. Use the current session when already on that model or when delegation or model selection is unavailable.
   Keep local models for explicit [evaluations](../../../docs/implementation-evals.md).
   Return one diff, checks and unresolved decisions to the coordinator.
4. **Repair together.** Run each focused check. Collect failing inputs, expected and actual values,
   file and line, and the underlying compiler error or exception. Send all failures in one repair
   round to the same worker. Escalate unresolved behavior to the coordinator with its smallest reproducer.
5. **Verify.** Review the diff against each contract. Confirm objections with a counterexample or a
   repository rule. Run the affected package and [required checks](../../../AGENTS.md). Report
   accepted behaviors, remaining failures and review changes. Keep PR ownership with the task session.
