# 0064 — Temporary strength routine variants

- **Status:** Accepted
- **Date:** 2026-12-10

## Context

An athlete can plan a lighter session or a return week without changing the saved routine. Whole-week
multipliers cannot express a skipped accessory or different rep targets for one routine (#567).

## Decision

Store optional routine variants inside a block's week adjustment, keyed by routine and exercise IDs. A variant
names its reason: deload, return after deload, or return after a break. Unspecified targets inherit from the base
routine. Validate references, duplicates, bounds and a nonempty resulting workout when importing.

Resolve explicit targets from the base prescription using the existing progression and load model. A selected
variant replaces whole-week and reactive deload reductions for that session; day-level caps still apply last.
Keep assistance unchanged, because decreasing assistance makes the exercise harder. Timed exercises retain
their time targets; working-set counts and omissions can change.

`RoutineExerciseTargets` in Analytics resolves repetition, power and timed prescriptions. Today and Train use
this resolver and the same display formatting. Timed prescriptions take precedence over stored repetition
settings; power exercises apply explicit rep and effort overrides. Preview and start use the same prepared exercises. Save the selected adaptation with the draft so resuming or
changing the date does not recalculate its contents from the current week. Retain the base routine ID for
rotation and bookings. Record actual completed work and exclude intentionally reduced targets from progression.
The next plain week resumes the base prescription without rewriting history or the routine.

Explicitly planned return weeks are allowed independently of the automatic strength-break threshold. Detected
breaks offer an optional easier session through the existing strength-specific state. Illness keeps its existing
symptom-led flow. The optional return session is not offered in a week that already reduces sets or effort (an accepted
deload or a planned reduction): that week's dose applies. No automatic multiweek return ramp is introduced: the available retraining evidence does not
establish a dose after a short vacation. See `retraining-after-break` and `deload-design` in the evidence register.

## Consequences

Plans and exports retain a stable routine identity. The optional wire fields preserve earlier v2 and v1 plans.
Backup format 4 adds the optional variants; versions 1–3 migrate without changing historical sessions.
Future adaptive return progressions require separate evidence and validation based on tolerated sessions.
