# Circadian timing: sleep and training clock times

Why and how Overreach looks at *when* the athlete sleeps and trains. Decision: [ADR-0045](../adr/0045-circadian-timing-insights.md).
Evidence entries: [Circadian timing](../evidence.md#circadian-timing). Reviewed 2026-11-25.

## The idea

Zeitgebers ("time givers") are cues that keep the body's clocks aligned: light (dominant), sleep and wake times, meals
and exercise. The question was whether Overreach should help the athlete keep these steady, and whether the time of
day of training matters for recovery.

## What the evidence supports

| Claim | Verdict | Evidence key |
| --- | --- | --- |
| Regular sleep timing matters at least as much as duration for mortality | Supported, observational | `sleep-regularity` (limited) |
| Weekend-vs-weekday sleep shift ("social jetlag") harms health | Small associations only | `social-jetlag` (limited) |
| Hard evening exercise delays sleep | Only when it ends about 1 h before bed or later; ≥ 2 h before is neutral or helpful | `evening-exercise-sleep` (moderate) |
| Exercise shifts the body clock (morning earlier, late evening later) | Real but small, chronotype-dependent, conflicting for early evening | `exercise-circadian-phase` (moderate, no rule) |
| Training at the same time every day improves recovery | Not shown. A steady time goes with *more exercise* (observational) | `training-time-consistency` (limited) |
| One time of day gives better strength or size gains | No: no evidence for or against | `training-time-consistency` |
| The hour of exercise changes long-term disease risk (heart, diabetes) | Cohorts disagree (afternoon, evening or morning); small trials mixed; any time lowers risk | `exercise-timing-prevention` (limited, no rule) |
| Concentrating activity in 1–2 days is worse for health | No: still lower mortality and CVD risk than inactivity | `weekend-warrior` (limited) |
| Late main meal hampers weight loss | One programme study; meals are not measured | `meal-timing` (limited, no rule) |
| Morning light is the strongest human clock cue | Supported (AHA scientific statement); Overreach has no light data | advice only |

The initial intuition that hard exercise 4–5 h before bed delays sleep is **not** supported. Neither is the idea that
a constant training time is more important than the effect of exercise itself on health; the benefits of exercise do
not depend on the hour.

## Guidelines for the app

1. Describe, do not prescribe a time. Never rank morning against evening training.
2. Show insights only with ≥ 7 nights of sleep timing or ≥ 5 sessions; a regular schedule shows no warning.
3. One neutral sentence per insight with its evidence level; no diagnosis, no causal claim (observational data).
4. Warn about evening training only when hard sessions end within 60 min of the usual bedtime in ≥ 25 % of cases.
   The suggestion is to finish ≥ 2 h earlier or make that session easier.
5. Never change load, readiness or the plan from timing insights. Sleep *duration* keeps its own rule (`readiness-sleep`).
6. Treat free days (waking Sat/Sun) as a proxy for the work schedule and say so; shift workers will be misread.
7. Light and meal timing are not measured: they may appear as optional advice, never as a score.

## Health lens (2026-11-25 review)

Overreach is about health first, so a recommendation may rest on long-term prevention even when it changes nothing in
performance. A null result for strength or size therefore does not close the question. The review applied this test
to each timing claim; a prevention claim may drive an insight only when it passes all of these:

1. The direction agrees across independent designs, ideally including a randomised trial or a pooled analysis.
2. It is not explained by chronotype, shift work, job, season or reverse causation (these are what confound
   accelerometer cohorts of exercise timing).
3. The action it implies is cheap, safe and reversible for the athlete.

Result: only **sleep regularity** passes enough to show a neutral observation (large cohorts in two countries,
consistent direction, duration-independent for all-cause mortality, safe action). **Exercise hour for prevention** fails
(1) and (2): UK Biobank cohorts favour afternoon, evening or morning depending on the population, and trials in type 2
diabetes are small and mixed. So no preferred hour is recommended, and the app says that total moderate-to-vigorous
activity at any time is what the evidence supports. Revisit when a trial or pooled analysis agrees. **Weekend-warrior**
patterns still lower risk, so uneven weeks are never framed as a health fault. **Meal timing** has too little evidence
and is not measured.

Where it does change behaviour: the regularity insight is health advice, independent of training and of the load or
readiness rules, and is worded as prevention ("regular sleep and wake times go with lower long-term risk"), not as a
performance tip.

## What is built

`Analytics.CircadianTiming` (pure): circular mean and spread of bedtime, wake time, sleep midpoint and training start;
Sleep Regularity Index from consecutive nights; weekend midpoint shift; hard sessions ending within the buffer before
bed. Insights: `irregularSleep` (from the index, or the midpoint spread when nights have gaps), `socialJetlag`,
`variableTrainingTime`, `hardSessionsNearBed`. Thresholds (labelled heuristics) live in `CircadianTiming.Settings`:
regularity index below 70 (≥ 5 consecutive pairs) else 60 min midpoint spread, 60 min weekend shift, 2 h training
spread, 60 min buffer, 25 % share. A weekend-only shift raises `socialJetlag`, not `irregularSleep`.

`TrainingServices.SleepTrainingTiming.report` feeds it the last 28 days: nights from merged `DailyMetrics.sleepInterval`,
and logged sessions, deduplicated runs and watch strength recordings not matching a logged session. Hard = session
RPE ≥ 8, a race, or a hard training effect (the `RunCarryover` thresholds). Recovery & Progress shows it as
`TrendsPresentation.SleepTimingCard` in the Recovery detail: usual bedtime, wake and training start, then either a
neutral line or each observation with its evidence level. Hidden until ≥ 7 nights or ≥ 5 sessions.

## Replay historical data locally

Run the app's timing analysis on one consenting participant at a time:

```sh
swift run --package-path Packages/OverreachCore circadian-replay Europe/Madrid /path/to/backup.json
```

Use the participant's time zone. The replay reads sleep timing from the processed Garmin section and sessions
from the backup. To assess Apple Health sleep separately, append the path to a JSON array with one main sleep
interval per local wake date. Use ISO 8601 timestamps with a UTC offset or `Z`. These intervals replace the
Garmin nights for that run. For example:

```json
[{"start":"2026-11-08T23:15:00+01:00","end":"2026-11-09T07:15:00+01:00"}]
```

The CSV contains non-overlapping 28-day windows, newest first, anchored to the backup snapshot. The oldest
window can have partial coverage. Flags are 1 when triggered, 0 when assessed and clear, and blank when
coverage is insufficient. `midpoint_fallback` applies the fallback threshold independently so it can be compared
with the app's `irregular_sleep` decision when SRI is available. The analysis uses the same sleep and
training rules as Recovery & Progress. The CSV omits filenames and calendar dates. Keep input and output local.

For [#349](https://github.com/droidsam1/overreach/issues/349), count flags over *assessable* windows for each
rule and report missing coverage separately. On windows with SRI, inspect disagreements with the midpoint
threshold across both regular and irregular schedules, including weekend shifts. Compare results across
Garmin and Apple Health histories. For the bedtime buffer, use windows with timed sleep and at least three
hard sessions and inspect the near-bed count relative to all classified hard sessions. Review misleading
observations before changing thresholds. This replay measures rule behavior and coverage.

## Next improvement: show session effort coverage

In the Recovery detail card, show how many timed sessions in the 28-day window had enough information
to assess effort. Use a localized line such as “Effort data for 8 of 15 sessions.” Reuse the same set of
timed, deduplicated sessions for the coverage count and bedtime observation. Show the coverage line
when the card is visible and there is at least one timed session.

- Classify a logged lift using its session RPE. For a run or watch strength activity, use the training-effect
  fields the existing rule checks for that activity type. A confirmed race counts as hard.
- A value that meets a hard criterion establishes hard effort even when other fields are missing. To classify
  a session below the hard thresholds, require all effort fields the rule checks for that activity type.
  Treat absent or invalid measurements as unknown.
- Carry the assessed count alongside total timed sessions and hard sessions. Keep the existing minimum of
  three hard sessions, 60-minute buffer and 25% share. Show zero assessed sessions as missing effort
  coverage. If coverage is available but there are fewer than three hard sessions, explain that the bedtime
  pattern needs more hard sessions.
- Expose the same assessed count in the local replay CSV. Keep real histories out of committed fixtures.

Cover these cases with synthetic tests in TrainingServices and TrendsPresentation:

- All sessions lack effort data. The card reports zero assessed and the bedtime observation is unavailable.
- All sessions have known effort below the hard criteria. Coverage is complete and the hard count is zero.
- Mixed coverage includes a race without training effect, a run with only one non-hard training-effect value,
  and a logged lift with its mirrored watch recording. Check that the coverage and bedtime denominators
  count each session once and reflect the different eligibility rules.
- With measured sleep and enough hard sessions, the existing bedtime rule still triggers at the same share.

This improves interpretation of a single history. Threshold validation remains part of #349.

## Continue from here

- [#348](https://github.com/droidsam1/overreach/issues/348) — AI context export; call `SleepTrainingTiming.report`.
- [#349](https://github.com/droidsam1/overreach/issues/349) — Validate the thresholds on real histories.
