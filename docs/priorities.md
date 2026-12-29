# Priorities

Take the first available issue in order. `scripts/claim-task.py --next --dry-run` reads the list on `origin/main`
and shows the next issue and why earlier issues were skipped. To reserve it in an isolated checkout, run
`scripts/claim-task.py --next --worktree`.

Use one issue link and a short summary per row. Record prerequisites as GitHub issue dependencies. When a PR
finishes a task, close the issue and update this list in the same PR. Link any remaining work to its own issue.
Keep delivery history in the relevant design document or ADR.

Reviewed 2026-12-28 against open GitHub issues and current `origin/main`. The ready queue includes implementation and
research issues with a single PR deliverable. The selector skips closed issues, GitHub umbrella issues, open blockers,
and active PR claims. Keep umbrella trackers, release operations and device validation outside the automated queue.
A merged partial PR leaves the issue eligible while it remains open.

Once the ready rows are exhausted, `--next` also takes open issues this file does not link, oldest number first.
It takes only issues opened by the repository's own people. It leaves out device check reports, issues linked in
any other section, issues labelled `question` and umbrellas. Link an issue under Deferred or Needs a person to hold
it back.

The [Garmin watch app backlog](https://github.com/droidsam1/overreach-monkey-clock/issues/1) lives in its own repository.

Order by importance: data loss and wrong advice first, then the guardrails that protect later work, outcome
definitions, diagnostics, screen checks, new coaching features, evaluation and in-app coaching tools, and last the
P2 maintenance and optional work. A row never sits above a queued blocker.

## Ready to implement

11. [#1057](https://github.com/droidsam1/overreach/issues/1057) — Show cached Garmin data without waiting for a sync.
13. [#1012](https://github.com/droidsam1/overreach/issues/1012) — Define a prospective check of coaching outcomes.
14. [#1010](https://github.com/droidsam1/overreach/issues/1010) — Recheck the 48 coaching decisions after the fixes.
15. [#1061](https://github.com/droidsam1/overreach/issues/1061) — Add the diagnostics rule to the coding standards.
16. [#730](https://github.com/droidsam1/overreach/issues/730) — Explain Today and training assessment failures.
17. [#731](https://github.com/droidsam1/overreach/issues/731) — Trace workout drafts, completion and rest alerts.
18. [#732](https://github.com/droidsam1/overreach/issues/732) — Trace plan and routine operations.
19. [#733](https://github.com/droidsam1/overreach/issues/733) — Trace History, Exercises and Trends failures.
20. [#734](https://github.com/droidsam1/overreach/issues/734) — Trace imports, backup and restore.
21. [#735](https://github.com/droidsam1/overreach/issues/735) — Trace Assistant, onboarding and settings failures.
22. [#736](https://github.com/droidsam1/overreach/issues/736) — Trace startup, store recovery and background work.
23. [#737](https://github.com/droidsam1/overreach/issues/737) — Collect safe crash and hang diagnostics with MetricKit.
24. [#738](https://github.com/droidsam1/overreach/issues/738) — Audit diagnostic coverage and validate a signed IPA.
25. [#837](https://github.com/droidsam1/overreach/issues/837) — Audit accessibility on seeded main screens.
26. [#838](https://github.com/droidsam1/overreach/issues/838) — Run the device audit and capture matrix.
27. [#839](https://github.com/droidsam1/overreach/issues/839) — Review simulator captures against the iPhone UX guide.
28. [#1027](https://github.com/droidsam1/overreach/issues/1027) — Map lifting guidance to evidence and actual app decisions.
29. [#1039](https://github.com/droidsam1/overreach/issues/1039) — Account for weekly variants in the muscle dose preview.
30. [#1013](https://github.com/droidsam1/overreach/issues/1013) — Compare recovery readings after runs and leg training.
31. [#1014](https://github.com/droidsam1/overreach/issues/1014) — Compare pre-session signals with later lifting performance.
32. [#1015](https://github.com/droidsam1/overreach/issues/1015) — Compare pre-run signals with later running performance.
33. [#1016](https://github.com/droidsam1/overreach/issues/1016) — Show personal recovery observations with their limits.
34. [#1017](https://github.com/droidsam1/overreach/issues/1017) — Compare muscle volume and performance across matched blocks.
35. [#1018](https://github.com/droidsam1/overreach/issues/1018) — Compare performance before and after repeated deloads.
36. [#1019](https://github.com/droidsam1/overreach/issues/1019) — Show muscle dose and performance side by side.
37. [#1020](https://github.com/droidsam1/overreach/issues/1020) — Preview one reversible change to weekly muscle volume.
38. [#1021](https://github.com/droidsam1/overreach/issues/1021) — Let an athlete try and undo one volume change.
39. [#1022](https://github.com/droidsam1/overreach/issues/1022) — Review a volume experiment against its original aim.
40. [#1023](https://github.com/droidsam1/overreach/issues/1023) — Measure performance after different run and lift pairings.
41. [#1024](https://github.com/droidsam1/overreach/issues/1024) — Distinguish power, maximal strength and size in hybrid scheduling.
42. [#1025](https://github.com/droidsam1/overreach/issues/1025) — Compare the weekly cost of moving a key hybrid session.
43. [#1026](https://github.com/droidsam1/overreach/issues/1026) — Explain hybrid trade-offs before confirming a revised week.
44. [#1028](https://github.com/droidsam1/overreach/issues/1028) — Add reviewed movement details for a small exercise set.
45. [#1029](https://github.com/droidsam1/overreach/issues/1029) — Give lifters practical technique cues for reviewed exercises.
46. [#1030](https://github.com/droidsam1/overreach/issues/1030) — Expose the same technique guidance during a set.
47. [#1031](https://github.com/droidsam1/overreach/issues/1031) — Record whether a set used a different execution standard.
48. [#1032](https://github.com/droidsam1/overreach/issues/1032) — Keep changed technique from driving progression.
49. [#1033](https://github.com/droidsam1/overreach/issues/1033) — Let athletes mark a changed range of motion in the log.
50. [#1034](https://github.com/droidsam1/overreach/issues/1034) — Review substitute exercises beyond bench press and push-ups.
51. [#1035](https://github.com/droidsam1/overreach/issues/1035) — Rank reviewed exercise alternatives by purpose and feasibility.
52. [#1036](https://github.com/droidsam1/overreach/issues/1036) — Compare effort targets by exercise, goal and fatigue.
53. [#1037](https://github.com/droidsam1/overreach/issues/1037) — Use one effort policy for automatic lifting targets.
54. [#1038](https://github.com/droidsam1/overreach/issues/1038) — Carry the selected effort target through preview and logging.
55. [#1046](https://github.com/droidsam1/overreach/issues/1046) — Report longitudinal outcomes locally from existing records.
56. [#763](https://github.com/droidsam1/overreach/issues/763) — Judge coaching answers and publish benchmark results.
57. [#929](https://github.com/droidsam1/overreach/issues/929) — Score local models on the coaching benchmark.
58. [#781](https://github.com/droidsam1/overreach/issues/781) — Run the review benchmark and publish reviewer scores.
59. [#783](https://github.com/droidsam1/overreach/issues/783) — Gate coaching changes on deterministic eval cases.
60. [#784](https://github.com/droidsam1/overreach/issues/784) — Publish weekly coaching evaluation artifacts.
61. [#850](https://github.com/droidsam1/overreach/issues/850) — Compare free and guided coaching workflows.
62. [#789](https://github.com/droidsam1/overreach/issues/789) — Define the in-app coaching tool workflow in an ADR.
63. [#790](https://github.com/droidsam1/overreach/issues/790) — Expose shared coaching operations in OverreachCore.
64. [#791](https://github.com/droidsam1/overreach/issues/791) — Add tool-call support to approved providers.
65. [#792](https://github.com/droidsam1/overreach/issues/792) — Connect the Assistant to the coaching tool flow.
66. [#793](https://github.com/droidsam1/overreach/issues/793) — Replay coaching provider responses offline.
67. [#771](https://github.com/droidsam1/overreach/issues/771) — Join local agent usage to merged PRs.
68. [#772](https://github.com/droidsam1/overreach/issues/772) — Publish measured delivery outcomes in the README.
69. [#786](https://github.com/droidsam1/overreach/issues/786) — Compare models using coaching and review scores.
70. [#788](https://github.com/droidsam1/overreach/issues/788) — Apply approved model choices to ship-next.
71. [#1063](https://github.com/droidsam1/overreach/issues/1063) — Show stalled claims in the claim script.
72. [#1062](https://github.com/droidsam1/overreach/issues/1062) — Make ship-next-batch usable without Codex models.
73. [#1058](https://github.com/droidsam1/overreach/issues/1058) — Move device-only choices behind one tested store.
74. [#1040](https://github.com/droidsam1/overreach/issues/1040) — Preview a specialization block within the current schedule.
75. [#1041](https://github.com/droidsam1/overreach/issues/1041) — Define when advanced set methods are appropriate.
76. [#1042](https://github.com/droidsam1/overreach/issues/1042) — Explain optional set techniques without inflating progression.
77. [#1043](https://github.com/droidsam1/overreach/issues/1043) — Explain progress and consistency after an interrupted week.
78. [#1044](https://github.com/droidsam1/overreach/issues/1044) — Add optional fuelling education for hybrid training.
79. [#1045](https://github.com/droidsam1/overreach/issues/1045) — Explain running intensity and taper reviews in context.
80. [#1047](https://github.com/droidsam1/overreach/issues/1047) — Backtest a bounded recovery setting without changing advice.
81. [#1048](https://github.com/droidsam1/overreach/issues/1048) — Check the new coaching paths together on hybrid histories.
82. [#1103](https://github.com/droidsam1/overreach/issues/1103) — Log period days and daily cycle symptoms.
83. [#1104](https://github.com/droidsam1/overreach/issues/1104) — Pause cycle predictions for pregnancy, postpartum and hormonal contraception.
84. [#1105](https://github.com/droidsam1/overreach/issues/1105) — Predict the next period as a date range and score it.
85. [#1106](https://github.com/droidsam1/overreach/issues/1106) — Summarise cycle regularity and add referral notes.
86. [#1107](https://github.com/droidsam1/overreach/issues/1107) — Show a cycle screen with history, estimate and next-period range.
87. [#1108](https://github.com/droidsam1/overreach/issues/1108) — Describe each cycle phase with its evidence level.
88. [#1109](https://github.com/droidsam1/overreach/issues/1109) — Offer session options from today's symptoms.
89. [#1110](https://github.com/droidsam1/overreach/issues/1110) — Place the luteal boundary from logged LH tests.
90. [#1111](https://github.com/droidsam1/overreach/issues/1111) — Detect the luteal temperature rise after the fact.
91. [#1112](https://github.com/droidsam1/overreach/issues/1112) — Compare lifting and running across cycle windows.
92. [#1113](https://github.com/droidsam1/overreach/issues/1113) — Show personal cycle observations for recovery and symptoms.
93. [#1114](https://github.com/droidsam1/overreach/issues/1114) — Add practical cycle notes for heat, race week and fuelling.
94. [#1115](https://github.com/droidsam1/overreach/issues/1115) — Include the cycle log in reports and Ask AI on opt-in.
95. [#1117](https://github.com/droidsam1/overreach/issues/1117) — Show an estimated fertile window from logged LH tests.
96. [#1118](https://github.com/droidsam1/overreach/issues/1118) — Offer a neuromuscular warm-up to reduce lower-limb injuries.

## Tracking

- [#1102](https://github.com/droidsam1/overreach/issues/1102) — Cycle tracking for female athletes (ADR-0078, ADR-0079).
- [#1004](https://github.com/droidsam1/overreach/issues/1004) — Personal training guidance, hybrid scheduling and outcome checks.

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

Decisions on personal settings follow ADR-0058. Queue these only after explicit approval in the ADR.

- [#1051](https://github.com/droidsam1/overreach/issues/1051) — Resolve the approved setting within its safety bounds.
- [#1052](https://github.com/droidsam1/overreach/issues/1052) — Offer opt-in, explanation and reset on device.

- [#625](https://github.com/droidsam1/overreach/issues/625) — Evaluate lightweight agents for PR exceptions once enough sessions using the new merge procedure have been measured.
- [#660](https://github.com/droidsam1/overreach/issues/660) — Keep running reference bands deferred. The #706 audit found no source that clears population, timing, provenance and reuse requirements; reopen only after a source and supported cells are approved.

## Needs a person or an iPhone

Agents can prepare these but not finish them.

- [#1049](https://github.com/droidsam1/overreach/issues/1049) — Run the longitudinal pilot on consented histories.
- [#1050](https://github.com/droidsam1/overreach/issues/1050) — Decide whether the pilot supports one opt-in setting.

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
