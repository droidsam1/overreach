# 0070 — Scope coaching MCP to one local context export

- **Status:** Accepted
- **Date:** 2026-12-13

## Context

The [model-independent coaching workflow](../coaching-workflow.md) already supports portable context,
deterministic analysis and plan validation. Clients that support stdio MCP can discover and call those
operations directly. A connector sees data selected for the client and may pass it to a model provider.

## Decision

Provide an optional [stdio adapter](../coaching-mcp.md) scoped by its launch configuration to a single
Assistant context export. Use the [MCP tools and lifecycle protocol](https://modelcontextprotocol.io/specification/2025-11-25)
and reuse the offline CLI's versioned outputs. Keep plan validation and comparison together. Accept an
inline plan proposal for evaluation and leave artifact creation to the offline CLI's explicit export.
Use only snapshot data, with training and check-in notes removed before analysis.

## Consequences

Each athlete controls when the client receives an updated snapshot. Local clients can discover tools and
compare proposed plans using the same rules as the CLI. Bringing the service to hosted clients requires a
separate ADR covering authentication, authorization, retention and deletion.
