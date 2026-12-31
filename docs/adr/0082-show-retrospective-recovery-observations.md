# 0082 — Show retrospective recovery observations

- **Status:** Accepted
- **Date:** 2026-12-31

## Context

[ADR-0058](0058-personal-run-hrv-patterns.md) shipped one Garmin insight and left the three
[comparable observations](../design/readiness-and-hybrid-planning.md#comparable-personal-observations)
undisplayed. Their comparisons now exist in Analytics. The specification asked for uncertainty from
independent time blocks before any display, and the app has no reliable way to estimate it.

## Decision

Show them as a collapsed, optional "Personal observations" detail under Recovery, as descriptions of past
records only.

- One snapshot feeds all three. A series that cannot be compared says why.
- A difference is shown only when the matched pairs, in both the earlier period and the last 30 days, fall on
  the same side of zero often enough that an exact one-sided sign test gives at most 0.11 (at the floors of 12
  and 6 pairs: at least 9 and 5). Ties count against both sides, so two zero medians never show. Dates, pair
  counts, median and observed spread appear with it. A median that would be written as 0 (under 0.05 of the
  shown unit) in either period is not a finding.
- The window is fixed in advance: the last 90 days of the last completed calendar quarter (Gregorian months,
  the athlete's time zone), the earlier period first and the last 30 days held out. Every load date in a
  quarter reads the same window, so there are about four looks a year, not one a day. The detail shows the
  dates and says newer records are still being collected. Late-synced or edited records, answers, settings or
  stored weather can still change a closed quarter. So can track retention: Garmin tracks, which locate the
  stored temperature, are kept 180 days, and late in the following quarter the window starts 181 days back, so
  its oldest runs can drop out as having no temperature. A rolling window was rejected: rereading it daily would
  multiply the chance of a false finding.
- False display under no effect, for independent pair differences equally likely either way:
  - Per look: 1.6% per finding at the floors, at most 2.4% at any pair count, under 10% for any of the four
    possible findings.
  - Per year (four looks): 6.2% per finding at the floors, at most 9.3%. Only running can produce a finding
    today, so that is the app's rate. If lifting and the two recovery findings get recorded context, any of
    four could appear in up to about a third of years; that needs a new decision first.
  Tests enumerate these. Adjacent days are correlated, so real rates can be higher.
- No uncertainty interval or effect claim is given. The detail says the difference may be chance, that
  uncertainty was not formally estimated and that it does not show cause. This replaces the specification's
  uncertainty condition for descriptive display only; it still applies to any advice.
- Running uses the athlete's confirmed comparable runs (route name, effort rating, both comparability
  answers), a check-in on the run day, and sleep under 6 h against 7 h or more. A check-in that names a poor
  night as the cause does not rule the run out, because that would remove the short-sleep runs being studied;
  illness, pain, warning signs, high stress, a "yes" to the symptoms, fatigue or running-pain question and other
  named causes still do, as does pain reported for the run itself. A low sleep-quality rating does not, for the
  same reason as the poor night (ADR-0058 excludes both). The athlete's time-trial marks apply.
- The athlete's comparability answers stand in for confirmed recent fitness. A natural cycle abstains, as in
  ADR-0058.
- A night longer than 18 h or of no duration is not used.
- Limits of the stored data, none of which this changes:
  - Pain answers for runs without a planned entry are capped at the newest 60, pain-free ones included. Once
    the store is full, runs older than the oldest kept answer have unknown pain status and are left out.
    Athletes who answer after most runs can therefore lose a whole quarter and see no finding.
  - Pain answers on a planned run go when the athlete removes or unlinks that entry. Such a run can re-enter
    the comparison.
  - Stored weather is capped at 512 hours and cleared on a provider change; affected runs drop out as having no
    temperature. Check-ins, effort ratings and time-trial marks are not capped.
  - One failed source blocks every series: for example, Apple Health with authorization not yet determined,
    for an athlete who only uses Garmin.
  - The sleep series is the source of the latest timed night in the window. If that changes late in the quarter
    (a new watch, a single night from another source), nights from the other source are left out, even when
    they are most of the quarter.
- Heuristics: a declared running block identifies the phase, and runs outside any block share one
  "undeclared" phase. The recording source stands in for the sensor, because the app does not know the
  device: a changed watch or strap within one source is not detected. Time of day is not matched.
- Outdoor temperature comes only from weather already stored on the device; these comparisons send no
  request (ADR-0058). Only Garmin runs can have it, so outdoor Apple Health runs never take part. The detail
  says how many runs lack it, lack an eligible check-in or were left out for another reason.
- A failed cardio or recorded-strength read counts as a failed read, never as no earlier training.
- Lifting and recovery need equipment, technique, phase, confirmed rest and sleep opportunity, which the app
  does not record. They abstain until a caller supplies verified context. Imported strength recordings, and
  for recovery imported cardio, count as recorded training, so their absence is never reported in their place.
- Derived on every read. No storage, export, AI context, prompt or change to Today or any prescription.

## Consequences

Most athletes will mostly see why a series is absent. Recording the missing context is separate work. A
difference that passes the gate can still be chance or selection; the detail must not be promoted
to advice without a new decision.
