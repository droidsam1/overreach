# Running fitness without a race

Plan for the rest of issue #508. Nothing here is built. Evidence: `running-critical-speed`,
`running-training-best-efforts` and `running-heart-rate-pace` in the [evidence register](../evidence.md#running-intensities-and-plan-checks).
Builds on [ADR-0059](../adr/0059-race-based-running-intensities.md), which gives paces only from a race.

## What the evidence allows

- **Critical speed (CS) from training best efforts: yes, as "at least".** Efforts of 3–30 minutes can be fitted, CS
  predicted marathon time within about 8% in a large training data set, and CS is robust where D′ is not. But a
  training effort is a lower bound (we cannot know the runner was at the limit) and watch speed is noisy.
- **Heart rate and pace: a trend, never a pace.** Watch VO₂max error is 6–13% and heart-rate-derived thresholds
  overshoot the lactate one. Heat, hills and fatigue move the ratio without a change in fitness.
- **No source** from Magness, Pfitzinger or Canova prescribes either method, and no study validates the 5%
  decoupling line.

## Rules for every estimate

1. A race in the last 84 days wins; the estimates below only apply without one.
2. A training estimate is a range with a floor and carries the label "at least" in every language.
3. It never marks a goal "far beyond" (only a race can); it can only show the goal as within what the runner already
   ran.
4. Suggestions only (ADR-0013); no automatic plan change.
5. No heart-rate zones, no VO₂max, no D′.

## Slices

Each slice is one PR, pure Swift first so it tests on Linux.

1. **Best efforts curve** (`Analytics`, new `RunningBestEfforts`). From the runs' samples or laps, the fastest pace
   over fixed distances (400 m to 10 km) and times (3, 5, 8, 12, 20, 30 min) in the last 42 days. Pace is distance
   over time of a window, not instantaneous speed. Skip windows with pauses, net descent over 10 m/km, or implausible
   pace (existing limits). Needs the run-sample access `RunSegmentation` already has; check its data shape first.
2. **Critical speed** (`Analytics`, new `CriticalSpeed`). Linear fit of distance on time for at least two efforts of
   3–30 min whose durations differ by a factor of 2 or more, best-effort curve points only. Reject a fit with a
   negative or implausible intercept. Output: CS with a range of ±3% on the slow side only ("at least"). Easy ceiling
   at 82% of CS speed (T1; Hunter 2024), compared against our 1.2–1.35 × threshold easy range in a test. Threshold
   pace derived as CS-pace plus a documented offset: decide in the ADR, since CS is a 30–40 minute pace, not the
   one-hour pace our threshold uses.
3. **Assessment** (`TrainingServices`). `RunningIntensityAssessment` returns the training-based estimate when there is
   no race, with `source: .training`. Realism check capped at "within current" (rule 3).
4. **Presentation and strings** (`RunningIntensityNotice`). Basis line "Estimated from your best recent efforts; at
   least this fast", plus a caveat that a hard race gives better paces. en/es/gl via `add-strings.py`.
5. **Heart-rate pace trend** (`Analytics`, new `RunningEfficiencyTrend`). Pace at the run's average heart rate for
   easy linked runs of similar length (±25%), grade (net climb under 10 m/km) and without a recorded temperature
   difference if known. Show only with at least 4 comparable runs over 4 weeks, as a direction ("same pace at lower
   heart rate"), with the heat/hills/fatigue caveat. Optionally aerobic decoupling on steady runs of 60 minutes or
   more, labelled a convention. No effect on paces.
6. **Drift detection** (`TrainingServices`). Extend `easyRunsTooFast` with the other direction: planned threshold or
   interval runs executed more than 5% slower than their prescribed pace in 3 of the last 4 sessions suggests
   rechecking the estimate. Suggestion only.
7. **UI check** (`FeaturePlan`). Previews, Dynamic Type and VoiceOver for the new lines (still owed from #508).

## Tests

- Synthetic efforts from a known CS and D′ recover CS within 2%; noise at 5% recovers within the stated range.
- Efforts shorter than 3 minutes, longer than 30 minutes, or with similar durations give no estimate.
- A cross-check against the Hunter 82% easy ceiling and the existing VDOT-based table.
- Anonymised `.fit` recordings from `run-walk-recordings` for realistic GPS noise.
- Heart-rate trend: heat-free fixtures, too few runs gives nothing, a mix of hilly and flat runs is rejected.

## Open decisions for the owner

1. Show training-derived paces at all when there is no race, or keep "log a race or time trial" as the only route?
   Recommendation: show them as "at least", because the alternative leaves non-racers with the talk test only.
2. Offer an in-app 12-minute time trial (a field test) as the clean source of a maximal effort. It is the strongest
   evidence route and removes most of rule 2's uncertainty, but adds a flow.
3. Heart-rate trend surface: Plan card only, or also Trends?
4. Ask for ADR-0060 once 1 and 2 are decided; it records the threshold offset from CS.

## Not planned

Critical power (needs a power meter), D′ balance, VO₂max, heart-rate zones, lactate-threshold from the heart-rate
curve, the Norwegian double-threshold method.
