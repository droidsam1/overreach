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

Today and Plan can link one recently completed recording to one easy run when the recording started on the
planned local date or one day either side. Each stated duration or distance target must be within 25% when compared with the
recorded result, with at least one target available. This is a matching heuristic. Any other pending run on the
recording's date competes for it. If several recordings or entries could match, Today offers each compatible link
for confirmation. Optional runs follow the same matching rule. Race and time-trial recordings remain outside
automatic matching. Other planned purposes require an explicit same-day link.
An explicit unlink disables matching suggestions and automatic links for that entry.

The plan keeps its original date and the linked recording keeps its actual date. The weekly calendar shows the
run on its actual day and counts required-session completion in the week of the scheduled commitment.

## Consequences

Old profiles and backups can decode without the new fields. Backups preserve the full calendar. The optional
fields also travel in the existing AI context export. Choices entered in Plan describe the athlete's intent.
