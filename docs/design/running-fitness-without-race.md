# Running fitness without a race

Follow-up plan for issue #508. The time trial marker shipped in #539. Evidence: `running-critical-speed`,
`running-training-best-efforts` and `running-heart-rate-pace` in the [evidence register](../evidence.md#running-intensities-and-plan-checks).
Builds on [ADR-0061](../adr/0061-race-based-running-intensities.md), which gives paces only from a race.

Plan and AI plan evaluation also compare the first planned week with the preceding seven days of recorded running
when the history supports it. [ADR-0063](../adr/0063-review-first-running-week.md)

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

0. **Time trial** (`Domain`, `Analytics`, `FeaturePlan`). An optional marker on a run activity, additive (ADR-0018),
   that makes `RunningIntensity.estimate` treat it like a race. Plan suggests a 12-minute test when there is no race.

1. **Best efforts curve** (`Analytics`, new `RunningBestEfforts`). From the runs' samples or laps, the fastest pace
   over fixed distances (400 m to 10 km) and times (3, 5, 8, 12, 20, 30 min) in the last 42 days. Pace is distance
   over time of a window, not instantaneous speed. Skip windows with pauses, net descent over 10 m/km, or implausible
   pace (existing limits). Needs the run-sample access `RunSegmentation` already has; check its data shape first.
   *Done (#531):* reads `RunningTrack` samples by activity id, as `RunningPerformance` does; a pause is a sample gap
   over 10 s, a stop of 5 s or more or a stopped timer, and a jump over 10 m/s is GPS noise. Runs without a track
   (Apple Health) fall back to whole laps, for distances only. Nothing reads the curve yet: slice 2 does.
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
5. **Heart-rate pace trend** (#535) (`Analytics`, new `RunningEfficiencyTrend`). Pace at the run's average heart rate for
   recorded easy runs explicitly linked in Plan. Running goal progress shows a direction when at least four runs
   in the last 12 weeks span 28 days. The longest run can be at most 25% longer than the shortest. Each run needs
   recorded ascent and descent below 10 m/km each, including on loop routes. Known temperatures must be within 5 °C
   across the group. Plan uses the same past-run weather lookup as History when available. It compares median pace
   and average heart rate in the earlier and later halves (3% and 5 bpm count as similar) and always shows the caveat
   about heat, hills and fatigue. These comparison limits are heuristics. The trend does not change paces.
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

## Decisions

Decided 2026-12-09 and recorded in [ADR-0062](../adr/0062-running-paces-without-a-race.md): training-derived paces
are shown as "at least", and a 12-minute time trial is offered as the clean source (slice 0). Still open: whether the
heart-rate trend also appears in Trends (default: Plan only).

## Not planned

Critical power (needs a power meter), D′ balance, VO₂max, heart-rate zones, lactate-threshold from the heart-rate
curve, the Norwegian double-threshold method.
