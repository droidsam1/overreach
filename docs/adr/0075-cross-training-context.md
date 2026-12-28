# 0075 — Cycling and swimming count as effort; only demanding rides raise leg caution

- **Status:** Proposed
- **Date:** 2026-12-28

## Context

Garmin rides and swims are imported (#860) and shown, but no rule reads them (#862). A long ride before a squat
day, or a week of swimming, changes nothing. Running mileage, plan completion and strength progression must stay
discipline-specific.

The evidence is thin (`cross-training-carryover`). Endurance work lowers strength for some hours, cycling at least
as much as running in mostly same-session tests of trained men. No trial gives a threshold for a ride or a swim
before a later session, or a decay curve.

## Decision

1. **Two separate effects.** Whole-body effort goes to the shared weekly load. Leg fatigue goes to
   `ConcurrentFatigue` (ADR-0060), for rides only.
2. **Rides can raise a caution, never a conflict.** A demanding ride adds a note before a quality run or heavy leg
   work, that day and the next. It never moves, removes or rewrites a session, and never changes the readiness colour.
3. **Swims count in weekly load only.** A demanding swim is named as a fact and changes no verdict.
4. **Missing effort is unknown.** It never reads as easy or hard, and the screen says so.

Inputs, rules and acceptance cases: [cross-training design](../design/cross-training.md).

## Consequences

- The weekly load ratio can change in either direction for people who ride or swim, so the deload signal can start
  or stop firing.
- Average heart rate hides intervals, and cycling and swimming usually reach a lower maximum than running, so
  effort is under-read without Garmin training effect.
- Apple Health rides and swims are not imported and stay outside these rules.
- Revisit when trials test these sequences, or when a post-session RPE (#515) is stored.
