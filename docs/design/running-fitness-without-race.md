# Running fitness without a race

Follow-up plan for issue #508. Evidence: `running-time-trial`, `running-critical-speed`,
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

1. A qualifying race or marked time trial in the last 84 days supplies the race-equivalent estimate.
   The training estimates below apply when neither is available.
2. A training estimate is a range with a floor and carries the label "at least" in every language.
3. A training estimate can show a goal as within what the runner already ran. A "far beyond" assessment
   requires a race-equivalent estimate.
4. Suggestions only (ADR-0013); no automatic plan change.
5. No heart-rate zones, no VO₂max, no D′.

## Slices

Each slice is one PR, pure Swift first so it tests on Linux.

0. **Time trial** (shipped in [#539](https://github.com/droidsam1/overreach/pull/539)). Plan offers a 12-minute test
   when no qualifying race or marked trial supplies paces. The athlete can mark an eligible 10–15 minute run
   from the last 84 days. The marker is additive (ADR-0018) and survives portable backup. The estimate uses the
   same Riegel distance range (1.5–21.2 km), pace and net-descent checks as a race. The validity of a
   12-minute test for running remains unverified.

1. **Best efforts curve** (`Analytics`, new `RunningBestEfforts`). From the runs' samples or laps, the fastest pace
   over fixed distances (400 m to 10 km) and times (3, 5, 8, 12, 20, 30 min) in the last 42 days. Pace is distance
   over time of a window, not instantaneous speed. Skip windows with pauses, net descent over 10 m/km, or implausible
   pace (existing limits). Needs the run-sample access `RunSegmentation` already has; check its data shape first.
   *Done (#531):* reads `RunningTrack` samples by activity id, as `RunningPerformance` does; a pause is a sample gap
   over 10 s, a stop of 5 s or more or a stopped timer, and a jump over 10 m/s is GPS noise. Runs without a track
   (Apple Health) fall back to whole laps, for distances only.
2. **Critical speed** (implemented in [#561](https://github.com/droidsam1/overreach/pull/561)). Fits distance on time
   across best efforts of 3–30 minutes, with a longest duration at least twice the shortest. At each duration it
   keeps the farthest effort. It rejects paces outside 2:30–12:00 /km and intercepts outside 0–400 m. The intercept
   cap is a plausibility heuristic. The pacing range goes from the fitted speed to 95% of that speed. This
   slow-side allowance is a pacing heuristic for noise in the fitted speed.
   The 30-minute performance heuristic in ADR-0062 feeds the existing Riegel pace calculation. Tests compare its
   one-hour pace and easy range with CS and the 82% easy speed in Hunter et al.
3. **Assessment** (implemented in [#563](https://github.com/droidsam1/overreach/pull/563)).
   Plan evaluation uses the shared assessment with recorded tracks when supplied and whole-lap efforts when timed
   windows are unavailable. Linked easy runs and nearly flat pace curves are excluded. The latter uses the existing
   1.5% noise allowance as a heuristic. The 30-minute estimate has `source: .training` and widens the Riegel
   pace ranges on the slow side. It reports "within current" when supported and leaves faster goals unclassified.
   Plan displays the training basis in slice 4.
4. **Presentation and strings** (implemented in [#569](https://github.com/droidsam1/overreach/pull/569)).
   Plan reads available tracks and falls back to whole laps. The basis says "Estimated from your best recent efforts;
   at least this fast", with a caveat that a hard race or all-out trial gives better paces. The trial offer remains
   available. en/es/gl strings and race, trial, training and no-estimate previews are included.
5. **Heart-rate pace trend** (#535) (`Analytics`, new `RunningEfficiencyTrend`). Pace at the run's average heart rate for
   recorded easy runs explicitly linked in Plan. Running goal progress shows a direction when at least four runs
   in the last 12 weeks span 28 days. The longest run can be at most 25% longer than the shortest. Each run needs
   recorded ascent and descent below 10 m/km each, including on loop routes. Known temperatures must be within 5 °C
   across the group. Plan uses the same past-run weather lookup as History when available. It compares median pace
   and average heart rate in the earlier and later halves (3% and 5 bpm count as similar) and always shows the caveat
   about heat, hills and fatigue, plus the shared evidence disclaimer. These comparison limits are heuristics.
   The trend does not change paces. Aerobic decoupling is optional in #535 and is not included in this slice.
6. **Drift detection** ([#536](https://github.com/droidsam1/overreach/issues/536)). Plan suggests rechecking training
   paces when at least three of the four latest comparable linked threshold or interval runs were more than 5%
   slower than their explicit pace targets. Garmin workout steps supply work pace for structured sessions.
   A steady threshold prescription can use whole-run pace. Sessions without comparable pace data are skipped.
7. **UI check** (open [#537](https://github.com/droidsam1/overreach/issues/537)). Device or simulator review of previews,
   Dynamic Type, VoiceOver reading order, and light and dark appearance. This is the remaining device-validation follow-up;
   it does not block the shipped deterministic intensity assessment.

## Tests

- Synthetic efforts from a known CS and D′ recover CS within 2%; a 5% positive distance bias stays within the slow-side range.
- Efforts shorter than 3 minutes, longer than 30 minutes, or with similar durations give no estimate.
- A cross-check against the Hunter 82% easy ceiling and the existing VDOT-based table.
- Anonymised `.fit` recordings from `run-walk-recordings` for realistic GPS noise.
- Heart-rate trend: heat-free fixtures, too few runs gives nothing, a mix of hilly and flat runs is rejected.
  Analytics tests also cover the date window, missing metrics, inclusive similarity boundaries and steady, declining and mixed directions.
  Plan presentation contracts cover direction, evidence, caveat and disclaimer, weather filtering and caching,
  unlinked runs, local time-trial marks, unlink/reload, cancellation/retry and a goal removed during weather loading.
  Loading the trend preserves both the running-intensity notice and the stored profile.
  iPhone Dynamic Type, VoiceOver and appearance checks remain in #537; Linux tests do not replace them.

## Delivery status

The deterministic intensity assessment, plan findings, Plan presentation and shared AI plan evaluation described above
are implemented. Race and time-trial estimates, conservative training-derived estimates, intensity targets, goal realism,
distribution and taper findings, and en/es/gl presentation are covered by the Analytics, TrainingServices and Plan
presentation tests. The device-only accessibility and appearance check remains tracked in #537.

## Decisions

Decided 2026-12-09 and recorded in [ADR-0062](../adr/0062-running-paces-without-a-race.md): training-derived paces
are shown as "at least", and a 12-minute time trial is offered as the clean source (slice 0). Still open: whether the
heart-rate trend also appears in Trends (default: Plan only).

## Not planned

Critical power (needs a power meter), D′ balance, VO₂max, heart-rate zones, lactate-threshold from the heart-rate
curve, the Norwegian double-threshold method.
