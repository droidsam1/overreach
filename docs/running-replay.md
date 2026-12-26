# Running progression and week changes

[Running audit #856](https://github.com/droidsam1/overreach/issues/856) ·
[Review protocol](coaching-evals.md#recommendation-quality-reviews) ·
[Evidence register](evidence.md) · [Week planning #506](https://github.com/droidsam1/overreach/issues/506)

**Keep the distinction between completed distance and known continuous running.** A 2 km recording
without splits leaves the running blocks at 500 m. With three continuous, pain-free runs ending at
2 km the next example reaches 2.2 km. The main explanation gap is the difference between a missing
symptom report and an explicit report of zero pain.

## Replay contract

Overreach baseline 5eab1285e5a80bc0a7a92e6ac04de732f02dffb3. Synthetic dates are local calendar days in UTC.
Today uses 21 September 2026 at 14:13:20, progression uses 20 November 2026 at noon and week review
uses Wednesday 9 December 2026. Offsets below are days from the respective decision. Only recorded
runs count as completed. A scheduled day is a candidate slot unless marked unavailable or protected.
Additional availability, unrecorded training, terrain, pace changes, symptoms and tolerance are unknown
unless supplied. None of the cases measures subsequent adherence or performance.

[Today](../Packages/OverreachCore/Tests/TodayPresentationTests/TodayWeekTests.swift) and
[leg spacing](../Packages/OverreachCore/Tests/TodayPresentationTests/TodayHybridCoordinationTests.swift)
exercise the model and its displayed option. [Progression](../Packages/OverreachCore/Tests/AnalyticsTests/RunWalkProgressionTests.swift)
and [week review](../Packages/OverreachCore/Tests/AnalyticsTests/WeekReplanTests.swift) check decisions before
presentation. Today gates the distance example on the pain-free goal and a successful run read.
It can replace an optional easy example. A dated replacement keeps its duration. Week changes require
confirmation. Runner explanations below paraphrase the decision or identify missing feedback.

**P** means the observed output meets the stated check, **F** marks a visible gap and **U** means
the input or comparison is unavailable. Each row checks the stated decision only. For single-session
cases the athlete has one slot today, with no second session available. Weekly frequency beyond that
slot is unknown. The progression tests have no calendar placement or readiness input. All progression
runs are easy examples with walking breaks as listed, without a speed target. The continuous fixtures
use 400 seconds/km. Pain ratings are during/after on a 0–10 scale. The distances, including the 10%
session ceiling, are product choices informed by [observational evidence and heuristics](evidence.md#run-walk-progression--heuristic).
For the 5 km rows, both `aimsForPainFree` and `requiresContinuousRunning` are true. The sparse Today test
also clears the continuity requirement as a control and shows the same short blocks.

| Case and fixture | Completed dose, goal and constraints | Observed action against dose and slots | Reason to give the runner and verdict |
| --- | --- | --- | --- |
| Sparse history · Today, aPainFreeGoalShowsTheRunWalkExampleInOneLine | Pain-free continuous 5 km. One 2 km recording in 15 min at −2, no splits or report, 5 h sleep. | Optional today, 3 × 500 m easy with two 250 m walks, 2 km total. Explicit rest today suppresses guidance. | P for continuity and rest. The watch cannot establish a longer continuous stretch. F for clarity if the progress explanation suggests a longer stretch. |
| Known continuity · aContinuousRunKeepsTheNextOneWithinTenPercentOfTheLongest | Same goal, 1, 1.5 and 2 km at −7, −4 and −1, continuous and explicitly pain-free. | One 2.2 km continuous example, +200 m vs the longest, within the goal. | P. The last three runs support a small increase. The 10% ceiling is a coaching estimate. |
| Gap · aThreeWeekGapHoldsInsteadOfProgressing | Same goal, one continuous pain-free 2 km at −21. | Repeat 2 km, no extra session. | P. The gap exceeds 14 days while the run still falls inside the 30-day history. |
| Discomfort · painAfterTheLastRunRepeatsThePainFreeSession and twoHoldsInARowStepBack | Same goal, 2 km with 0/0, then 2.5 km with 2/2 still present next morning, then 2.5 km with 7/8 settled. Days −7, −4, −1. Separate single-report control uses yes/no at −4 and −1. | Single adverse report after 2.5 km repeats 2 km. Two consecutive holds give 1.75 km, 250 m below the earlier tolerated distance. | P. Explain which responses stopped progression. U for symptom cause and future tolerance. |
| Ordinary 10 km · anOrdinaryDistanceGoalAfterALongRunUsesRecentMinutes | 7, 7, 10 km in 42, 42, 60 min at −7, −5, −2. Green, 8 h sleep. Mon/Wed/Sat available, Monday open. Long run rated 0/0 during and after. | Optional Monday 30 min conversational, 12 min below the median and half the longest duration. No distance or weekly schedule. | P. Today cites three runs. The 30 min ceiling limits the example. U for the rest of the week and next-morning status. See generated plan below. |
| Heavy legs · aSpacedQualityRunAfterHeavyLegsSaysSoAndOffersTheEasyRunAndTheMove | 5 km goal, 5 h sleep. 6 km in 40 min at −2, eight squat sets of five at RPE 8 yesterday. Today’s 40 min tempo explicitly avoids that pairing. | Replace with 15 min conversational today (−25 min) or review a move, one run. | P. The message names yesterday’s lift and the spacing request. U for personal availability on the offered date. Removing the request removes that explanation. U for the control duration and move date, which the control does not check. |
| Missed week · aMissedWeekWithOnlyRaceDayAvailableKeepsTheRaceAlone | Last 60 min / 10.2 km at −10. Missed easy 30, intervals 45 and long 100 min at −7, −5, −3. Wed–Sat blocked, Sunday primary 10 km. | No proposal. One race remains, no catch-up minutes. The oldest easy run is outside the six-day lookback. | P for fit. F for explanation at the proposal boundary. With no edit the caller receives no reason for skipping the missed work. |
| Race week control · reopen Wednesday in the missed week | Identical misses and recorded 60 min / 10.2 km. Wed and Sun available. | Move 45 min intervals to Wed, skip 100 min long because race is near, keep Sun 10 km. Two sessions, Fri/Sat protected. | P for placement. U for whether the athlete can tolerate intervals after a ten-day gap. The planner considers the recording when checking conflicts. It does not scale the moved dose to the gap. |
| Move · aMissedKeyIntervalSessionMovesAndTakesAnEasyRunsDay | Missed Tue 45 min intervals, Thu easy 30, Sat long 90. No completions supplied. | Postpone easy, move intervals to Thu, retain Sat. Two remaining runs, 135 vs 120 future minutes. | P for preserving the key session without doubling. U for dose relative to actual history. Explain the extra 15 min on Thursday. |
| Ease · lowReadinessEasesARunThatIsNotKey | Strength first, red then two amber days, 45 min tempo Thu. No recorded dose. | One easy 30 min Thu, same slot, −15 min. | P. Three low days reduce supporting work. U for the runner’s usual easy duration. |

## Comparison sources and boundaries

| Version and permission | Population and supported comparison |
| --- | --- |
| [Run Coach engine 0.3.0 at 48f9fb324cc220968f46809f82461e642b28df7b](https://github.com/keenanzucker/run-coach/tree/48f9fb324cc220968f46809f82461e642b28df7b), [MIT](https://github.com/keenanzucker/run-coach/blob/48f9fb324cc220968f46809f82461e642b28df7b/LICENSE) | Deterministic plan generation for runners preparing for a target event. Synthetic intermediate 10 km runner here. Compare scheduling and planned dose for the ordinary case only. |
| Knopp et al., [supplement v1](https://doi.org/10.6084/m9.figshare.26715070.v1), [article](https://doi.org/10.1186/s40798-024-00717-5), [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/) | 92 published sub-elite marathon schedules. Derived medians below describe prescribed training. No completed workouts, individual availability, symptoms or finish times. |
| Haugen et al., [Sports Medicine – Open 8, 46 (2022), published article](https://doi.org/10.1186/s40798-022-00438-7), [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/) | Review of world-class distance runners and coaching practice. Compare the purpose of easy work and competition preparation qualitatively. Elite training volume and frequency do not establish a recreational dose. |

**Generated 10 km week.** Run Coach assumes the same 24 km baseline and 10 km longest run. Its extra
inputs are a Sunday 15 November race, steady build, three available days, Saturday long run and assumed
easy pace 6 min/km. Today has no dated race or weekly availability input in this fixture. On 21, 23 and
26 September the engine gives 5.96 km easy, 6.50 km easy and 10 km long. All three fit, total 22.46 km
(1.54 km below baseline), longest unchanged. At the assumed pace Monday would take about 36 min
against Today’s 30. Both start easy. Weekly volume parity is unavailable because Today offers one run.
The engine cannot replay the same daily readiness decision, reported discomfort, missing continuity,
missed-session review or recorded leg load. Those comparisons are U.

**Marathon structure.** The workbook contains 1,651 plan-weeks including earlier weeks. Select by
printed week index, one observation per plan in each row below. These medians describe separate
columns. The final row uses the recorded fields without adding race distance.

| Week index | Plans | Median weekly km | Median long run km | Median rest days |
| --- | ---: | ---: | ---: | ---: |
| 11 | 92 | 57.90 | 22.45 | 2 |
| 2 | 92 | 60.38 | 24.065 | 2 |
| 1 | 92 | 46.30 | 16 | 2 |
| 0 | 92 | 18.795 | 7 | 2 |

The decline in planned distance near the marathon illustrates taper structure. A schedule with two
rest days leaves five potential training days, with unknown placement and doubles. None of these fixtures
targets a marathon, so every individual dataset comparison is U. Haugen et al. describe mostly
low-intensity running by distance and a taper beginning 7–10 days before the main event. The question
for Wednesday is whether moving a hard session adds unfamiliar work during that period. The review
cannot settle that choice for this runner. The app supplies race spacing without a completed intensity
history in the open control.
The [dataset audit #706](https://github.com/droidsam1/overreach/issues/706) concerns timed finishers.
No athlete percentiles or expected outcomes follow from these schedules.

## Decisions for the findings review

- Retain the easy alternative after heavy legs when the plan explicitly requests spacing. The matched
  control and the displayed reason agree. The 15 min choice is a heuristic. See [easy running](evidence.md#easy-run-example--heuristic).
- Check missing reports separately from explicit zeroes. [Progression](../Packages/OverreachCore/Sources/Analytics/RunWalkProgression.swift)
  excludes adverse reports when choosing the reference stretch. With unknown continuity and no report
  the advice can repeat short stretches while the [explanation](../Packages/OverreachCore/Sources/Presentation/TodayPresentation/RunningOption.swift)
  says it adds a step. A candidate message is “Your recording covers 2 km. We lack continuous running
  time and a pain check, so the example keeps the running stretches short.” Check distance and wording
  together with the same recording and an explicit continuity answer.
- Check whether a constrained week should explain skipped sessions even when no edit is possible.
  [#506](https://github.com/droidsam1/overreach/issues/506) already supplies the planner. Compare the two
  race fixtures before changing its proposal semantics. The open-week control also exposes a missing
  history question when moving intensity after time off. A candidate explanation for the blocked case
  is “The race is your only available slot. Leave the missed runs out this week.”

## Reproduce

From the repository root at this report’s commit, use Swift 6 on Linux or macOS with UTC and English.
The tests above are the fixtures. Search for the method names in the linked files. On Windows use
`./scripts/test-core.ps1 --filter` with the same expression. The Python comparison uses a separate
checkout and the published workbook. It reads only local files after setup.

```sh
TZ=UTC swift test --package-path Packages/OverreachCore \
  --filter 'RunWalkProgressionTests|WeekReplanTests|EasyRunAdvisorTests|TodayWeekTests|TodayHybridCoordinationTests'

python3 -m venv .venv
. .venv/bin/activate
python -m pip install openpyxl==3.1.5 PyYAML==6.0.2
git clone https://github.com/keenanzucker/run-coach.git /tmp/run-coach-856
git -C /tmp/run-coach-856 checkout --detach 48f9fb324cc220968f46809f82461e642b28df7b
curl -fL https://ndownloader.figshare.com/files/48558121 -o /tmp/plans-856.xlsx
PYTHONPATH=/tmp/run-coach-856/plugins/run-coach/engine \
  python scripts/replay-running-comparators.py /tmp/plans-856.xlsx
```
