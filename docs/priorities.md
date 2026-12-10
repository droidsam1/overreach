# Priorities

Take the first available issue in order. `scripts/claim-task.py --next --dry-run` reads the list on `origin/main`
and shows the next issue and why earlier issues were skipped. To reserve it in an isolated checkout, run
`scripts/claim-task.py --next --worktree`.

Use one issue link and a short summary per row. Record prerequisites as GitHub issue dependencies. When a PR
finishes a task, close the issue and update this list in the same PR. Link any remaining work to its own issue.
Keep delivery history in the relevant design document or ADR.

Reviewed 2026-12-09. Give priority to work that completes a feature and improves daily decisions or logging for a
hybrid athlete. The device and external review steps below have their own acceptance criteria.

## Ready to implement

1. [#532](https://github.com/droidsam1/overreach/issues/532) — Running follow-up: critical speed from best efforts; needs the previous running follow-up.
2. [#533](https://github.com/droidsam1/overreach/issues/533) — Running follow-up: training-based estimate when there is no race; needs the previous running follow-up.
3. [#534](https://github.com/droidsam1/overreach/issues/534) — Running follow-up: show training-derived paces with their basis; needs the previous running follow-up.
4. [#535](https://github.com/droidsam1/overreach/issues/535) — Running follow-up: heart-rate pace trend for easy runs.
5. [#536](https://github.com/droidsam1/overreach/issues/536) — Running follow-up: detect runs slower than prescribed pace.
6. [#548](https://github.com/droidsam1/overreach/issues/548) — AI plan evaluation: include running fitness marks, not only races.
7. [#515](https://github.com/droidsam1/overreach/issues/515) — Ask for a session RPE after runs and use it in the weekly load.
8. [#547](https://github.com/droidsam1/overreach/issues/547) — Week re-plan: place moved sessions with the residual-fatigue model.
9. [#538](https://github.com/droidsam1/overreach/issues/538) — Re-check strength and hypertrophy evidence against experts, elite coaches and practitioners.
10. [#526](https://github.com/droidsam1/overreach/issues/526) — Read body-mass trend from Apple Health, opt-in (fuelling context, ADR-0059).
11. [#527](https://github.com/droidsam1/overreach/issues/527) — Detect the fuelling pattern and menstrual red flags in Analytics.
12. [#528](https://github.com/droidsam1/overreach/issues/528) — Show the fuelling cue and red flags in Today and the Assistant.
13. [#529](https://github.com/droidsam1/overreach/issues/529) — Heat note on runs from temperature and dew point.

14. [#556](https://github.com/droidsam1/overreach/issues/556) — Change exercise from Load unavailable.
15. [#557](https://github.com/droidsam1/overreach/issues/557) — Clarify available load and equipment comparability.

## Tracking

- [#508](https://github.com/droidsam1/overreach/issues/508) tracks running intensities and plan evaluation.
  The race-based checks and first-week comparison are implemented. The queued follow-ups own training-based
  paces and pace trends. [Running fitness follow-ups](design/running-fitness-without-race.md)

## Needs a person or an iPhone

Agents can prepare these but not finish them.

- Check the running intensity views with large text and VoiceOver — [#537](https://github.com/droidsam1/overreach/issues/537).

- Review opt-in automatic next-set changes, overrides and set outcomes on iPhone — [#520](https://github.com/droidsam1/overreach/issues/520).

- Validate the circadian timing thresholds on real histories — [#349](https://github.com/droidsam1/overreach/issues/349).

- Data survives re-signing and reinstall — [#11](https://github.com/droidsam1/overreach/issues/11).
- Verify the unified activity log with Overreach, Apple Health and Garmin — [#40](https://github.com/droidsam1/overreach/issues/40).
- Real-device review — [#21](https://github.com/droidsam1/overreach/issues/21). Compare the Today decision,
  access to recovery and everyday movement details (#125), and Plan scheduling. Compare the time and taps
  to find a Garmin run and a prior lift in History (#92). Time the active logger
  one-handed (#93). Use the [iPhone UX guide](design/iphone-ux.md#repeatable-beforeafter-check)
  to record large text, VoiceOver and before/after timings, including the Visual Today cards
  ([#211](https://github.com/droidsam1/overreach/issues/211), pending on a device). Revisit tab placement with those
  observations.
- Close the UI consistency epic [#247](https://github.com/droidsam1/overreach/issues/247) once its issues are done:
  before screenshots (light and dark) need a Mac and simulator and are deferred, they do not block the issues; the
  owner approves the Train and Plan layouts on the design canvas. The audit is in
  [ui-consistency-audit.md](design/ui-consistency-audit.md).
- Release v0.1.0 and the beta guide — [#22](https://github.com/droidsam1/overreach/issues/22).
