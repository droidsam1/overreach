# 0054 — Hybrid plans and plan extensions from AI replies

- **Status:** Accepted
- **Date:** 2026-12-03
- **Implementation:** `overreach.plan` v2 ([AI exchange](../ai-exchange.md#overreachplan-v2--ai--app))

## Context

`overreach.plan` v1 ([ADR-0017](0017-ai-exchange-channel.md)) carries routines, exercise settings and strength
blocks. An assistant asked for a hybrid plan, such as 2–3 strength sessions a week plus 0–2 runs towards a
pain-free 5 km, could not express the running half: the goal, its priority and the planned runs only reached the
app through the Plan screen. The context pack already exports them (`athlete.goal.running`, `runningSchedule`).

v1 also rewrites declared blocks from the plan's start. An assistant that only wants to add a block or two runs
must restate the whole plan, which it may not know.

## Decision

Publish `overreach.plan` v2, a superset of v1 with three optional fields:

- `goal` changes goal fields; absent fields keep their stored value. Running fields require a hybrid goal.
- `runs` adds, updates or removes planned runs. Each run has a `day` or a `week` and `weekday` counted from the
  plan's first block, or its start. An `id` from the context or an earlier import updates that run, and
  `remove: true` deletes it. Distances are whole sessions with walk breaks, as recorded runs report them.
- `blocks[].id` gives a block a stable key, stored with it and exported in the context, so a later plan can update
  it in place.
- `mode`: `replace` (default) keeps the v1 meaning and also replaces planned runs from the plan's first run on.
  `extend` updates blocks by key, appends the others after the last declared block, upserts runs by id and removes
  nothing else, so importing the same reply twice changes nothing.

Imports never change what already happened: completed runs, runs the athlete moved or postponed (unless removed
by id) and blocks that have ended stay. The plan expresses intent; scheduling and daily autoregulation stay with
the app's existing rules.

The app keeps reading v1 with its v1 meaning and reports v2 fields in a v1 message as ignored. Older apps refuse v2
with a request to update instead of importing only its strength half. The import preview lists the goal and every
run change before anything is saved, and flags planned runs more than 10% longer than the longest run of the 30
days before them, with the Plan screen's single-session ceiling and the recorded runs of every source
([ADR-0043](0043-running-dose-single-session-ceiling.md)).

## Consequences

- One reply can plan strength and running together, from scratch or as an extension of the current plan.
- Two JSON Schemas are published; tests keep each identical to the app's copy and to its validation.
- Optional sessions, frequency ranges, flexible windows, structured and skill sessions, rest weeks and per-week
  prescriptions need scheduling support first; they can extend v2 with optional fields later
  ([next extensions](../design/ai-hybrid-planning-contract.md)).
