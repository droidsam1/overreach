# Priorities

Take the first available issue in order. `scripts/claim-task.py --next --dry-run` reads the list on `origin/main`
and shows the next issue and why earlier issues were skipped. To reserve it in an isolated checkout, run
`scripts/claim-task.py --next --worktree`.

Use one issue link and a short summary per row. Record prerequisites as GitHub issue dependencies. When a PR
finishes a task, close the issue and update this list in the same PR. Link any remaining work to its own issue.
Keep delivery history in the relevant design document or ADR.

Reviewed 2026-12-13 against open GitHub issues and current `origin/main`. The ready queue includes implementation and
research issues with a single PR deliverable. The selector skips closed issues, GitHub umbrella issues, open blockers,
and active PR claims. Keep umbrella trackers, release operations and device validation outside the automated queue.
A merged partial PR leaves the issue eligible while it remains open.

The [Garmin watch app backlog](https://github.com/droidsam1/overreach-monkey-clock/issues/1) lives in its own repository.

## Ready to implement

8. [#508](https://github.com/droidsam1/overreach/issues/508) — Prescribe running intensities and evaluate plans for performance goals.
15. [#658](https://github.com/droidsam1/overreach/issues/658) — Connect personal lifting trends to next-session guidance.
16. [#661](https://github.com/droidsam1/overreach/issues/661) — Connect running goal progress to a practical training pathway.
17. [#808](https://github.com/droidsam1/overreach/issues/808) — Extract Today readiness, recovery and movement presentation.
18. [#809](https://github.com/droidsam1/overreach/issues/809) — Extract Today rotation and strength choices.
19. [#810](https://github.com/droidsam1/overreach/issues/810) — Extract Today week review, running plan and deload actions.
20. [#811](https://github.com/droidsam1/overreach/issues/811) — Extract Today dashboard decisions and check-in presentation.
21. [#812](https://github.com/droidsam1/overreach/issues/812) — Extract workout draft data and set editing.
22. [#813](https://github.com/droidsam1/overreach/issues/813) — Extract workout setup, progression choice and exercise preparation.
23. [#814](https://github.com/droidsam1/overreach/issues/814) — Extract workout equipment editing and draft recovery.
24. [#815](https://github.com/droidsam1/overreach/issues/815) — Extract Plan running and hybrid calendar extensions.
25. [#816](https://github.com/droidsam1/overreach/issues/816) — Extract Plan display rows, recovery and replanning.
26. [#817](https://github.com/droidsam1/overreach/issues/817) — Extract Today view prompts and deload sections.
27. [#818](https://github.com/droidsam1/overreach/issues/818) — Extract Today view options and navigation sections.

## Tracking

- [#40](https://github.com/droidsam1/overreach/issues/40) — Unified activity log shipped. Device checks moved to #21.
- [#672](https://github.com/droidsam1/overreach/issues/672) — Layout fix shipped in #714. Device validation remains.
- [#587](https://github.com/droidsam1/overreach/issues/587) — Repeat easy run comparison shipped in #627.
- [#380](https://github.com/droidsam1/overreach/issues/380) — Muscle balance alerts shipped in #388.

- [#576](https://github.com/droidsam1/overreach/issues/576) — Strength and recovery evidence follow-ups.
- [#656](https://github.com/droidsam1/overreach/issues/656) — Progress redesign, personal coaching and evidence-based athlete benchmarks.
- [#472](https://github.com/droidsam1/overreach/issues/472) — Model-independent coaching epic.
- [#90](https://github.com/droidsam1/overreach/issues/90) — UX design reference. Device follow-up is listed below.
- [#506](https://github.com/droidsam1/overreach/issues/506) — Week re-planning delivery tracker. Planner, Today and Plan
  integration, and residual-fatigue placement have shipped.
- [#656](https://github.com/droidsam1/overreach/issues/656) — Progress redesign and benchmark epic; implementation
  is queued through its child issues.
- [#576](https://github.com/droidsam1/overreach/issues/576) — Strength and recovery evidence follow-ups; implementation
  tasks are queued through its child issues.
- [#507](https://github.com/droidsam1/overreach/issues/507) — Closed; its concurrent-training model shipped.
- [#542](https://github.com/droidsam1/overreach/issues/542) — Closed by PR #683, plan validation and packaging CLI.
- [#662](https://github.com/droidsam1/overreach/issues/662) — Research specification shipped by PR #705; child implementation
  issues are queued above.

## Deferred

- [#660](https://github.com/droidsam1/overreach/issues/660) — Keep running reference bands deferred. The #706 audit found no source that clears population, timing, provenance and reuse requirements; reopen only after a source and supported cells are approved.
- [#625](https://github.com/droidsam1/overreach/issues/625) — Evaluate lightweight agents for PR exceptions once
  enough sessions using the new merge procedure have been measured.

- [#592](https://github.com/droidsam1/overreach/issues/592) — Validate fuelling-pattern thresholds on consented real
  histories before release.
- [#349](https://github.com/droidsam1/overreach/issues/349) — Validate circadian timing thresholds on real histories.
- [#501](https://github.com/droidsam1/overreach/issues/501) — Audit Apple Health fallback against Garmin on a signed iPhone.
- [#520](https://github.com/droidsam1/overreach/issues/520) — Review automatic next-set changes, overrides and outcomes on iPhone.
- [#537](https://github.com/droidsam1/overreach/issues/537) — Check running intensity views with large text and VoiceOver.
- [#21](https://github.com/droidsam1/overreach/issues/21) — Complete real-device UI and usability review.

## Needs a person or an iPhone

Agents can prepare these but not finish them.

- Validate fuelling-pattern thresholds on real histories before release — [#592](https://github.com/droidsam1/overreach/issues/592).
  Analytics shipped in #588; histories containing body mass were unavailable for replay.

- Compare Garmin-backed Apple Health data on a signed iPhone and audit the fallback — [#501](https://github.com/droidsam1/overreach/issues/501).

- Check the Plan muscle balance audit with large text and VoiceOver — [#384](https://github.com/droidsam1/overreach/issues/384).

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
  [ui-consistency-audit.md](design/ui-consistency-audit.md), with the latest findings in the
  [UX and UI consistency follow-up](design/ux-consistency-follow-up.md).
- Release v0.1.0 and the beta guide — [#22](https://github.com/droidsam1/overreach/issues/22).
