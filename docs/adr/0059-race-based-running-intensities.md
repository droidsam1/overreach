# 0059 — Race-based running intensities and plan checks

- Status: accepted
- Date: 2026-12-09

## Context

Performance goals need training paces and a check of planned running. Recorded training runs do not show whether an
effort was maximal, so a model fitted to them can only guess.

## Decision

- Paces come only from a race in the last 12 weeks: an activity marked as a race or linked to a planned race.
  Equivalent times use Riegel's formula within 1.5 km to a half marathon.
- Without a race the app gives talk-test guidance. Critical speed and best training stretches are not used here;
  ADR-0060 adds a time trial and a labelled training estimate.
- Heart-rate zones stay on the athlete's own scale (ADR-0040); the app derives none.
- Plan checks and goal realism are suggestions and never change the plan (ADR-0013).
- One answer, `RunningIntensityAssessment`, serves Plan and the AI plan evaluation. Nothing is stored.

## Consequences

Athletes who never race see no paces until they link a time trial. A hilly or hot race gives slow paces.
