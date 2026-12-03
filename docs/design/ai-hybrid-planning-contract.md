# AI hybrid planning contract

Updated 2026-12-03 · [ADR-0054](../adr/0054-hybrid-plans-from-ai.md) · Field reference:
[`overreach.plan` v2](../ai-exchange.md#overreachplan-v2--ai--app)

The assistant defines training intent: what to train, how much, what ranks first and how it progresses. Overreach
places it in the calendar and adjusts each day from recovery, pain, availability and completed training. This page
says which side decides what, and how the contract grows without breaking replies that already work.

## Who decides what

| Need | The plan says | The app does |
|---|---|---|
| Required vs. optional sessions | `required: false` on runs and run sessions; `blocks[].optionalRoutines` for extras. | Shows and counts optional work when done. Never plans it in the week's progress (`WeekProgress`), never counts it as missed (`PlanReviewer`), never reschedules it. |
| Weekly frequency (2–3 lifts) | `minSessionsPerWeek`, `sessionsPerWeek` (target), `maxSessionsPerWeek`. | Adherence and missed sessions use the minimum. `PlanSchedule` stops offering sessions once the week reaches the maximum. |
| Weekly runs (0–2) | `blocks[].runSessions`, each required or not, with `preferredDays` and `avoidDayAfterLowerBody`. Dated `runs` for races, tests and appointments. | Places each session every week of the block at import (`RunSessionPlacement`): never on a day with a run or in the past, never the day after dated lower-body strength when asked, preferred days first, then spread out. Same reply, same days. |
| Run/walk and intervals | `prescription`: warm-up, cool-down, repetitions of work and recovery by time or distance, `recovery` walk, jog or stand. | Shows the structure on the run. Duration and distance cover the whole session, so the single-session ceiling (ADR-0043) still applies. |
| Skill, mobility, technique | Routine `kind`; `hold` prescriptions (`sets` × `seconds`). | Starts the hold from the plan, then uses the hold progression of ADR-0053. |
| Rest weeks | `sessionsPerWeek: 0` on a block. | Offers no strength session; the week is planned rest, never behind. |
| Week-specific volume and intensity | `weekAdjustments`: `setsMultiplier`, `rpeOffset`, `runDoseMultiplier`. | Scales sets and target RPE of that week's workouts unless a deload is running; loads still come from history. Scales run sessions' duration and distance. |
| Granular updates | `blocks[].id`, `runs[].id`, `mode: "extend"`. A block sent is the whole block, `runSessions` included (copied from `declaredBlocks`). | Updates by key and appends the rest. Removes runs removed by id and future runs of a sent block that it no longer places, listed in the preview. Leaves alone what is not sent. |
| Seeing the result | Nothing. | The preview shows the whole plan after confirming: every block that has not ended and every run from today on, each marked new, changed, removed or unchanged, with counts and how the reply combines with the plan. *Not what you expected?* copies a request with the athlete's note, that plan and what it removes, asking for the whole plan again in `replace` mode. |

## Rules for every extension

- **Optional fields within v2.** A field that older v2 readers can ignore safely stays in v2. A field whose absence
  would be misread must fail validation in an older reader, so the import is refused instead of half-applied.
  Otherwise raise the version.
- **Intent, not rules.** The plan states ranges, priorities and preferences. The app keeps its evidence-backed rules
  (single-session ceiling, carry-over, readiness) and adds no physiological thresholds for the contract. Validation
  ranges only reject values that make no sense.
- **History is not rewritten.** Completed sessions, runs the athlete moved or postponed, blocks that have ended and
  the prescriptions recorded in past sessions stay.
- **Schema first.** Each extension adds its fields to the JSON Schema, the reader's field list and the tests that
  keep them identical, plus a scenario test of a realistic hybrid week (`PlanSessionsTests`, `PlanHybridTests`).

## Correctness

- Importing the same reply again changes nothing, in `replace` and `extend` mode, for blocks with an `id`, routines,
  settings, dated runs and run sessions. Placement ignores the plan's own earlier runs and keeps those the athlete
  completed, moved or postponed.
- The run-length warning uses `SessionCeiling` with every recorded run (Garmin runs without a planned entry
  included), not only planned ones.
- Distances and durations are whole sessions with walk breaks. Continuous running is what `run-walk-progression`
  grows inside a session; it is not a plan field. A goal of "5 km without stopping" sets `goal.running.continuous`,
  met only when a recording's longest running segment also reaches the distance. Evidence and open decisions:
  [continuous 5 km](continuous-5k.md).

## Limits

- Run sessions avoid lower-body days only when strength is dated in the calendar; an undated rotation gives none.
- Optional routines are kept with the block and shared in the context; Train does not suggest them yet. They can be
  started from the routine list like any routine.
