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

1. [#875](https://github.com/droidsam1/overreach/issues/875) — Project recorded sessions into shared days.
2. [#876](https://github.com/droidsam1/overreach/issues/876) — Share activity summaries and day markers.
3. [#877](https://github.com/droidsam1/overreach/issues/877) — Use shared days in the History list and calendar.
4. [#878](https://github.com/droidsam1/overreach/issues/878) — Use shared days in Today and its weekly review.
5. [#879](https://github.com/droidsam1/overreach/issues/879) — Test cross-screen parity for mixed days and future sports.
6. [#880](https://github.com/droidsam1/overreach/issues/880) — Guard sport classification and markers in CI.
7. [#881](https://github.com/droidsam1/overreach/issues/881) — Audit remaining training questions for screen drift.
8. [#889](https://github.com/droidsam1/overreach/issues/889) — Preserve check-in availability through daily assessments.
9. [#888](https://github.com/droidsam1/overreach/issues/888) — Suppress history-dependent routine suggestions on session read failure.
10. [#890](https://github.com/droidsam1/overreach/issues/890) — Use one recovery snapshot for readiness and plan follow-up.
11. [#809](https://github.com/droidsam1/overreach/issues/809) — Extract Today rotation and strength choices.
12. [#810](https://github.com/droidsam1/overreach/issues/810) — Extract Today week review, running plan and deload actions.
13. [#811](https://github.com/droidsam1/overreach/issues/811) — Extract Today dashboard decisions and check-in presentation.
14. [#812](https://github.com/droidsam1/overreach/issues/812) — Extract workout draft data and set editing.
15. [#813](https://github.com/droidsam1/overreach/issues/813) — Extract workout setup, progression choice and exercise preparation.
16. [#814](https://github.com/droidsam1/overreach/issues/814) — Extract workout equipment editing and draft recovery.
17. [#815](https://github.com/droidsam1/overreach/issues/815) — Extract Plan running and hybrid calendar extensions.
18. [#816](https://github.com/droidsam1/overreach/issues/816) — Extract Plan display rows, recovery and replanning.
19. [#817](https://github.com/droidsam1/overreach/issues/817) — Extract Today view prompts and deload sections.
20. [#818](https://github.com/droidsam1/overreach/issues/818) — Extract Today view options and navigation sections.
21. [#837](https://github.com/droidsam1/overreach/issues/837) — Audit accessibility on seeded main screens.
22. [#838](https://github.com/droidsam1/overreach/issues/838) — Run the device audit and capture matrix.
23. [#839](https://github.com/droidsam1/overreach/issues/839) — Review simulator captures against the iPhone UX guide.
24. [#841](https://github.com/droidsam1/overreach/issues/841) — Generate a short iPhone device checklist.
25. [#842](https://github.com/droidsam1/overreach/issues/842) — Add an iPhone device check report form.
26. [#843](https://github.com/droidsam1/overreach/issues/843) — Design backup records for recommendation outcomes.
27. [#891](https://github.com/droidsam1/overreach/issues/891) — Identify the rule version behind next-set recommendations.
28. [#844](https://github.com/droidsam1/overreach/issues/844) — Persist next-set outcomes with their original policy revision.
29. [#845](https://github.com/droidsam1/overreach/issues/845) — Report aggregate next-set pilot outcomes locally.
30. [#761](https://github.com/droidsam1/overreach/issues/761) — Run the coaching benchmark with Claude and deterministic scoring.
31. [#763](https://github.com/droidsam1/overreach/issues/763) — Judge coaching answers and publish benchmark results.
32. [#781](https://github.com/droidsam1/overreach/issues/781) — Run the review benchmark and publish reviewer scores.
33. [#769](https://github.com/droidsam1/overreach/issues/769) — Collect merged PR delivery metrics.
34. [#773](https://github.com/droidsam1/overreach/issues/773) — Protect the coaching manifest in Claude Code.
35. [#775](https://github.com/droidsam1/overreach/issues/775) — Check repository rules against staged changes before committing.
36. [#774](https://github.com/droidsam1/overreach/issues/774) — Run fast local checks when Claude Code stops.
37. [#776](https://github.com/droidsam1/overreach/issues/776) — Wire repository guardrails into Codex hooks.
38. [#777](https://github.com/droidsam1/overreach/issues/777) — Protect generated coaching fixtures from direct edits.
39. [#778](https://github.com/droidsam1/overreach/issues/778) — Document the repository agent hooks.
40. [#855](https://github.com/droidsam1/overreach/issues/855) — Audit and replay strength and hypertrophy recommendations.
41. [#856](https://github.com/droidsam1/overreach/issues/856) — Audit and replay running progression and plan adjustments.
42. [#857](https://github.com/droidsam1/overreach/issues/857) — Test recovery signals and strength and running explanations.

## Tracking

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

- [#858](https://github.com/droidsam1/overreach/issues/858) — Publish recommendation quality and evidence findings after #855, #856 and #857.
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
