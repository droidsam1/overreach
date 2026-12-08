# 0056 — Weekly load includes running and says when effort is missing

- **Status:** Accepted
- **Date:** 2026-12-08

## Context

The "this week against your usual week" comparison (`weekly-load-change`) feeds the deload proposal (ADR-0036), the
Trends load card and, later, the combined illness-context cue of ADR-0048. It counted logged lifting sessions and
extra walking only. A runner who doubled their mileage saw no change. One lifting session without an RPE made the
whole comparison disappear (`TrainingRecord.weeklyLoad` returned `nil` when any session lacked effort).

Running load could come from four inputs (#505):

- **Session RPE after the run.** The best-supported internal-load measure across modalities (Haddad et al. 2017;
  Lea et al. 2022 for resistance exercise) and the only one that separates run types well in a recent comparison
  (Scheltinga et al. 2026). Overreach does not ask for it yet; asking needs a new stored field and a Today prompt.
- **Heart-rate TRIMP.** Banister, Edwards and Lucia TRIMP track endurance dose about as well as sRPE in small runner
  studies (Wallace et al. 2014) but agree only moderately with it (r ≈ 0.5–0.7) and under-read interval sessions
  (Yang et al. 2024). TRIMP units are not session-RPE units.
- **Garmin training load.** EPOC-based and proprietary; no independent validation was found. The app already shows
  it as Garmin's estimate and keeps it out of its rules.
- **Pace or duration only.** Says nothing about effort.

No study validates adding lifting and running sRPE into one number. Both are on the same CR-10 × minutes scale, which
is why practitioners sum them, but the sum is a heuristic.

## Decision

1. **Running counts, estimated from heart rate in session-RPE units.** A run's effort is ten times the fraction of the
   heart-rate reserve its average heart rate used, bounded 1–10 (the walking rule already uses this proxy). The
   reserve comes from the profile; without it, from the median recent resting heart rate and the higher of the
   age-predicted maximum (Tanaka et al. 2001) and the highest heart rate recorded on a run. Runs are deduplicated across
   sources first. `run-effort-heart-rate`, heuristic.
2. **One combined ratio, parts kept for the explanation.** Lifting and running RPE-minutes are added, with extra walking
   as before, and the deload signal reads the combined ratio (still weight 1, still never enough alone). The answer
   keeps each discipline's last week and usual week, and Trends shows each one against its own usual week, so a
   reader sees which part moved. Garmin's load is not added.
3. **Missing effort is explicit, never zero** (`load-effort-coverage`, heuristic). A session without its own effort
   takes the athlete's median measured effort for that discipline in the 28-day window and is marked estimated. The
   comparison is withheld, with a reason, when a session has no duration, when no typical effort exists, when fewer
   than half of a window's sessions have a measured effort, or when runs could not be read. Trends says why; the
   deload signal says "partly estimated" when it is.
4. **Framing unchanged.** Uncoupled windows (last 7 days against days −27…−7), 1.5× heuristic, never an injury-risk
   measure.
5. **No stored data changes.** The comparison is computed from existing fields. A post-run RPE
   ([#515](https://github.com/droidsam1/overreach/issues/515)) is the follow-up most likely to improve validity; when
   it is stored it must be an additive optional field (ADR-0018) and take precedence over the heart-rate estimate.

## Consequences

- Deload proposals, the Trends card and any future ADR-0048 cue read one answer from `TrainingRecord.
  weeklyLoadComparison`; `TrainingRecord.weeklyLoad` stays as its available value.
- A runner without heart rate on every run still gets a comparison when some runs have it; without any heart-rate
  reserve the comparison is withheld rather than read as a light week.
- Interval sessions read lower than the athlete would rate them: an average heart rate hides short hard efforts. Wrist
  heart rate itself has a small mean bias while walking and running (Zhang et al. 2020), larger in resistance
  exercise, which is why lifting keeps its RPE. A run RPE would fix the interval gap; until then the run estimate is
  labelled a heuristic.
- The 50 % coverage floor and the heart-rate mapping are configurable settings (`Workload.CombinedLoadSettings`).
