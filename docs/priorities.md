# Priorities

Take the first available issue in order. `scripts/claim-task.py --next --dry-run` reads the list on `origin/main`
and shows the next issue and why earlier issues were skipped. To reserve it in an isolated checkout, run
`scripts/claim-task.py --next --worktree`.

Use one issue link and a short summary per row. Record prerequisites as GitHub issue dependencies. When a PR
finishes a task, close the issue and update this list in the same PR. Link any remaining work to its own issue.
Keep delivery history in the relevant design document or ADR.

Reviewed 2026-12-18 against open GitHub issues and current `origin/main`. The ready queue includes implementation and
research issues with a single PR deliverable. The selector skips closed issues, GitHub umbrella issues, open blockers,
and active PR claims. Keep umbrella trackers, release operations and device validation outside the automated queue.
A merged partial PR leaves the issue eligible while it remains open.

The [Garmin watch app backlog](https://github.com/droidsam1/overreach-monkey-clock/issues/1) lives in its own repository.

## Ready to implement

10. [#890](https://github.com/droidsam1/overreach/issues/890) — Use one recovery snapshot for readiness and plan follow-up.
16. [#814](https://github.com/droidsam1/overreach/issues/814) — Extract workout equipment editing and draft recovery.
17. [#815](https://github.com/droidsam1/overreach/issues/815) — Extract Plan running and hybrid calendar extensions.
18. [#816](https://github.com/droidsam1/overreach/issues/816) — Extract Plan display rows, recovery and replanning.
19. [#817](https://github.com/droidsam1/overreach/issues/817) — Extract Today view prompts and deload sections.
20. [#818](https://github.com/droidsam1/overreach/issues/818) — Extract Today view options and navigation sections.
21. [#837](https://github.com/droidsam1/overreach/issues/837) — Audit accessibility on seeded main screens.
22. [#838](https://github.com/droidsam1/overreach/issues/838) — Run the device audit and capture matrix.
23. [#839](https://github.com/droidsam1/overreach/issues/839) — Review simulator captures against the iPhone UX guide.
31. [#763](https://github.com/droidsam1/overreach/issues/763) — Judge coaching answers and publish benchmark results.
32. [#781](https://github.com/droidsam1/overreach/issues/781) — Run the review benchmark and publish reviewer scores.
35. [#775](https://github.com/droidsam1/overreach/issues/775) — Check repository rules against staged changes before committing.
36. [#774](https://github.com/droidsam1/overreach/issues/774) — Run fast local checks when Claude Code stops.
37. [#776](https://github.com/droidsam1/overreach/issues/776) — Wire repository guardrails into Codex hooks.
38. [#777](https://github.com/droidsam1/overreach/issues/777) — Protect generated coaching fixtures from direct edits.
39. [#778](https://github.com/droidsam1/overreach/issues/778) — Document the repository agent hooks.
42. [#925](https://github.com/droidsam1/overreach/issues/925) — Add the adapter for a user-run model server.
43. [#926](https://github.com/droidsam1/overreach/issues/926) — Configure and test that server.
44. [#927](https://github.com/droidsam1/overreach/issues/927) — Chat with it over the consented context.
45. [#944](https://github.com/droidsam1/overreach/issues/944) — Warn about unsupported continuous running in plans.
46. [#928](https://github.com/droidsam1/overreach/issues/928) — Import a plan from a chat reply.
47. [#929](https://github.com/droidsam1/overreach/issues/929) — Score local models on the coaching benchmark.
48. [#950](https://github.com/droidsam1/overreach/issues/950) — Stop a watch-only planned lift reading as missed.
49. [#951](https://github.com/droidsam1/overreach/issues/951) — Stop the hybrid calendar calling recorded strength unlogged rest.
50. [#952](https://github.com/droidsam1/overreach/issues/952) — Show completed lifts as done in the hybrid calendar.
51. [#954](https://github.com/droidsam1/overreach/issues/954) — Tap a week-strip day to see planned and done activities.
52. [#957](https://github.com/droidsam1/overreach/issues/957) — Explain completed reps and equipment limits in strength targets.
53. [#958](https://github.com/droidsam1/overreach/issues/958) — Offer a feasible smaller step for stalled lifts.
54. [#959](https://github.com/droidsam1/overreach/issues/959) — Explain repeated run blocks when splits or symptom reports are missing.
55. [#960](https://github.com/droidsam1/overreach/issues/960) — Explain a race week with no room to move missed runs.
56. [#961](https://github.com/droidsam1/overreach/issues/961) — Review recent intensity before moving race-week intervals.
57. [#962](https://github.com/droidsam1/overreach/issues/962) — Show which signals changed the action and which HRV readings were usable.
58. [#963](https://github.com/droidsam1/overreach/issues/963) — Show the session effort target when opening a lift from a light-day cue.
59. [#964](https://github.com/droidsam1/overreach/issues/964) — Explain an easy run window without inferring fresh legs.

## Tracking

- [#924](https://github.com/droidsam1/overreach/issues/924) — Chat with a model server the user runs (ADR-0074).
- [#887](https://github.com/droidsam1/overreach/issues/887) — Training decision reliability and recommendation provenance.
- [#869](https://github.com/droidsam1/overreach/issues/869) — Cross-screen consistency for training facts and markers.

- [#836](https://github.com/droidsam1/overreach/issues/836) — Product validation through CI, local replay and iPhone checks.

- [#40](https://github.com/droidsam1/overreach/issues/40) — Unified activity log shipped. Device checks moved to #21.
- [#672](https://github.com/droidsam1/overreach/issues/672) — Layout fix shipped in #714. Device validation remains.
- [#587](https://github.com/droidsam1/overreach/issues/587) — Repeat easy run comparison shipped in #627.
- [#380](https://github.com/droidsam1/overreach/issues/380) — Muscle balance alerts shipped in #388.

- [#472](https://github.com/droidsam1/overreach/issues/472) — Model-independent coaching epic.
- [#90](https://github.com/droidsam1/overreach/issues/90) — UX design reference. Device follow-up is listed below.
- [#506](https://github.com/droidsam1/overreach/issues/506) — Week re-planning delivery tracker. Planner, Today and Plan
  integration, and residual-fatigue placement have shipped.
- [#656](https://github.com/droidsam1/overreach/issues/656) — Progress redesign and benchmark epic; implementation
  is queued through its child issues.
- [#576](https://github.com/droidsam1/overreach/issues/576) — Strength, running and recovery evidence follow-ups. See the
  [recommendation review plan](coaching-evals.md#recommendation-quality-reviews) for the comparison experiments.
- [#507](https://github.com/droidsam1/overreach/issues/507) — Closed; its concurrent-training model shipped.
- [#542](https://github.com/droidsam1/overreach/issues/542) — Closed by PR #683, plan validation and packaging CLI.
- [#662](https://github.com/droidsam1/overreach/issues/662) — Research specification shipped by PR #705; child implementation
  issues are queued above.

- [#798](https://github.com/droidsam1/overreach/issues/798) — Track the automated review gate in PR #807.
- [#805](https://github.com/droidsam1/overreach/issues/805) — Track the Swift presentation and view splits.
- [#765](https://github.com/droidsam1/overreach/issues/765) — Track agent delivery metrics and repository guardrails.
- [#766](https://github.com/droidsam1/overreach/issues/766) — Track the review benchmark and case approval.
- [#767](https://github.com/droidsam1/overreach/issues/767) — Track coaching evaluation and model selection.
- [#768](https://github.com/droidsam1/overreach/issues/768) — Track in-app coaching tools, consent and offline replay.

## Deferred

- [#862](https://github.com/droidsam1/overreach/issues/862) — Design recovery and training effects of cycling and
  swimming after the Garmin import ships (#860).
- [#724](https://github.com/droidsam1/overreach/issues/724) — Waiting for the owner to decide whether to start diagnostics now.
- [#768](https://github.com/droidsam1/overreach/issues/768) — In-app coaching waits for coaching benchmark results (#763).
- [#789](https://github.com/droidsam1/overreach/issues/789) — In-app coaching waits for coaching benchmark results (#763).
- [#790](https://github.com/droidsam1/overreach/issues/790) — In-app coaching waits for coaching benchmark results (#763).
- [#791](https://github.com/droidsam1/overreach/issues/791) — In-app coaching waits for coaching benchmark results (#763).
- [#792](https://github.com/droidsam1/overreach/issues/792) — In-app coaching waits for coaching benchmark results (#763).
- [#793](https://github.com/droidsam1/overreach/issues/793) — In-app coaching waits for coaching benchmark results (#763).
- [#850](https://github.com/droidsam1/overreach/issues/850) — The paired coaching workflow experiment waits for the scoring rubric (#763).
- [#785](https://github.com/droidsam1/overreach/issues/785) — Model comparison and routing wait for benchmark scores (#763 and #781).
- [#786](https://github.com/droidsam1/overreach/issues/786) — Model comparison and routing wait for benchmark scores (#763 and #781).
- [#787](https://github.com/droidsam1/overreach/issues/787) — Model comparison and routing wait for benchmark scores (#763 and #781).
- [#788](https://github.com/droidsam1/overreach/issues/788) — Model comparison and routing wait for benchmark scores (#763 and #781).
- [#771](https://github.com/droidsam1/overreach/issues/771) — Joining usage to PRs waits for delivery metrics (#769) and the attribution decision (#770).
- [#772](https://github.com/droidsam1/overreach/issues/772) — README delivery metrics wait for the usage and PR join (#771).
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

- Run the one paid Claude smoke run of the coaching benchmark with your `ANTHROPIC_API_KEY`, following the
  [runner guide](coaching-evals.md). The runner and offline tests shipped in #847 —
  [#761](https://github.com/droidsam1/overreach/issues/761).
- Choose which activity takes the circle and which the badge for an optional lift with a required run — [#953](https://github.com/droidsam1/overreach/issues/953).
- Approve the budget for the first coaching benchmark report before #763 — [#794](https://github.com/droidsam1/overreach/issues/794).
- Choose how to attribute agent sessions to PRs before #771 — [#770](https://github.com/droidsam1/overreach/issues/770).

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
