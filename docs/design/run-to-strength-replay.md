# Run-to-strength recommendation replay

[ADR-0044](../adr/0044-rotation-after-a-recorded-run.md) describes the rotation and carry-over rules. The
first private replay used six running recordings and an accompanying strength history. The table records the
decision paths using relative order and broad timing buckets. The automated cases use synthetic dates,
exercises and run measurements.

| Case | Routine expected from the stated order | Strength observed after the run | Rotation advice at replay | Deciding condition |
| --- | --- | --- | --- | --- |
| 1 | C, lower body | C, under 24 h | No offer | Variable gaps in the preceding rotation |
| 2 | D, torso | D, under 24 h | No offer | Variable gaps in the preceding rotation |
| 3 | A, lower body | A, under 24 h | No offer | Variable gaps in the preceding rotation |
| 4 | C, lower body | C, under 24 h | No offer | Variable gaps in the preceding rotation |
| 5 | D, torso | D, 24–48 h | No offer | Repeated C in the recent sequence |
| 6 | C, lower body | None recorded within 48 h | No offer | The repeated C is still in the recent sequence |

The expected routine is inferred from the athlete's stated A → B → C → D order and the last completed slot
before the decision. Exact intent, readiness and the reason for the repeated C were unavailable. The run
export covers only selected outings, so a gap between recordings does not establish a gap in running.

At each observed start, or at the end of the 48-hour window if no lift was logged, consider only strength
sessions completed before the decision. The dated projection requires two cycles with equal local calendar
day gaps. For this historical replay, the rule only assessed a run when a projected heavy slot was due.
A missing offer leaves the observed workout's suitability unassessed.

A separate synthetic control puts the same run 20 hours before C and D with a stable projection, no previous
heavy leg bout input and unknown readiness. Before [#316](https://github.com/droidsam1/overreach/pull/316),
the rule reported close timing in both and offered a swap for C. The current rule treats close timing as
context, recommends keeping C in its planned slot and makes no offer for D.

The athlete separately described two short running blocks followed by heavy, sore legs and a completed
strength session. Timing and the linked recording were unavailable. The synthetic replay tests heavy but
functional legs and movement limitation as separate reports. The athlete's actual movement and the value of
any hypothetical advice remain unknown.

## Paired synthetic replay

Run `RunRotationReplayTests` and `TodayRotationAdjustmentTests` in OverreachCore. Include
`TodayWarmUpTests` when testing [#459](https://github.com/droidsam1/overreach/pull/459). On Windows run
`./scripts/test-core.ps1 --filter 'RunRotationReplayTests|TodayRotationAdjustmentTests|TodayWarmUpTests'`.
The full local check runs the same suites. The fixtures use past completed sessions only. All session outcomes
in these comparisons are unknown.

| Scenario and changed observation | Expected output | Observed in the fixture | Reason, evidence or heuristic |
| --- | --- | --- | --- |
| Same close run before a leg routine, torso-only routine, and torso-labelled routine with leg work. Repeat with easy, hard and unknown effort. | No rotation advice for torso-only. Assess actual leg demand. A close run alone does not move a session. | Torso-only keeps its ordinary start with no rotation explanation. Leg demands keep both easy and unknown cases. A hard run yields an optional swap on the projected day. | Exercises establish demand. Timing and effort classifications are heuristics. See `run-before-strength-carryover`. |
| Variable rest or repeated slot. Add explicit intent, then use a dated assignment for the same routine and run. | Undated work stays pending. Compare the same run when intent is known without creating a date or reordering. | No unsolicited start or adjustment in the undated cases. The explicit and dated leg cases give the same previous-load effort cap in Why. | `hybrid-rotation-intent`. |
| Compare the day before a stable projection, its projected day, an explicit assignment, a priority run and a completed lift. | Offer a session only when applicable. Explicit assignments govern. A priority run or a completed session prevents a duplicate lift suggestion. | Pending before the projected day. An offer on the projected day. The assigned torso routine takes precedence. A priority run is offered without a plan edit. A completed lift suppresses the option. | `hybrid-rotation-intent`. |
| Heavy legs with usual movement versus movement limited. Keep run and recovery the same. | Compare the effort cap with the underlying plan for functional legs. Leave leg work pending if movement is limited. | Functional heaviness can trigger the existing RPE 8 cap. Limitation routes to rest without a swap, cap or another warm-up question. | `rotation-reorder-after-run` and `localized-pain-guidance`. RPE 8 is a heuristic. |
| Focal mild pain, low pain with limited movement, worsening after settling, illness or warning signs. Pair with otherwise favourable readings and dated sessions. | Symptoms outrank normal training advice. Show the localized notice and escalate warning signs. | No ordinary rotation offer, cap or recommended workout resume. Dated entries remain visible. Warning guidance persists after rest is logged. | `localized-pain-guidance`, `readiness-reported-symptoms`, and `illness-return`. |
| A due leg lift after a run can otherwise be postponed to tomorrow. Add intervals, a long run, a race or explicit rest on that day. | Reject the conflicting move and preserve the original schedule. | The [#457](https://github.com/droidsam1/overreach/pull/457) integration fixture suppresses postponement and retains the original leg slot with the existing cap. No edit is saved. | `rotation-reorder-after-run`. Empty time still needs confirmation. |
| Compare a projected, assigned or intentionally requested leg session. Compare torso, pending, completed and safety cases, then answer normal, heavy, limited, not warmed up or skipped. | Ask when the answer can affect the decision or explanation. Stop prompting after an answer or explicit skip. Keep unknown movement unknown. | The [#459](https://github.com/droidsam1/overreach/pull/459) integration fixtures suppress the question for torso-only, pending and completed sessions and for warning symptoms. Opt-in controls feedback. Untouched and stale answers leave movement unknown. Normal, heavy and limited responses produce distinct outputs. | `hybrid-warm-up-question`. |
| Usual movement alongside unusual HRV and resting pulse. Compare a short night, a short week and incompatible, missing or stale HRV. | Preserve independent recovery signals and data quality. A usual warm-up cannot clear a separate signal. | The [#459](https://github.com/droidsam1/overreach/pull/459) integration fixtures keep the warning input comparisons and prioritized context question. With insufficient HRV input, the comparison has no outcome. | `readiness-hrv`, `readiness-input-quality`, and `hybrid-warm-up-question`. |

### Disagreements and revisions

- **No advice can be correct.** A torso-only routine and an undated pending slot give no rotation advice.
  The historical silence also leaves intent, outcomes and usefulness unknown. Added explicit-intent and
  dated controls to tell those situations apart.
- **An explanation can be useful without a proposed change.** The easy close run before a leg lift explains
  keeping the session. A hard run and a genuinely feasible destination are a candidate for a useful change.
  Neither fixture establishes athlete-reported usefulness.
- **A question can be unnecessary.** A torso-only, pending or completed session has no leg decision to change.
  The prompt fixtures check suppression. Heavy but functional legs still receive a cap in some fixtures.
  Compare this with keeping the planned effort when effort at a familiar warm-up load is also usual.
- **Remaining comparisons.** Distinguish higher effort at a familiar load from usual effort, lower effort from
  trimming accessory sets, repeated cuts from a single cut and a free-looking date from confirmed availability.
  These remain evaluation candidates. Use the [review procedure](review-rotation-suggestions.md) to record
  expected benefit, priority and accessory work actually completed, disagreements and any required revision.

## Residual-fatigue replay fixtures (#507)

`ConcurrentFatigueReplayTests` replays the cases of the single model (ADR-0059, `concurrent-residual-fatigue`) with
sessions shaped as the app stores them:

| Case | Answer |
|---|---|
| Intervals the day after 8 heavy squat sets | Conflict (`hardRunAfterHeavyLegs`); compatible two days later |
| Easy run after an upper-body day (12 sets at RPE 10) | Compatible, also on the same day |
| Long hilly run (95 min, 26 m/km descent) before a heavy leg day | Caution (`heavyLegsAfterHardRun`) |
| The same 40-minute run before a heavy leg day: habituated runner vs novice | Compatible vs caution (unaccustomed run) |
| Same-day double: legs 08:00 then intervals 18:00; intervals 07:00 then legs 08:30 | Caution with order and gap; the second also `shortGap` |

These are synthetic fixtures; a replay on private histories remains for the device review.
