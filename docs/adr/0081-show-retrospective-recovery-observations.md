# 0081 — Show retrospective recovery observations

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
- A difference is shown only when its direction repeats in the earlier period and the last 30 days, each
  with the pair floors (12 and 6). Dates, pair counts, median and observed spread appear with it.
- No uncertainty interval or effect claim is given, and the detail says it does not show cause. This replaces
  the specification's uncertainty condition for descriptive display only; it still applies to any advice.
- Running uses the athlete's confirmed comparable runs (route name, effort rating, both comparability
  answers), a check-in on the run day, and sleep under 6 h against 7 h or more. A declared running block
  identifies the phase; without one, runs share the "undeclared" phase (heuristic). The athlete's comparability
  answers stand in for confirmed recent fitness. A natural cycle
  abstains, as in ADR-0058.
- Lifting and recovery need equipment, technique, phase, confirmed rest and sleep opportunity, which the app
  does not record. They abstain until a caller supplies verified context.
- Derived on every read. No storage, export, AI context, prompt or change to Today or any prescription.

## Consequences

Most athletes will mostly see why a series is absent. Recording the missing context is separate work. A
repeated direction over two small periods can still be chance or selection; the detail must not be promoted
to advice without a new decision.
