# 0076 — Local diagnostic journal

- **Status:** Accepted
- **Date:** 2026-12-28

## Context

An installed IPA gives no way to explain a visible error or a silent fallback (#724). There is no backend, and
system logs cannot be read or shared from the app by its user.

## Decision

- `Domain` defines typed events (operation, outcome, failure reason, attempt ID, time, and optional decoded and skipped record
  counts) with no free-text payload. Secrets, URLs, response bodies, personal and health data have no field to go into.
- Operation boundaries record through a `DiagnosticSink`; one `DiagnosticAttempt` correlates an outcome with the
  notice shown for it. Recording never throws.
- `DiagnosticsStore` keeps one JSON file of at most 7 days and 256 KiB, excluded from device backups and absent from
  Overreach backups. The oldest events go first; a corrupt file is replaced, an unreadable one is left alone.
- `App` creates the single journal. Children of #724 reuse it instead of adding a logger.

## Consequences

A new operation or failure reason is a new enum case; older builds skip entries they do not know. Events cannot carry
detail such as a status code, so a case has to name each distinction worth seeing. Each event rewrites the file,
which suits operation outcomes, not high-frequency tracing. Events not yet written are lost if the app is killed.
