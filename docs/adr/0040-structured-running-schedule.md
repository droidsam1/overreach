# 0040 — Structured runs in the shared schedule

- **Status:** Accepted
- **Date:** 2026-11-21

## Context

Plan already combines dated strength and running entries with explicit rest and an undated strength rotation.
A planned run stores a purpose, optional duration and distance, and an optional link to a recorded run.

## Decision

Keep the planned run identity and add optional prescription, race priority and scheduling fields. Store pace in
seconds per kilometre and recovery in seconds. Heart-rate zone and perceived effort use the athlete's own scale.
Keep the first date when moving an entry. A postponed entry retains its date for reference but is excluded from
active recommendations and same-day conflicts until the athlete reschedules it. An active running rest entry
continues to exclude other active running entries on that day. Strength and running keep separate rest rules.

Today and Plan can link one recently completed recording to an easy run up to two local days early or one
day late. Each stated duration or distance target must be within 25%, with at least one target available.
Intervals on the same day or up to two days early also require matching work and recovery laps or run/walk
evidence. With no lap detail, compare running and walking segments and durations against the prescription and
require moving time within 10% of the target. These tolerances are matching heuristics.

Moving one compatible entry onto the recording date resolves nearby alternatives. Otherwise, when several
run/walk prescriptions compete off the recording date, prefer a unique structural match. Remaining alternatives
require confirmation in Today. Race and time-trial recordings remain outside automatic matching. Other planned
purposes require an explicit same-day link. An explicit unlink disables matching suggestions and automatic
links for that entry.

An early completion retains the original date and moves the assignment to the actual day, including across a
week boundary. This also applies to completed lifts with a unique matching routine assignment in the next two
days and no existing strength assignment on the actual day. Strength and running keep separate rest rules.
Moving a credited lift back to a future date excludes that recording day from further automatic matching.
Automatic date moves require a refresh on the recording day. For a run first seen the following day,
a unique match due that day retains its scheduled date and a still-future match requires confirmation.
The recording stays unchanged. Today labels early completions and the future assignment disappears.

## Consequences

Old profiles and backups can decode without the new fields. Backups preserve the full calendar. The optional
fields also travel in the existing AI context export. Choices entered in Plan describe the athlete's intent.
