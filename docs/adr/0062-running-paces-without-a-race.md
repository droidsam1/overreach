# 0062 — Running paces without a race

- Status: accepted
- Date: 2026-12-09
- Amends: [ADR-0061](0061-race-based-running-intensities.md)

## Context

ADR-0061 gives paces only from a race, so athletes who never race see only the talk test. The evidence
(`running-critical-speed`, `running-training-best-efforts`) allows a critical-speed estimate from hard training
efforts, but only as a lower bound: nothing shows a training effort was maximal, and watch speed is noisy. A short
maximal time trial is the clean source of a maximal effort.

## Decision

- A race still wins. The estimates below apply only when no race lies in the last 84 days.
- **Time trial.** The app offers a 12-minute all-out run, on flat ground, rested and in mild weather. The athlete
  marks the run as a time trial. It counts like a race: its distance and 12 minutes feed Riegel's formula, no "at
  least" label. Its distance must be within 1.5–21.2 km and the run must pass the existing pace and descent checks.
- **Training estimate.** Without a race or time trial, critical speed (CS) is fitted from the best efforts of the last
  42 days: at least two efforts of 3–30 minutes whose durations differ by a factor of 2 or more, as distance over
  time of a window and never instantaneous speed. D′ is not used.
- **From CS to paces.** CS is treated as a 30-minute performance: a pseudo race of 30 minutes at CS pace. Every pace
  then comes from the existing Riegel code, so threshold (one-hour pace) is about 4% slower than CS and intervals
  follow the 3–5 km rule. The easy ceiling is checked against 82% of CS speed (Hunter 2024); the 30-minute
  assumption is a heuristic and a test keeps the two within a few percent.
- **Label.** A training estimate is a range with a floor and says "at least" in every language. It never marks a goal
  "far beyond", and can only show a goal as within what the athlete already ran. Only a race or time trial can.
- Suggestions only (ADR-0013). No heart-rate zones, no VO₂max, no D′ and no threshold from the heart-rate curve.
- Heart-rate pace trends, decoupling and slower-than-prescribed detection are separate slices; they never change
  paces.
- Nothing is stored. The time-trial mark is additive and optional (ADR-0018).

## Consequences

Athletes who never race get paces after one hard training block or a 12-minute test, with a visible caveat. Paces
from training runs run slow if the athlete never ran hard, which the label says. A time trial adds a flow and a
suggestion in Plan. Slices and tests are in [running fitness without a
race](../design/running-fitness-without-race.md).
