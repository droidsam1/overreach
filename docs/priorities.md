# Priorities

Take the first available issue in order. `scripts/claim-task.py --next --dry-run` reads the list on `origin/main`
and shows the next issue and why earlier issues were skipped. To reserve it in an isolated checkout, run
`scripts/claim-task.py --next --worktree`.

Use one issue link and a short summary per row. Record prerequisites as GitHub issue dependencies. When a PR
finishes a task, close the issue and update this list in the same PR. Link any remaining work to its own issue.
Keep delivery history in the relevant design document or ADR.

Reviewed 2026-12-13 against open GitHub issues and current `origin/main`. The ready queue includes implementation and
research issues; the selector skips open blockers and claims already held by PRs. Human/device validation stays
outside the automated queue.

The [Garmin watch app backlog](https://github.com/droidsam1/overreach-monkey-clock/issues/1) lives in its own repository.

## Ready to implement

2. [#670](https://github.com/droidsam1/overreach/issues/670) — Keep Today’s primary action visible with three recovery signals.
4. [#672](https://github.com/droidsam1/overreach/issues/672) — Preserve Garmin action labels at compact accessibility text size.
5. [#540](https://github.com/droidsam1/overreach/issues/540) — Open `.overreach` files directly in the import preview.
6. [#557](https://github.com/droidsam1/overreach/issues/557) — Clarify unavailable and non-comparable workout loads.
7. [#556](https://github.com/droidsam1/overreach/issues/556) — Change exercise when the planned load is unavailable.
8. [#508](https://github.com/droidsam1/overreach/issues/508) — Prescribe running intensities and evaluate plans for performance goals.
9. [#509](https://github.com/droidsam1/overreach/issues/509) — Learn individual training and recovery responses.
10. [#510](https://github.com/droidsam1/overreach/issues/510) — Research fuelling, energy availability and heat as recovery context.
11. [#706](https://github.com/droidsam1/overreach/issues/706) — Find or rule out a redistributable road race benchmark dataset.
12. [#659](https://github.com/droidsam1/overreach/issues/659) — Add eligible drug-tested powerlifting reference bands.
13. [#660](https://github.com/droidsam1/overreach/issues/660) — Add eligible recreational running reference bands.
14. [#657](https://github.com/droidsam1/overreach/issues/657) — Rework Progress around personal change and the next useful action.
15. [#658](https://github.com/droidsam1/overreach/issues/658) — Connect personal lifting trends to next-session guidance.
16. [#661](https://github.com/droidsam1/overreach/issues/661) — Connect running goal progress to a practical training pathway.
17. [#587](https://github.com/droidsam1/overreach/issues/587) — Compare effort across athlete-confirmed repeat easy runs.
19. [#384](https://github.com/droidsam1/overreach/issues/384) — Audit weekly muscle balance across a plan’s routines.
20. [#380](https://github.com/droidsam1/overreach/issues/380) — Complete muscle balance alerts for routines and history.
21. [#472](https://github.com/droidsam1/overreach/issues/472) — Complete model-independent AI coaching and plan exchange.
22. [#90](https://github.com/droidsam1/overreach/issues/90) — Continue the attention-cost and progressive-disclosure UX plan.
23. [#40](https://github.com/droidsam1/overreach/issues/40) — Complete the unified activity log across app and health sources.
24. [#11](https://github.com/droidsam1/overreach/issues/11) — Verify data persistence across re-signing and reinstall.
25. [#22](https://github.com/droidsam1/overreach/issues/22) — Prepare the v0.1.0 release and beta guide.

30. [#725](https://github.com/droidsam1/overreach/issues/725) — Define and persist the local diagnostic journal.
31. [#726](https://github.com/droidsam1/overreach/issues/726) — Preview and share diagnostics from Settings.
32. [#727](https://github.com/droidsam1/overreach/issues/727) — Explain weather forecast and setup failures.
33. [#728](https://github.com/droidsam1/overreach/issues/728) — Trace Garmin sync and credential failures.
34. [#729](https://github.com/droidsam1/overreach/issues/729) — Trace Apple Health reads, writes and permissions.
35. [#730](https://github.com/droidsam1/overreach/issues/730) — Explain Today and training assessment failures.
36. [#731](https://github.com/droidsam1/overreach/issues/731) — Trace workout drafts, completion and rest alerts.
37. [#732](https://github.com/droidsam1/overreach/issues/732) — Trace plan and routine operations.
38. [#733](https://github.com/droidsam1/overreach/issues/733) — Trace History, Exercises and Trends failures.
39. [#734](https://github.com/droidsam1/overreach/issues/734) — Trace imports, backup and restore.
40. [#735](https://github.com/droidsam1/overreach/issues/735) — Trace Assistant, onboarding and settings failures.
41. [#736](https://github.com/droidsam1/overreach/issues/736) — Trace startup, store recovery and background work.
42. [#737](https://github.com/droidsam1/overreach/issues/737) — Collect safe crash and hang diagnostics with MetricKit.
43. [#738](https://github.com/droidsam1/overreach/issues/738) — Audit diagnostic coverage and validate a signed IPA.

## Tracking

- [#724](https://github.com/droidsam1/overreach/issues/724) — Local diagnostics across Overreach.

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
