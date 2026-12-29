# Coaching decisions after the fixes

Recheck of [the original 48 decisions](coaching-findings.md), pinned to
`a07bc4ed7db86bc0f0a90cbdfecfd1efdde87b8e`. The claim commit changes no production code.
The original table and its editorial scores remain unchanged. The observations below
summarize the current checks. They do not measure athlete outcomes or efficacy.

## Method and coverage

The old column retains feasibility, goal/data, evidence, clarity and uncertainty
in that order. P means pass, F means fail and U means unavailable. The new column
records the observed decision and remaining limits. A passing test covers its
assertions, not every rubric dimension. Full new five-dimension ratings and a
comparable aggregate are unavailable without an independent review of every
explanation and source. No missing observation receives credit.

- S — [Strength replay](../Packages/OverreachCore/Tests/AnalyticsTests/StrengthReplayTests.swift)
  calls progression and next-set rules directly. [Workout variants](../Packages/OverreachCore/Tests/WorkoutPresentationTests/RoutineVariantTests.swift)
  cover the selection handoff. The comparator arithmetic and actual rest remain unobserved.
- V — [Live stall volume](../Packages/OverreachCore/Tests/TrainingServicesTests/LiveStallVolumeTests.swift)
  and [Plan rows](../Packages/OverreachCore/Tests/PlanPresentationTests/LiftsToUnblockRowTests.swift)
  cover usable volume and missing coverage. The set-count cutoff remains a heuristic.
- W — [Run/walk progression](../Packages/OverreachCore/Tests/AnalyticsTests/RunWalkProgressionTests.swift)
  and [Today](../Packages/OverreachCore/Tests/TodayPresentationTests/TodayWeekTests.swift)
  cover continuity and its explanation. Rule-only checks bypass the real screen.
- H — [Hybrid coordination](../Packages/OverreachCore/Tests/TodayPresentationTests/TodayHybridCoordinationTests.swift)
  checks the Today option. A proposed move still requires confirmation.
- P — [Week rules](../Packages/OverreachCore/Tests/AnalyticsTests/WeekReplanTests.swift)
  and [Plan review](../Packages/OverreachCore/Tests/PlanPresentationTests/PlanWeekReplanTests.swift)
  check the review and explicit choice. Calendar space cannot establish tolerance.
- D — [Recovery replay](../Packages/OverreachCore/Tests/TodayPresentationTests/RecoveryReplayTests.swift)
  loads Today and checks workout targets and reasons. The light choice also reaches
  the saved draft. This exercises presentation models and intents, not a rendered
  iPhone screen. Comprehension, actual effort and subsequent symptoms are unavailable.

## Per-case comparison

| Case | Old | Current observation | Tests |
| --- | --- | --- | --- |
| S.E | PPPPU | Two easier sets still offer 102.5 × 6; next visit 102.5 × 6. | S |
| S.H | PPPPU | Same live offer; next visit adds one rep at 100 kg. | S |
| S.T | PPFFU | Hard completed reps trigger a rest cue; next visit holds for high effort. | S |
| S.M | PPPPU | Five of six at RPE 10 offers 90 kg now; next visit repeats 100 kg. | S |
| S.U | PPPPP | Missing effort holds 100 kg and requests reserve data. | S |
| S.R | PPPPP | Reduced entry cannot increase load; the last full session supplies the next target. | S |
| S.P | FPPPU | Repeated misses reset after the third exposure; Plan asks whether smaller increments are available. | S V |
| S.A | PPFFU | At 10 curl reps, offer 20 × 11 and add a rep next visit. | S |
| S.C | PPPPU | At 12 curl reps, the 5 kg jump fails demand check; hold 20 × 12. | S |
| R.Sparse | PPFFF | Unsplit 2 km stays 3 × 500 m with 250 m walks; Today explains missing continuity. | W |
| R.Known | PPPUP | Verified continuous history permits 2.2 km; Today names the growing stretch. | W |
| R.Gap | PPPUP | A three-week gap holds the 2 km stretch. | W |
| R.Discomfort | PPPUP | Pain reports constrain progression; the more severe unresolved report reduces the example. | W |
| R.Ordinary | PPPPU | Today offers a short easy example within the recorded context. | H |
| R.Heavy | PPPPU | Spacing request changes the option; the reason names the reported legs and calendar. | H |
| R.Missed | PPPFU | No suitable day leaves the race alone; the review explains the missed work. | P |
| R.Race | PFPUF | A reopened slot can move intervals. Unknown effort and extra minutes require an explicit easier choice. | P |
| R.Move | PPPUU | The move review shows displaced work and dose; applying remains explicit. | P |
| R.Ease | PPPUU | Low readiness eases supporting work in place; usual easy duration remains unknown. | P |
| L.usual | PPPPU | Normal inputs start A at RPE 9. | D |
| D.usual | PPFPF | Normal inputs retain the 15-minute easy option and name tomorrow's session. | D |
| L.single | PPPPP | One low HRV value retains A at RPE 9. | D |
| D.single | PPFPF | One low HRV value retains the short easy option. | D |
| L.sustained | PFPFU | Amber offers a light lift choice. The saved-draft check uses short sleep, not this case. | D |
| D.sustained | PPFFF | The short easy option names tomorrow's session and the low HRV week. | D |
| L.pulse | PPPFU | Rest replaces A; the first reason includes the 9 bpm pulse rise and low HRV week. | D |
| D.pulse | PPPFU | Rest removes the run offer; the first reason includes the pulse rise and low HRV week. | D |
| L.short | PFPFU | The light choice reaches the saved draft at RPE 6; the original remains RPE 9. | D |
| D.short | PPFFF | The short easy option names tomorrow's session; the first reason names five hours of sleep. | D |
| L.both | PPPFU | Rest replaces A; the first reason includes short sleep and the low HRV week. | D |
| D.both | PPPFU | Rest removes the run offer; the first reason includes short sleep and the low HRV week. | D |
| L.tired | PFPFU | Low energy is named and a light lift choice is offered; this case does not test the saved draft. | D |
| D.tired | PPPFP | The run example is withheld and the option explains the 1/5 energy condition. | D |
| L.gap | PPPFF | The first reason names the two comparable readings and the coverage requirement. | D |
| D.gap | PPFFF | The first reason names the coverage gap; the calendar still limits the easy option. | D |
| L.mixed | PPPFF | The first reason names insufficient comparable SDNN coverage. | D |
| D.mixed | PPFFF | The first reason names insufficient SDNN coverage; the easy option names tomorrow's session. | D |
| L.missing | PPPPP | Unknown readiness prompts connection of health data. | D |
| D.missing | PPPPP | Unknown readiness prompts connection of health data; no run example. | D |
| L.heavy | PPPPP | The lift retains the RPE 8 cap and blocks an easy-set increase. | D |
| D.heavy | PFFFF | The run reason names reported heavy legs and tomorrow's session without claiming freshness. | D |
| L.sick | PPPPP | Rest replaces A and retains symptom guidance. | D |
| D.sick | PPPPP | Rest suppresses the run offer and retains symptom guidance. | D |
| L.warning | PPPPP | Warning takes priority, with the advice disclaimer and urgency detail. | D |
| D.warning | PPPPP | Warning suppresses the run offer and retains the advice disclaimer and urgency detail. | D |
| Set.5 | PPPPU | Two easy sets can propose an increase only without a cap. | D |
| Set.9 | PPPUU | Two sets at RPE 9 hold the target; no explanation was observed for silence. | D |
| Set.10 | PPPPU | RPE 10 can reduce the next set; the active target remains the reference. | D |

## Reproduction and limits

From the repository root, run the following filters with
`swift test --package-path Packages/OverreachCore --filter`. On Windows use
`scripts/test-core.ps1 --filter` with the same filter. These runs passed at the
pinned revision in the Swift 6.0 Linux container.

```text
TodayPresentationTests
StrengthReplayTests|RecoveryReplayTests|WorkoutPresentationTests|PlanPresentationTests|RunningPlan|RunWeek|RunningGoal|Stall
RunWalkProgressionTests|WeekReplanTests|TodayWeekTests|TodayHybridCoordinationTests|aReducedDayStillIdentifiesReductionsAndOffersNoIncrease|LiveStallVolumeTests|LiftsToUnblockRowTests|TrainingFocusTests|MuscleBalanceAuditTests|RoutineVariantTests
```
 The [original audit](../scripts/check-coaching-findings.py) recounts the
frozen scores with `python3 scripts/check-coaching-findings.py`.

## Added cases outside the 48

[LiveStallVolumeTests](../Packages/OverreachCore/Tests/TrainingServicesTests/LiveStallVolumeTests.swift)
checks 8, 10, 20 and 21 known weekly sets, unknown coverage and an accepted reduced
week. Volume changes are withheld when coverage is unknown or reduced work
precludes an increase. [RecoveryReplayTests](../Packages/OverreachCore/Tests/TodayPresentationTests/RecoveryReplayTests.swift)
checks accepted light versus original, stricter caps and symptoms. The [focus
tests](../Packages/OverreachCore/Tests/AnalyticsTests/TrainingFocusTests.swift)
cover the 3/4-set review boundary and intentional maintenance and specialization.
These checks do not add votes to the original 48. Real screen rendering,
participant understanding, equipment availability beyond the configured grid,
subsequent adherence and physiological response remain unmeasured.
