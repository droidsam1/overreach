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

1. [#548](https://github.com/droidsam1/overreach/issues/548) — AI plan evaluation: include running fitness marks, not only races.
2. [#515](https://github.com/droidsam1/overreach/issues/515) — Ask for a session RPE after runs and use it in the weekly load.
3. [#547](https://github.com/droidsam1/overreach/issues/547) — Week re-plan: place moved sessions with the residual-fatigue model.
4. [#538](https://github.com/droidsam1/overreach/issues/538) — Re-check strength and hypertrophy evidence against experts, elite coaches and practitioners.
5. [#526](https://github.com/droidsam1/overreach/issues/526) — Read body-mass trend from Apple Health, opt-in (fuelling context, ADR-0059).
6. [#527](https://github.com/droidsam1/overreach/issues/527) — Detect the fuelling pattern and menstrual red flags in Analytics.
7. [#528](https://github.com/droidsam1/overreach/issues/528) — Show the fuelling cue and red flags in Today and the Assistant.
8. [#529](https://github.com/droidsam1/overreach/issues/529) — Heat note on runs from temperature and dew point.

9. [#556](https://github.com/droidsam1/overreach/issues/556) — Change exercise from Load unavailable.
10. [#557](https://github.com/droidsam1/overreach/issues/557) — Clarify available load and equipment comparability.

11. [#579](https://github.com/droidsam1/overreach/issues/579) — Show actual weekly strength dose when reducing sessions.
12. [#577](https://github.com/droidsam1/overreach/issues/577) — Choose exercise-sensitive rest defaults and align estimates.
13. [#578](https://github.com/droidsam1/overreach/issues/578) — Offer a strength-priority exercise-order review.
14. [#580](https://github.com/droidsam1/overreach/issues/580) — Offer continued progression alongside calendar block switches.

## Design next

These tasks produce a design and implementation contracts, not an automatic training prescription.

- [#581](https://github.com/droidsam1/overreach/issues/581) — Explicit strength-maintenance intent.
- [#582](https://github.com/droidsam1/overreach/issues/582) — Optional paired sets and their rest/logging semantics.

## Tracking

- [#576](https://github.com/droidsam1/overreach/issues/576) tracks the strength-evidence follow-ups and their rationale in
  [training focus](design/training-focus.md#evidence-follow-ups-2026-12-11).

- [#508](https://github.com/droidsam1/overreach/issues/508) tracks running intensities and plan evaluation.
  Race-based checks, training-derived estimates, the first-week comparison, pace drift and the easy-run
  heart-rate trend are implemented. The remaining follow-up covers sharing training-derived paces.
  [Running fitness follow-ups](design/running-fitness-without-race.md)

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
