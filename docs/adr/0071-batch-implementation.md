# 0071 — Batch bounded implementation work with Luna

- **Status:** Accepted
- **Date:** 2026-12-18

## Context

We want to reserve subscription capacity for planning and review while completing more verified changes.
On ten small Swift functions, the local-first workflow used fewer uncached Codex tokens in total but
needed 4,168 per accepted function. Batched Luna used 3,243. Both passed the visible examples. Independent
checks found three local defects. The [experiment record](../implementation-evals.md) describes the
sample, accounting and limits.

## Decision

When the runner supports model selection, use GPT-6 Luna for a batch of related, bounded implementation
steps within one claimed task. Harnesses that do not offer Luna use their cheaper coding model. Prepare the contracts and tests together, collect failures, then send
one repair batch. Keep architecture, ambiguous decisions and final review with the coordinator.
Use the [implementation skill](../../.agents/skills/implement-batch/SKILL.md) for the handoff.

Keep local implementation opt-in for evaluation. This decision covers development tooling only.
The app's coaching providers and the local context adapter in [ADR-0070](0070-local-coaching-mcp.md)
serve a different purpose.

## Consequences

One worker can reuse context across related edits. A larger batch can also couple failures. Keep a
separate check for each behavior and run the complete affected package before accepting the batch.
Reviewers should supply a reproducible input for a disputed result.

Reconsider routing by task category when repeated matched runs on fresh cases show comparable quality,
lower uncached Codex tokens per accepted change including repairs, and acceptable elapsed time on the
target machine. Record the model, quantization, workload, cache hits and review corrections. A single
successful replay or model release is insufficient evidence to change the default.
