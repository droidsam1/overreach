# AI hybrid planning contract: next extensions

Updated 2026-12-03 · Builds on [ADR-0054](../adr/0054-hybrid-plans-from-ai.md) and the
[`overreach.plan` v2 reference](../ai-exchange.md#overreachplan-v2--ai--app)

The assistant defines training intent: what to train, how much, how it ranks and how it progresses. Overreach
places it in the calendar and adjusts each day from recovery, pain, availability and completed training. v2 covers
goals, routines, blocks and dated runs. This page lists what a coach still cannot express, and how to add it without
breaking replies that already work.

## Rules for every extension

- **Optional fields within v2.** A field that older v2 readers can ignore safely stays in v2. A field whose absence
  would be misread, such as a run with a window instead of a day, must fail validation in an older reader (here a
  missing `day`), so the import is refused instead of half-applied. Otherwise raise the version.
- **Intent, not rules.** The plan states ranges, priorities and preferences. The app keeps its evidence-backed rules
  (single-session ceiling, carry-over, readiness) and adds no new physiological thresholds for the contract.
- **History is not rewritten.** Completed sessions, confirmed calendar changes and the prescriptions recorded in
  past sessions stay, as v2 already guarantees.
- **Schema first.** Each extension adds its fields to the JSON Schema, the reader's field list and the tests that
  keep them identical, plus a scenario test that replays a realistic hybrid week.

## Gaps and proposals

| Need | Proposal | Needs in the app |
|---|---|---|
| Required vs. optional sessions | `required: false` on routines in a block and on run sessions. Optional work never counts as missed and never triggers a reschedule. | Follow-up and adherence (`WeekProgress`) count required sessions only. |
| Weekly frequency ranges (2–3 lifts, 0–2 runs) | `blocks[].frequency`: `{ "strength": { "min": 2, "target": 3, "max": 3 }, "run": { "min": 0, "max": 2 } }`. `sessionsPerWeek` stays as the strength target. | Adherence against `min`; Today offers sessions up to `max`. |
| Flexible scheduling | Run sessions per block without a date: `blocks[].runSessions[]` with `purpose`, dose, `preferredDays`, and `spacing` (e.g. not the day after `lower`). Dated `runs` stay for races and appointments. | The scheduler places sessions into the week using the run windows it already scores (`concurrent-lower-body-run`). |
| Structured run/walk | `structure`: `warmUp` and `coolDown` (minutes or metres) and `intervals` (`repetitions`, `work` and `recovery` by time or distance, recovery `walk`, `jog` or `stand`). | `PlannedRun.Prescription` gains the structure; Today shows it. The session ceiling keeps counting the whole session. |
| Skill, mobility, stability, technique | Routines with `kind` (`strength`, `skill`, `mobility`) and a time-based scheme (`sets` × `seconds`) that uses the hold progression of ADR-0053. | Workout logging of timed sets exists; plan and adherence treat these routines as optional by default. |
| Full rest weeks | `sessionsPerWeek: 0` (or `frequency.strength.max: 0`) on a block. | `plannedSessionsPerWeek` allows 0; follow-up reads it as planned rest, not missed sessions. |
| Week-specific volume and intensity | `blocks[].weeks[]`: `{ "week": 3, "setsMultiplier": 0.6, "rpeOffset": -1 }`, and the same for run sessions (`doseMultiplier`). | Prescriptions resolve the week's modifier before the load is chosen. |
| Stable block IDs, granular updates | Shipped in v2 (`blocks[].id`, extend mode). | — |

## Correctness notes from the v2 review

- Re-importing the same reply in extend mode is idempotent for blocks with an `id`, routines, settings and runs,
  including runs placed by week. Tests: `PlanHybridTests`.
- The run-length warning uses `SessionCeiling` with every recorded run (Garmin runs without a planned entry
  included), not only planned ones.
- Distances are whole sessions with walk breaks. Continuous running is what `run-walk-progression` grows inside a
  session; it is not a plan field. A goal of "5 km without stopping" would need a separate goal criterion
  (`longestContinuousRunMeters`), decided with that evidence entry.

## Order

1. Required and optional sessions, frequency ranges and rest weeks, because they share the adherence change.
2. Run sessions without dates, and the scheduler that places them.
3. Structured run/walk and skill or mobility routines.
4. Per-week modifiers.

Each step is its own PR with a scenario test for "2–3 lifts and 0–2 runs towards a pain-free 5 km".
