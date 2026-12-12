# 0068 — Optional confirmed repeat easy-run effort comparison

- **Status:** Accepted
- **Date:** 2026-12-12

## Context

Recorded run effort exists, but the app cannot establish that two runs were comparable from names or pace. Effort may change for benign reasons such as weather, hills, progression, motivation or duration. A cue based on RPE alone must remain optional and descriptive.

## Decision

Store an optional athlete-confirmed protocol label, conditions confirmation and progression confirmation with each run effort report. Legacy reports decode without any confirmation. Analytics compares only valid self-reported RPE for unique continuous runs explicitly confirmed as the same easy protocol, similar route, grade and weather, and not an intentional progression. It separates a 42-day reference window (days 15–42) from a 14-day recent window, requiring four reference and two recent ratings and a two-point increase in recent median. Duration and distance must be within 25%/33%; known treadmill grade must match within 0.5 percentage point. Race, time trial and detected run/walk sessions are excluded. A neutral Today context shows values, counts and dates and asks the athlete to inspect conditions; symptom advice takes precedence. There are no automatic pace, load or calendar changes.

All thresholds are configurable review heuristics, not validated fatigue thresholds. This feature stays opt-in. If replay histories show noisy alerts, suppress them rather than tuning them as a fatigue detector.

## Consequences

Older backups remain compatible and do not opt users in. No weather or route sensor is introduced; confirmation is subjective and is named as a limitation in the cue and evidence entry. The current RPE prompt gets short optional protocol, conditions and progression confirmations. The comparison is computed in Analytics and exposed through TrainingServices.
