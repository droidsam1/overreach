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

A coach also needs to say which sessions are required and which are extras, a weekly range instead of one number,
runs without fixed dates, run/walk and interval structure, mobility or skill work with timed holds, rest weeks and
lighter or harder single weeks.

## Decision

Publish `overreach.plan` v2, a superset of v1 with optional fields:

- `goal` changes goal fields; absent fields keep their stored value. Running fields require a hybrid goal.
- `runs` adds, updates or removes planned runs. Each run has a `day` or a `week` and `weekday` counted from the
  plan's first block, or its start. An `id` from the context or an earlier import updates that run, and
  `remove: true` deletes it. Distances are whole sessions with walk breaks, as recorded runs report them.
- `blocks[].id` gives a block a stable key, stored with it and exported in the context, so a later plan can update
  it in place.
- `mode`: `replace` (default) keeps the v1 meaning and also replaces planned runs from the plan's first run on.
  `extend` updates blocks by key, appends the others after the last declared block and upserts runs by id, so
  importing the same reply twice changes nothing. Nothing the reply does not send changes.
- A block sent replaces the stored block, its run sessions included. The sessions are stored with the block and
  exported in the context; future runs of sessions or weeks the reply drops are removed and listed in the preview.
  Completed, moved and postponed runs stay. There is no merge mode: what is sent is what the block becomes.
- The preview shows the resulting plan (blocks not ended, runs from today on), each entry marked new, changed,
  removed or unchanged, and offers a request for the AI to restate the whole plan in `replace` mode when it is not
  what the athlete expected.
- Optional work: `required: false` on runs and run sessions, and `blocks[].optionalRoutines`. Optional work shows
  and counts when done, but is never planned in the week's progress, missed or rescheduled.
- Weekly ranges: `minSessionsPerWeek` and `maxSessionsPerWeek` around `sessionsPerWeek`. Adherence and the plan
  follow-up count the minimum; the next session waits for the next week once the maximum is reached.
  `sessionsPerWeek: 0` is a block without strength.
- `blocks[].runSessions`: weekly runs without dates. The app places them in every week of the block when the plan
  is imported (`RunSessionPlacement`): never on a day with a run or in the past, never the day after dated
  lower-body strength when the session asks, preferred weekdays first, then spread out. The placement is
  deterministic, so a re-import places them on the same days.
- Run structure in `prescription`: warm-up, cool-down, and repetitions of work and recovery by time or distance,
  with walking, jogging or standing recovery.
- Routine `kind` (`strength`, `skill`, `mobility`) and `hold` prescriptions (`sets` × `seconds`) for hold exercises,
  which start the hold progression of [ADR-0053](0053-exercise-aware-progression.md).
- `blocks[].weekAdjustments`: a week's `setsMultiplier`, `rpeOffset` and `runDoseMultiplier`. Workouts apply the
  sets and effort when no deload is running; the history-based loads are rescaled to the shifted effort.

The plan states intent, workload, priorities and progression. Overreach keeps choosing days, loads and the daily
adjustment, and adds no physiological threshold for these fields: the ranges it checks only guard against values
that make no sense.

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
- A hybrid week such as 2–3 lifts, a required run/walk session and an optional easy run is one block.
- Undated runs become dated planned runs at import. The athlete moves or postpones them like any other run, and
  Today's daily adjustment applies to them. Restating a block means restating the sessions it keeps; the context
  gives them back so the assistant does not need to remember them.
- `blocks[].runSessions` only avoid lower-body days that are dated in the strength calendar; an undated rotation
  gives no days to avoid. The contract and what each side decides are in
  [the hybrid planning contract](../design/ai-hybrid-planning-contract.md).
