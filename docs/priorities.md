# Priorities

Take the first available issue in order. `scripts/claim-task.py --next --dry-run` reads the list on `origin/main`
and shows the next issue and why earlier issues were skipped. To reserve it in an isolated checkout, run
`scripts/claim-task.py --next --worktree`.

Use one issue link and a short summary per row. Record prerequisites as GitHub issue dependencies. When a PR
finishes a task, close the issue and update this list in the same PR. Link any remaining work to its own issue.
Keep delivery history in the relevant design document or ADR.

Reviewed 2026-12-27 against open GitHub issues and current `origin/main`. The ready queue includes implementation and
research issues with a single PR deliverable. The selector skips closed issues, GitHub umbrella issues, open blockers,
and active PR claims. Keep umbrella trackers, release operations and device validation outside the automated queue.
A merged partial PR leaves the issue eligible while it remains open.

Once the ready rows are exhausted, `--next` also takes open issues this file does not link, oldest number first.
It takes only issues opened by the repository's own people. It leaves out device check reports, issues linked in
any other section, issues labelled `question` and umbrellas. Link an issue under Deferred or Needs a person to hold
it back.

The [Garmin watch app backlog](https://github.com/droidsam1/overreach-monkey-clock/issues/1) lives in its own repository.

## Ready to implement

1. [#962](https://github.com/droidsam1/overreach/issues/962) — Show which signals changed the action and which HRV readings were usable.
2. [#964](https://github.com/droidsam1/overreach/issues/964) — Explain an easy run window without inferring fresh legs.
3. [#837](https://github.com/droidsam1/overreach/issues/837) — Audit accessibility on seeded main screens.
4. [#838](https://github.com/droidsam1/overreach/issues/838) — Run the device audit and capture matrix.
5. [#839](https://github.com/droidsam1/overreach/issues/839) — Review simulator captures against the iPhone UX guide.
6. [#763](https://github.com/droidsam1/overreach/issues/763) — Judge coaching answers and publish benchmark results.
7. [#929](https://github.com/droidsam1/overreach/issues/929) — Score local models on the coaching benchmark.
8. [#781](https://github.com/droidsam1/overreach/issues/781) — Run the review benchmark and publish reviewer scores.
9. [#783](https://github.com/droidsam1/overreach/issues/783) — Gate coaching changes on deterministic eval cases.
10. [#784](https://github.com/droidsam1/overreach/issues/784) — Publish weekly coaching evaluation artifacts.
11. [#850](https://github.com/droidsam1/overreach/issues/850) — Compare free and guided coaching workflows.
12. [#786](https://github.com/droidsam1/overreach/issues/786) — Compare models using coaching and review scores.
13. [#788](https://github.com/droidsam1/overreach/issues/788) — Apply approved model choices to ship-next.
14. [#789](https://github.com/droidsam1/overreach/issues/789) — Define the in-app coaching tool workflow in an ADR.
15. [#790](https://github.com/droidsam1/overreach/issues/790) — Expose shared coaching operations in OverreachCore.
16. [#791](https://github.com/droidsam1/overreach/issues/791) — Add tool-call support to approved providers.
17. [#792](https://github.com/droidsam1/overreach/issues/792) — Connect the Assistant to the coaching tool flow.
18. [#793](https://github.com/droidsam1/overreach/issues/793) — Replay coaching provider responses offline.
19. [#771](https://github.com/droidsam1/overreach/issues/771) — Join local agent usage to merged PRs.
20. [#772](https://github.com/droidsam1/overreach/issues/772) — Publish measured delivery outcomes in the README.
21. [#862](https://github.com/droidsam1/overreach/issues/862) — Design how cycling and swimming affect recommendations.
22. [#725](https://github.com/droidsam1/overreach/issues/725) — Define and persist the local diagnostic journal.
23. [#726](https://github.com/droidsam1/overreach/issues/726) — Preview and share diagnostics from Settings.
24. [#727](https://github.com/droidsam1/overreach/issues/727) — Explain weather forecast and setup failures.
25. [#728](https://github.com/droidsam1/overreach/issues/728) — Trace Garmin sync and credential failures.
26. [#729](https://github.com/droidsam1/overreach/issues/729) — Trace Apple Health reads, writes and permissions.
27. [#730](https://github.com/droidsam1/overreach/issues/730) — Explain Today and training assessment failures.
28. [#731](https://github.com/droidsam1/overreach/issues/731) — Trace workout drafts, completion and rest alerts.
29. [#732](https://github.com/droidsam1/overreach/issues/732) — Trace plan and routine operations.
30. [#733](https://github.com/droidsam1/overreach/issues/733) — Trace History, Exercises and Trends failures.
31. [#734](https://github.com/droidsam1/overreach/issues/734) — Trace imports, backup and restore.
32. [#735](https://github.com/droidsam1/overreach/issues/735) — Trace Assistant, onboarding and settings failures.
33. [#736](https://github.com/droidsam1/overreach/issues/736) — Trace startup, store recovery and background work.
34. [#737](https://github.com/droidsam1/overreach/issues/737) — Collect safe crash and hang diagnostics with MetricKit.
35. [#738](https://github.com/droidsam1/overreach/issues/738) — Audit diagnostic coverage and validate a signed IPA.

## Tracking

- [#924](https://github.com/droidsam1/overreach/issues/924) — Chat with a model server the user runs (ADR-0074).
- [#887](https://github.com/droidsam1/overreach/issues/887) — Training decision reliability and recommendation provenance.
- [#869](https://github.com/droidsam1/overreach/issues/869) — Cross-screen consistency for training facts and markers.

- [#724](https://github.com/droidsam1/overreach/issues/724) — Local diagnostics epic; its children are queued above.

- [#836](https://github.com/droidsam1/overreach/issues/836) — Product validation through CI, local replay and iPhone checks.

- [#587](https://github.com/droidsam1/overreach/issues/587) — Repeat easy run comparison shipped in #627.
- [#380](https://github.com/droidsam1/overreach/issues/380) — Muscle balance alerts shipped in #388.

- [#472](https://github.com/droidsam1/overreach/issues/472) — Model-independent coaching epic.
- [#90](https://github.com/droidsam1/overreach/issues/90) — UX design reference. Device follow-up is listed below.
- [#506](https://github.com/droidsam1/overreach/issues/506) — Week re-planning delivery tracker. Planner, Today and Plan
  integration, and residual-fatigue placement have shipped.
- [#656](https://github.com/droidsam1/overreach/issues/656) — Progress redesign and benchmark epic. The remaining
  reference bands are deferred in #660.
- [#576](https://github.com/droidsam1/overreach/issues/576) — Strength, running and recovery evidence follow-ups. See the
  [recommendation review plan](coaching-evals.md#recommendation-quality-reviews) for the comparison experiments.

- [#805](https://github.com/droidsam1/overreach/issues/805) — Track the Swift presentation and view splits.
- [#765](https://github.com/droidsam1/overreach/issues/765) — Track agent delivery metrics and repository guardrails.
- [#766](https://github.com/droidsam1/overreach/issues/766) — Track the review benchmark and case approval.
- [#767](https://github.com/droidsam1/overreach/issues/767) — Track coaching evaluation and model selection.
- [#768](https://github.com/droidsam1/overreach/issues/768) — Track in-app coaching tools, consent and offline replay.

## Deferred

- [#625](https://github.com/droidsam1/overreach/issues/625) — Evaluate lightweight agents for PR exceptions once enough sessions using the new merge procedure have been measured.
- [#660](https://github.com/droidsam1/overreach/issues/660) — Keep running reference bands deferred. The #706 audit found no source that clears population, timing, provenance and reuse requirements; reopen only after a source and supported cells are approved.

## Needs a person or an iPhone

Agents can prepare these but not finish them.

- Validate the Garmin action labels on a device (shipped in #714) — [#672](https://github.com/droidsam1/overreach/issues/672).
- Approve the seeded review benchmark cases — [#780](https://github.com/droidsam1/overreach/issues/780).
- Approve the coaching CI model and spending policy — [#782](https://github.com/droidsam1/overreach/issues/782).
- Approve the model comparison budget and settings — [#785](https://github.com/droidsam1/overreach/issues/785).
- Approve the model table for ship-next — [#787](https://github.com/droidsam1/overreach/issues/787).
- Check weather advice with a real OpenWeather key on a signed iPhone (shipped in #699) — [#500](https://github.com/droidsam1/overreach/issues/500).
- Open a `.overreach` file from Files on an iPhone (shipped in #678) — [#540](https://github.com/droidsam1/overreach/issues/540).
- Check exercise replacement on a device (shipped in #594) — [#556](https://github.com/droidsam1/overreach/issues/556).
- Check the load adjustment flow on a device (shipped in #595) — [#557](https://github.com/droidsam1/overreach/issues/557).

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
- Real-device review — [#21](https://github.com/droidsam1/overreach/issues/21). Compare the Today decision,
  access to recovery and everyday movement details (#125), and Plan scheduling. Compare the time and taps
  to find a Garmin run and a prior lift in History (#92). Time the active logger
  one-handed (#93). Use the [iPhone UX guide](design/iphone-ux.md#repeatable-beforeafter-check)
  to record large text, VoiceOver and before/after timings, including the Visual Today cards
  (pending on a device). Revisit tab placement with those
  observations.
- Close the UI consistency epic [#247](https://github.com/droidsam1/overreach/issues/247) once its issues are done:
  before screenshots (light and dark) need a Mac and simulator and are deferred, they do not block the issues; the
  owner approves the Train and Plan layouts on the design canvas. The audit is in
  [ui-consistency-audit.md](design/ui-consistency-audit.md), with the latest findings in the
  [UX and UI consistency follow-up](design/ux-consistency-follow-up.md).
- Release v0.1.0 and the beta guide — [#22](https://github.com/droidsam1/overreach/issues/22).
