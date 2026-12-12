# Priorities

Take the first available issue in order. `scripts/claim-task.py --next --dry-run` reads the list on `origin/main`
and shows the next issue and why earlier issues were skipped. To reserve it in an isolated checkout, run
`scripts/claim-task.py --next --worktree`.

Use one issue link and a short summary per row. Record prerequisites as GitHub issue dependencies. When a PR
finishes a task, close the issue and update this list in the same PR. Link any remaining work to its own issue.
Keep delivery history in the relevant design document or ADR.

Reviewed 2026-12-12. Fix daily decisions, accessibility and planning first, then improve plan exchange. The Garmin Wake
research tasks follow in dependency order. Hardware spikes require access to a Forerunner 265.

## Ready to implement

1. [#546](https://github.com/droidsam1/overreach/issues/546) — Localize the Apple Health warning in Today and honor dismissal.
2. [#631](https://github.com/droidsam1/overreach/issues/631) — Restore contrast to Garmin setup step numbers in dark mode.
3. [#492](https://github.com/droidsam1/overreach/issues/492) — Place required runs before optional runs when slots are scarce.
4. [#493](https://github.com/droidsam1/overreach/issues/493) — Respect projected strength rotation when moving a run from Today.
5. [#545](https://github.com/droidsam1/overreach/issues/545) — Distinguish planned, optional, completed, missed and rest days in the week strip.
6. [#491](https://github.com/droidsam1/overreach/issues/491) — Fit distance-based intervals to the adjusted session total.
7. [#632](https://github.com/droidsam1/overreach/issues/632) — Keep the next actionable session visible in Plan.
8. [#635](https://github.com/droidsam1/overreach/issues/635) — Capture a repeatable visual baseline for the iPhone flows.
9. [#634](https://github.com/droidsam1/overreach/issues/634) — Align error and retry patterns in Today, Plan and Recovery.
10. [#584](https://github.com/droidsam1/overreach/issues/584) — Offer an optional easy return after a confirmed marathon.
11. [#587](https://github.com/droidsam1/overreach/issues/587) — Compare effort across confirmed repeat easy runs, opt-in.
12. [#540](https://github.com/droidsam1/overreach/issues/540) — Open Overreach plan files directly in the import preview.
13. [#541](https://github.com/droidsam1/overreach/issues/541) — Open the plan preview from a copied reply or Shortcut.
14. [#633](https://github.com/droidsam1/overreach/issues/633) — Make report sharing and plan import independently discoverable.
15. [#542](https://github.com/droidsam1/overreach/issues/542) — Provide agent-friendly plan validation and packaging using the shared CLI contract.
16. [#474](https://github.com/droidsam1/overreach/issues/474) — Package portable evidence-based coaching skills and orchestration.
17. [#478](https://github.com/droidsam1/overreach/issues/478) — Benchmark coaching workflows using synthetic evaluations.
18. [#480](https://github.com/droidsam1/overreach/issues/480) — Verify and document the end-to-end hybrid coaching workflow.
19. [#483](https://github.com/droidsam1/overreach/issues/483) — Add measurable skill goals and progression.
20. [#500](https://github.com/droidsam1/overreach/issues/500) — Use environmental conditions to advise and compare runs.
21. [#598](https://github.com/droidsam1/overreach/issues/598) — Garmin Wake S01 — Audit prior art and open-source implementations.
22. [#599](https://github.com/droidsam1/overreach/issues/599) — Garmin Wake S02 — Establish Connect IQ and Forerunner 265 capabilities.
23. [#608](https://github.com/droidsam1/overreach/issues/608) — Garmin Wake S11 — Review sleep and circadian evidence.
24. [#600](https://github.com/droidsam1/overreach/issues/600) — Garmin Wake S03 — Measure background scheduling.
25. [#601](https://github.com/droidsam1/overreach/issues/601) — Garmin Wake S04 — Test background alert mechanisms.
26. [#602](https://github.com/droidsam1/overreach/issues/602) — Garmin Wake S05 — Test sleep mode and Do Not Disturb behavior.
27. [#603](https://github.com/droidsam1/overreach/issues/603) — Garmin Wake S06 — Probe available biomarker history.
28. [#604](https://github.com/droidsam1/overreach/issues/604) — Garmin Wake S07 — Measure battery and native sleep tracking interference.
29. [#605](https://github.com/droidsam1/overreach/issues/605) — Garmin Wake S08 — Test persistence and lifecycle failure modes.
30. [#606](https://github.com/droidsam1/overreach/issues/606) — Garmin Wake S09 — Compare feasible wake architectures.
31. [#607](https://github.com/droidsam1/overreach/issues/607) — Garmin Wake S10 — Prototype optional Overreach transport.
32. [#609](https://github.com/droidsam1/overreach/issues/609) — Garmin Wake S12 — Implement and replay a portable offline wake policy.
33. [#610](https://github.com/droidsam1/overreach/issues/610) — Garmin Wake S13 — Validate the integrated prototype on real hardware.
34. [#611](https://github.com/droidsam1/overreach/issues/611) — Garmin Wake S14 — Check distribution and publication feasibility.
35. [#479](https://github.com/droidsam1/overreach/issues/479) — Evaluate and build an optional least-privilege MCP adapter over the shared CLI contract.
36. [#662](https://github.com/droidsam1/overreach/issues/662) — Research safe, valid peer comparisons for strength and running (Progress epic).

## Tracking

- [#576](https://github.com/droidsam1/overreach/issues/576) — Strength and recovery evidence follow-ups.
- [#597](https://github.com/droidsam1/overreach/issues/597) — Sleep & Circadian Intelligence research epic.
- [#656](https://github.com/droidsam1/overreach/issues/656) — Progress redesign, personal coaching and evidence-based athlete benchmarks.
- [#472](https://github.com/droidsam1/overreach/issues/472) — Model-independent coaching epic.
- [#90](https://github.com/droidsam1/overreach/issues/90) — UX design reference. Device follow-up is listed below.
- [#508](https://github.com/droidsam1/overreach/issues/508) — Running intensity delivery tracker. Sharing shipped in
  PR 570. Device checks are listed below.
- [#506](https://github.com/droidsam1/overreach/issues/506) — Week re-planning delivery tracker. Planner, Today and Plan
  integration, and residual-fatigue placement have shipped.
- [#380](https://github.com/droidsam1/overreach/issues/380) — Muscle balance delivery tracker. The Plan device check
  is listed below.
- [#556](https://github.com/droidsam1/overreach/issues/556) and [#557](https://github.com/droidsam1/overreach/issues/557)
  remain open on GitHub after PRs 594 and 595 shipped their workout flows.

## Deferred

- [#625](https://github.com/droidsam1/overreach/issues/625) — Evaluate lightweight agents for PR exceptions once
  enough sessions using the new merge procedure have been measured.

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
