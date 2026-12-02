# 0053 — Exercise-aware progression

- **Status:** Accepted
- **Date:** 2026-12-02
- **Implementation:** [#430](https://github.com/droidsam1/overreach/issues/430), [#431](https://github.com/droidsam1/overreach/issues/431), [#432](https://github.com/droidsam1/overreach/issues/432)

## Context

Session focus has applied the same automatic scheme to squats and lateral raises. The first-progression wave
can suggest 6, 4 and 2 reps for either exercise. The catalog records equipment and muscle attribution, which
cannot establish how an exercise should progress. A barbell curl and a barbell squat can share the same load
step despite very different working weights.

## Decision

Assign a progression profile to every built-in exercise by stable catalog ID. Shared recommendation paths
resolve explicit routine prescriptions first, then saved exercise settings, then a profile default.
Custom or imported exercises can choose a profile. Unclassified exercises start at 8–12 reps. Use the existing strength prescription (4 × 4 at RPE 8) for squat,
press, row and deadlift variants tagged as primary, and pull-ups or dips, when the focus is strength.
Otherwise, typical compound work uses 6–12, deadlifts 5–8, unilateral work 8–12 per side, and pull-ups and
dips 5–10. Assisted pull-ups progress reps before changing assistance. Adding counterweight would reduce
the training load, so the automatic target holds assistance.
General bodyweight accessories and isolation work start at 8–15. Lateral and rear-delt work, face pulls,
abduction, adduction and tibialis work start at 12–20. Treat these numbers as editable coaching defaults.
Default to advancing reps for accessories. Preserve the baseline log and explicit schemes.

Use routine prescriptions to select a different role for a movement. Handle effort and oversized load changes
with the equipment workflow in [ADR-0050](0050-strength-targets-for-available-equipment.md). Track isometric
work in seconds, power by repeatable quality, and conditioning by the relevant time, distance or pace.
Use 20 seconds for a new hold, then add five seconds after a manageable completed set, up to 60 seconds.
Conditioning repeats the previous time and distance and can add 2% to one measure after manageable effort.
A new conditioning exercise leaves its fields blank for a baseline. Power starts with short sets and repeats
the previous load. The athlete stops when speed or technique declines. The app does not infer speed from RPE.
Existing repeat-based prescriptions still apply where the athlete explicitly sets one.

## Consequences

The catalog classifies each new exercise explicitly. History and backups retain the same exercise identifiers
and stored prescriptions. Equipment jumps, missing effort and non-repetition performance need separate
validation through workout logging and previews.

## Evidence

See [exercise progression profiles](../evidence.md#exercise-progression-profiles--heuristic).
