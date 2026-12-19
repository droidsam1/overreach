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

1. [#808](https://github.com/droidsam1/overreach/issues/808) — Extract Today readiness, recovery and movement presentation.
2. [#809](https://github.com/droidsam1/overreach/issues/809) — Extract Today rotation and strength choices.
3. [#810](https://github.com/droidsam1/overreach/issues/810) — Extract Today week review, running plan and deload actions.
4. [#811](https://github.com/droidsam1/overreach/issues/811) — Extract Today dashboard decisions and check-in presentation.
5. [#812](https://github.com/droidsam1/overreach/issues/812) — Extract workout draft data and set editing.
6. [#813](https://github.com/droidsam1/overreach/issues/813) — Extract workout setup, progression choice and exercise preparation.
7. [#814](https://github.com/droidsam1/overreach/issues/814) — Extract workout equipment editing and draft recovery.
8. [#815](https://github.com/droidsam1/overreach/issues/815) — Extract Plan running and hybrid calendar extensions.
9. [#816](https://github.com/droidsam1/overreach/issues/816) — Extract Plan display rows, recovery and replanning.
10. [#817](https://github.com/droidsam1/overreach/issues/817) — Extract Today view prompts and deload sections.
11. [#818](https://github.com/droidsam1/overreach/issues/818) — Extract Today view options and navigation sections.
12. [#837](https://github.com/droidsam1/overreach/issues/837) — Audit accessibility on seeded main screens.
13. [#838](https://github.com/droidsam1/overreach/issues/838) — Run the device audit and capture matrix.
14. [#839](https://github.com/droidsam1/overreach/issues/839) — Review simulator captures against the iPhone UX guide.
15. [#840](https://github.com/droidsam1/overreach/issues/840) — Restore the frozen v1 backup into SwiftData.
16. [#841](https://github.com/droidsam1/overreach/issues/841) — Generate a short iPhone device checklist.
17. [#842](https://github.com/droidsam1/overreach/issues/842) — Add an iPhone device check report form.
18. [#843](https://github.com/droidsam1/overreach/issues/843) — Design backup records for recommendation outcomes.
19. [#845](https://github.com/droidsam1/overreach/issues/845) — Report aggregate next-set pilot outcomes locally.
20. [#761](https://github.com/droidsam1/overreach/issues/761) — Run the coaching benchmark with Claude and deterministic scoring.
21. [#763](https://github.com/droidsam1/overreach/issues/763) — Judge coaching answers and publish benchmark results.
22. [#779](https://github.com/droidsam1/overreach/issues/779) — Build synthetic cases and clean controls for the review benchmark.
23. [#781](https://github.com/droidsam1/overreach/issues/781) — Run the review benchmark and publish reviewer scores.

## Tracking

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
- [#576](https://github.com/droidsam1/overreach/issues/576) — Strength and recovery evidence follow-ups; implementation
  tasks are queued through its child issues.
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

- [#844](https://github.com/droidsam1/overreach/issues/844) — Persist next-set outcomes after the owner chooses the recording default in #836.
- [#724](https://github.com/droidsam1/overreach/issues/724) — Waiting for the owner to decide whether to start diagnostics now.
- [#768](https://github.com/droidsam1/overreach/issues/768) — In-app coaching waits for coaching benchmark results (#763).
- [#789](https://github.com/droidsam1/overreach/issues/789) — In-app coaching waits for coaching benchmark results (#763).
- [#790](https://github.com/droidsam1/overreach/issues/790) — In-app coaching waits for coaching benchmark results (#763).
- [#791](https://github.com/droidsam1/overreach/issues/791) — In-app coaching waits for coaching benchmark results (#763).
- [#792](https://github.com/droidsam1/overreach/issues/792) — In-app coaching waits for coaching benchmark results (#763).
- [#793](https://github.com/droidsam1/overreach/issues/793) — In-app coaching waits for coaching benchmark results (#763).
- [#794](https://github.com/droidsam1/overreach/issues/794) — In-app coaching waits for coaching benchmark results (#763).
- [#785](https://github.com/droidsam1/overreach/issues/785) — Model comparison and routing wait for benchmark scores (#763 and #781).
- [#786](https://github.com/droidsam1/overreach/issues/786) — Model comparison and routing wait for benchmark scores (#763 and #781).
- [#787](https://github.com/droidsam1/overreach/issues/787) — Model comparison and routing wait for benchmark scores (#763 and #781).
- [#788](https://github.com/droidsam1/overreach/issues/788) — Model comparison and routing wait for benchmark scores (#763 and #781).
- [#773](https://github.com/droidsam1/overreach/issues/773) — CI, `check-local.py` and the review gate already cover these rules.
  Revisit agent hooks after PR #807 has merged and the review gate has been used.
- [#774](https://github.com/droidsam1/overreach/issues/774) — CI, `check-local.py` and the review gate already cover these rules.
  Revisit agent hooks after PR #807 has merged and the review gate has been used.
- [#775](https://github.com/droidsam1/overreach/issues/775) — CI, `check-local.py` and the review gate already cover these rules.
  Revisit agent hooks after PR #807 has merged and the review gate has been used.
- [#776](https://github.com/droidsam1/overreach/issues/776) — CI, `check-local.py` and the review gate already cover these rules.
  Revisit agent hooks after PR #807 has merged and the review gate has been used.
- [#777](https://github.com/droidsam1/overreach/issues/777) — CI, `check-local.py` and the review gate already cover these rules.
  Revisit agent hooks after PR #807 has merged and the review gate has been used.
- [#778](https://github.com/droidsam1/overreach/issues/778) — CI, `check-local.py` and the review gate already cover these rules.
  Revisit agent hooks after PR #807 has merged and the review gate has been used.
- [#769](https://github.com/droidsam1/overreach/issues/769) — Delivery metrics and README work wait for the owner decision in #770.
- [#770](https://github.com/droidsam1/overreach/issues/770) — Delivery metrics and README work wait for the owner decision in #770.
- [#771](https://github.com/droidsam1/overreach/issues/771) — Delivery metrics and README work wait for the owner decision in #770.
- [#772](https://github.com/droidsam1/overreach/issues/772) — Delivery metrics and README work wait for the owner decision in #770.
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
