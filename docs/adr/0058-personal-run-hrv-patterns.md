# 0058 — Personal run HRV patterns

- **Status:** Accepted
- **Date:** 2026-12-09

## Context

Readiness compares measurements to a personal reference range. Today can also time one before/after
race comparison. Repeated paired readings let the athlete inspect a training pattern across multiple
bouts. The pairing leaves the influence of day-to-day measurement error, other exposures and why the
athlete trained at that time unresolved.
[Readiness input audit](0032-auditable-readiness-inputs.md) · [Reading timing](0034-reading-timing-and-race-tags.md)

## Decision

Show a local, observational Trends insight for the change in Garmin overnight RMSSD after comparable
moderate runs. Analytics applies fixed data-quality and reporting gates and returns the median, observed
middle-half range and sample count. TrainingServices assembles the inputs. Trends presents the
observation with its heuristic evidence level. See the [pilot methods](../design/readiness-and-hybrid-planning.md#personal-hrv-patterns).

Compute the insight on device from existing records. Keep it out of backups, shared reports and AI context.
Any future sharing requires an explicit athlete choice. Prescriptions stay governed by the existing
readiness, training load and safety rules, including illness, pain and red flags.

## Consequences

The insight can be absent even with many runs if few days meet the comparison conditions or if the
observations vary. Users with a recorded natural cycle need phase matching before participating.
Performance, return to baseline, resting HR response and deload effects require separate designs and
validation. Threshold calibration would require a separately approved opt-in with bounded changes,
an explanation and reset, and must preserve safety pathways.

## Retrospective comparisons

The [comparable observations specification](../design/readiness-and-hybrid-planning.md#comparable-personal-observations)
defines separate proposed lifting, running and recovery comparisons, including fixed lags,
held-out checks and abstention. It does not change the accepted pilot or authorize
calibration, sharing or new advice. Derived state remains local and can be discarded
and recomputed from corrected records.
