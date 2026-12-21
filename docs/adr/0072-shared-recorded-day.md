# 0072 — Share recorded training facts by calendar day

- **Status:** Accepted
- **Date:** 2026-12-20

## Context

The History month grid and selected-day detail read completed strength sessions, recorded strength activities,
runs and cardio activities. Today reads similar records for its week card, while `WeekProgress` separately decides
planned-session completion and day state. A recorded indoor ride can therefore appear in History's list but not
its calendar or Today. Two rides also need to remain two activities in detail while producing one cycling marker
and one trained calendar day. These are shared recorded facts, but they are not the same question as whether a
prescribed session was completed or what Today recommends.

ADR-0014 assigns screen presentation to Presentation modules. ADR-0035 assigns shared source reading and shared
training answers to `TrainingServices`. Neither currently defines a common recorded-day result for compact history
and week displays.

## Decision

1. Define a shared recorded-day contract in `TrainingServices`. Its input is the existing resolved records for a
   requested interval: completed `StrengthSession` values, existing matched `RecordedStrengthActivity` values,
   deduplicated `RunActivity` values, and `CardioActivity` values. Include the user's `Calendar` and an explicit
   `through` time. The service groups by `CalendarDay` in that calendar and excludes records that start after
   `through`; it does not invent a timezone or change source matching.
2. Reuse record identity and sport types: session UUID, recording ID, and each activity's source plus source ID
   identify detail rows; `RecordedSport` identifies the compact discipline. If two source records are already
   resolved as one matched strength activity, the contract receives that resolved activity once. It does not
   merge or deduplicate source records itself. Multiple distinct records of one sport remain distinct in detail.
3. Expose a per-day value, tentatively `RecordedDay`, with stable `CalendarDay` identity, ordered detail references
   or counts by kind, and `recordedSports` as an ordered distinct list using `RecordedSport.allCases`. A day is
   trained when it has at least one completed strength session, strength recording, run, or cardio activity.
   Steps and a planned or logged rest entry do not make a recorded training day. Keep records available for detail;
   a compact marker collapses repeated instances of the same sport.
4. `TrainingServices` owns loading/resolution for consumers that currently duplicate shared source-reading rules
   and owns construction of `RecordedDay`. `HistoryPresentation.HistoryCalendarModel` projects those facts into
   `CalendarDayCell.recordedSports` and `CalendarDayDetail`, retaining every detail record. `TodayPresentation`
   projects the same day facts into `TodayWeek.DayCell.recordedSports` and its trained-day summary. `WeekProgress`
   remains the owner of planned/completed session accounting and plan-state precedence. Presentation owns labels,
   formatting and screen-specific filtering.
5. Keep recorded facts separate from coaching `DayTraining`, recommendation eligibility and prescribed work.
   A ride can make the day recorded and trained without setting `DayTraining.hasRun`, satisfying a planned run,
   changing recommendation eligibility, or replacing what the plan prescribed. A planned run remains outstanding.
6. Preserve intentional differences in screen projections. A History sport filter may hide nonmatching detail rows,
   and the compact week marker may show only one marker per sport; neither may remove or collapse the underlying
   activity records from the selected-day detail or source record collection.

| Recorded input for one calendar day | Detail records | Ordered compact sports | Trained days | Plan/coaching effect |
| --- | --- | --- | ---: | --- |
| Two indoor rides | Both rides | Cycling once | 1 | No run completion or coaching run fact |
| A run and a swim | Both activities | Running, swimming | 1 | Run can satisfy a matching run assignment under existing matching rules; swim does not |
| Steps only | No training record | None | 0 | None |
| Planned rest or logged rest only | No training record | None | 0 | Rest remains a plan/rest fact |
| Ride on a planned run day | Ride | Cycling | 1 | Planned run remains outstanding |

To add a sport, add its domain kind and `RecordedSport` mapping, then update the shared recorded-day projection and
the display name. Cover one and multiple same-sport records, mixed sports, calendar boundaries, future records,
steps-only, rest-only, and a nonmatching activity on a planned day in `TrainingServices` tests. Cover each consumer's
projection in History and Today presentation tests. Keep #862's activity-source matching and its design unchanged.

## Consequences

History and Today can share the same recorded activity and trained-day facts while retaining their own layouts and
filters. The shared type must not become a second source of truth for plan completion or coaching eligibility.
Source failures and matching remain governed by their existing readers and matching decisions.
