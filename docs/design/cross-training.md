# Cycling and swimming in recommendations

Design for #862, decided in [ADR-0075](../adr/0075-cross-training-context.md). Evidence and limits:
[`cross-training-carryover`](../evidence.md#cross-training-carryover--heuristic). Not implemented yet.

## Inputs

| Input | Use | When missing |
| --- | --- | --- |
| Sport (outdoor cycling, indoor cycling, swimming) | Which rules apply | — |
| Garmin type: handcycling or e-bike | Leg rules (below) | Treated as ordinary cycling |
| Start and duration | Day, gap, long ride, weekly load | An activity without a duration is not imported |
| Garmin aerobic and anaerobic training effect | Demanding or not | Fall back to heart rate |
| Average heart rate and the profile's heart-rate reserve | Demanding or not; weekly effort | Effort unknown |

Training effect and the handcycling and e-bike marks are new optional fields on `CardioActivity`, additive under
ADR-0018. Garmin's self-reported effort is not parsed today, so it is not an input. Garmin's training load and
Body Battery are not inputs, for the reasons in ADR-0056. Distance, pace and power are not used: they do not compare
across terrain, pool and trainer. There is no session RPE for these sports yet.

Heart rate reserve is resolved as in ADR-0056. Cycling and swimming maxima are usually below the running maximum, so
the share of reserve under-reads effort. No sport offset is applied, because none is validated for one person.

Heart rate is usable when the reserve resolves and the average is above resting and at most the maximum; otherwise it
counts as missing. A usable value can still be wrong, more so from a wrist sensor in water or on handlebars. The app
cannot detect that, so every note based on heart rate says "based on average heart rate".

## Levels

Each activity is one of:

- **Demanding:** anaerobic training effect ≥ 2.0 or aerobic ≥ 4.0; or average heart rate ≥ 70 % of reserve for at
  least 20 min; or, for cycling only and not on an e-bike, 120 min or longer.
- **Not demanding:** not demanding by the line above, and training effect or heart rate was read.
- **Unknown:** shorter than a long ride, with neither training effect nor usable heart rate.

The training-effect values are those of `RunCarryover`. All thresholds are configurable heuristics. An indoor or
spinning label alone never makes a ride demanding. Activities are judged one by one: two 60 min commutes are not one
long ride. Weekly load still adds both.

## Leg caution (rides)

Only recorded rides count; there are no planned rides. Handcycling never counts. Windows are calendar days, as in
ADR-0060. The day-before window is a precaution: the trials above mostly show strength back within a day.

Version 1 applies this to Today's advice only. Plan import placement, rotation projection, week replanning and the AI
plan evaluator do not read rides.

| Candidate session | Demanding ride earlier the same day | Demanding ride the day before |
| --- | --- | --- |
| Heavy leg strength | Caution | Caution |
| Moderate leg strength | Caution | Compatible |
| Quality run (intervals, tempo, threshold, long, race) | Caution | Caution |
| Easy run, upper-body strength | Compatible | Compatible |

- A ride two or more days before changes nothing. There is no decay curve.
- The under-3 h short-gap rule of ADR-0060 does not apply to rides. A ride recorded after a session was done adds no
  note to that session.
- Rides do not add up into a conflict. The worst verdict from all sessions wins and every reason is listed.
- A ride is not a heavy leg session, so it never affects the 48 h spacing of lifts or the soreness notes.
- An unknown ride changes no verdict. Today says its effort is unknown when the table could have applied.

## What Today says

| Caution on | Action |
| --- | --- |
| Heavy leg strength | Keep the session; hold lower-body targets at the last load, decide after the warm-up |
| Moderate leg strength | Keep the session; name the ride |
| Quality run | Keep the plan; offer an easy run as the athlete's choice |

Every note names the ride, its day, its duration and why it counted (long, training effect or heart rate). Plan,
rotation order and the calendar do not change. A held target shows no load or rep increase for that day, with the ride
as the reason; upper-body targets progress as usual. Pain, soreness and readiness rules keep priority. The notes ship
with the evidence disclaimer.

## Swimming

A swim never produces a caution. We assume swimming mainly loads the upper body, and no trial found here tests a
demanding swim before a quality run. A demanding swim on the same or previous day is named next to a quality run: "You swam hard yesterday.
The effect on this run is unknown."

## Weekly load

Rides and swims join the combined ratio of ADR-0056, with their own last week and usual week in Trends.

- Effort is ten times the share of heart-rate reserve, bounded 1–10, times minutes.
- A session without heart rate takes the median measured effort of that sport over 28 days, marked estimated.
- If a sport has no typical effort, or under half of a window's sessions are measured, **leave that sport out of
  both windows** and say "Swimming not counted: not enough effort data". The other sports are still compared. This
  differs from ADR-0056 on purpose: swims often lack heart rate, and adding them must not remove a comparison a
  runner or lifter already has.
- If cardio history cannot be read, the comparison is withheld with that reason, as for runs.

Running distance, running-plan completion, run progression and strength history never include rides or swims.

## Acceptance cases

Defaults above; "heavy legs" as in ADR-0060.

| # | Given | Then |
| --- | --- | --- |
| 1 | 45 min ride yesterday at 50 % reserve, heavy legs today | Compatible, no note; ride counts in weekly load |
| 2 | 45 min spinning yesterday, anaerobic effect 3.0, quality run today | Caution; easy run offered |
| 3 | The same class with no training effect, average 62 % reserve | Not demanding; no note. Known limit: intervals are under-read |
| 4 | 180 min ride yesterday without heart rate, heavy legs today | Caution (long); hold loads. Weekly effort estimated or sport left out |
| 5 | Demanding ride this morning, moderate legs this evening | Caution naming the ride |
| 6 | Demanding swim yesterday, quality run today | Compatible; the fact is shown; counts in weekly load |
| 7 | 50 min ride yesterday, no training effect or heart rate, heavy legs today | Compatible; "effort unknown" shown |
| 8 | Two swims without heart rate and no measured swim in 28 days | Swimming named as not counted; the ratio equals the one without swims |
| 9 | Demanding ride two days ago | No note |
| 10 | Demanding ride yesterday, easy run today | Compatible |
| 11 | Any ride or swim | Running distance, plan completion and strength history unchanged |
| 12 | Demanding ride yesterday, squat due for a load increase, heavy legs today | Squat held at the last load with the reason; bench progresses |
| 13 | 150 min e-bike ride yesterday, no training effect or heart rate | Unknown; no caution |
| 14 | Demanding handcycling yesterday, heavy legs today | No note; counts in weekly load |

## Implementation tasks, after the ADR is accepted

1. Keep Garmin training effect and type marks on `CardioActivity` (cache, backup and its format version); refetch
   cached rides once, as `refreshedRunPerformanceMetadata` does for runs.
2. Assess ride and swim demand in `Analytics`, with cases 1–3, 7.
3. Add rides to `ConcurrentFatigue` and Today's notes, with cases 4–6, 9–11.
4. Add rides and swims to the weekly load and Trends, with case 8.
