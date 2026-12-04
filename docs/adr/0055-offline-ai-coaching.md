# 0055 — Offline AI coaching workflow

- **Status:** Accepted
- **Date:** 2026-12-04

## Context

The [hybrid exchange](0054-hybrid-plans-from-ai.md) imports a plan with preview and confirmation. A model
reviewing a block still has to extract facts from a context pack and has no portable way to check a proposed
plan against the athlete's current state. The [capability audit](../design/ai-coaching-audit.md) identifies
the calculations and importer to reuse.

## Decision

- **Domain** supplies typed records, dates and catalog references. **Analytics** owns pure calculations,
  placement and evidence-linked findings. **TrainingServices** reads approved sources, deduplicates
  recordings and composes analyses for an explicit period. Evaluation uses the same Core rules and a
  fixed input snapshot, calendar and as-of day.
- **Reports** shapes the compact report from Core results. **AIExchange** owns its wire format and
  uses the existing plan reader, importer and outcome to validate a candidate. Projection uses the
  imported outcome in memory. Report structure errors, contextual import issues, workload warnings,
  heuristic projections and symptom guidance separately. A valid import conveys compatibility.
  Forecasts convey estimates with assumptions and coverage. Symptom guidance uses Core's existing evidence
  and uncertainty, with no diagnosis or safety guarantee.
- **Coaching guidance** gives the model the order of work: read facts, interpret, draft, evaluate, revise,
  then offer the validated plan. The model chooses strategy given goals, availability and preferences and
  explains tradeoffs. Use catalog references from the input. Package guidance as a dispatcher and shared
  Markdown references in a dedicated coaching directory, with a manifest listing entry points and supported
  artifact formats and versions. Discover it from the CLI and the AI exchange reference, independently of
  coding-agent skills. A provider can load it without installing an app plugin.
- **Adapters** handle files and user interaction. Ship a local CLI over explicit input and output paths first.
  Route any later MCP capabilities through the same Core entry points, scoped to approved artifacts and
  read-only evaluation. No backend, account or model provider is required.

### File contract

Keep context v1 and both plan versions as specified in the [exchange reference](../ai-exchange.md).
Introduce independent `overreach.analysis` v1 and `overreach.plan-evaluation` v1 envelopes in their implementation
issues. The analysis states the producer, observation window, as-of day, calendar/time zone, units and source
coverage. Each summary distinguishes observed values from estimates and identifies applicable rules and evidence.
An absent value indicates missing or withheld data. Zero requires coverage. The evaluation carries candidate format
and version, analysis scope, assumptions and stable diagnostic codes with field paths where applicable. Compare
candidates using the same snapshot and constraints. A compact report can omit the baseline state needed by the
importer. For evaluation, use an explicitly supplied local input containing the authoritative catalog and current
plan state, or report the affected checks as unavailable.

Illustrative CLI contract for [#477](https://github.com/droidsam1/overreach/issues/477):

```text
overreach analyze --input selected-context.json --output analysis.json
overreach evaluate --input selected-context.json --plan candidate.json --output evaluation.json
```

The first command reports the facts supported by the supplied context. The second reports outcomes only for checks
whose inputs are available. Commands fail with a nonzero exit status for unreadable inputs, unsupported versions
or a rejected candidate, with structured diagnostics when the output can be written. Warnings alone permit success.
Publish supported format/version pairs and use the app-advertised import schema before authoring a candidate.
Follow ADR-0017 for compatible additions and breaking changes. Reject unsupported versions explicitly and preserve
the meaning of v1 imports. The CLI writes reports; an importable plan remains an `overreach.plan` artifact.

### Privacy and confirmation

Start with the selected period and the fields needed for the question. Apply health and cycle selection before
sharing any derived result, including where a readiness or pain finding would reveal a withheld input.
Default to aggregates and omit raw tracks, precise locations, provider payloads, credentials and free-text notes
from the compact report. Show the user the outbound artifact before sharing it. Keep diagnostics free of input
payloads in telemetry and logs. A future adapter gets access only to user-selected files and actions for that
session. Keep analysis and validation offline and keep local evaluation inputs local unless the user shares them.

The app reads and validates the proposal against current state, previews all changes and saves only after explicit
confirmation. Evaluating a plan never writes the athlete's data. Preserve completed history and existing
import semantics.

## Consequences

The file workflow is portable and testable with synthetic records. Core remains the authority for calculated
facts and compatibility. Each new wire format needs version coverage, unit and missing-data tests, and a synthetic
fixture. Reports, evaluation and coaching guidance can ship incrementally before an optional MCP adapter.
