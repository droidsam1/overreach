# Progression engine

Status: implemented for v0.1 training signals (`ProgressionTargets`, `StallDetection`, `DeloadAdvisor`);
recovery signals join in v0.2 (phase 2). Evidence for every rule: `docs/evidence.md` (ADR-0012). Lives in `OverreachCore/Analytics` as pure,
deterministic functions with tests. Every output carries the reasons behind it.

## Goals

1. **Next targets:** for each exercise in today's session, propose weight × reps (and RPE) from the history and
   the exercise's progression scheme.
2. **Stall detection:** notice when an exercise stops progressing and suggest how to get moving again.
3. **Deload proposals:** recommend a deload when the whole context says so — training history in v0.1;
   plus HRV, resting HR, sleep, stress and sickness in v0.2.

## Progression schemes (per exercise, user-selectable, with a default)

| Scheme | Rule | Typical use |
| --- | --- | --- |
| Double progression (default) | Rep range, e.g. 3×8–12. When every working set hits the top of the range at RPE ≤ target, add weight (smallest increment for the equipment) and restart at the bottom. | Hypertrophy, accessories |
| Linear load | Fixed sets × reps. If all reps are completed at RPE ≤ target, add the increment next session; after 2 failures, repeat; after 3, reset −10 %. | Novice/strength main lifts |
| Rep cycle (wave) | Cycle through blocks, e.g. 12 → 8 → 5 reps, raising the load each block; restart the cycle a little heavier. | Intermediate main lifts |
| RPE-based (autoregulated) | Target reps @ RPE. Next load comes from the estimated 1RM and the RPE table (e.g. 5 @ 8 ≈ 81 % e1RM). | Advanced, fluctuating recovery |

Each exercise has an increment in Settings. Equipment supplies its default. Double progression holds reps on
sets logged to failure or above the target effort tolerance. A jump that raises estimated demand by more than
5% even at the bottom of the range holds the current load. For unavailable loads, see
[ADR-0050](../adr/0050-strength-targets-for-available-equipment.md).

## Choosing a progression after the first session

With no per-exercise settings and one usable exposure in the logger's history window, Train prefills the last
straight working sets as today's starting point. This works when adding the exercise by hand or starting a
routine saved from History. A specific routine prescription takes priority. The entry point is next to the
exercise target and appears before editing or completing sets. The sheet shows the previous work and previews
today's sets and effort before the user chooses. Closing keeps the prefilled sets. Choosing updates them
and saves the method with the exercise. The exercise settings screen can change the scheme or reset it.
The app uses contextual choices, short action labels and a dismissible sheet.
[Apple HIG: Layout](https://developer.apple.com/design/human-interface-guidelines/layout) ·
[Apple HIG: Writing](https://developer.apple.com/design/human-interface-guidelines/writing)

| Choice | Starting rule | Example after 4 × 8 at 100 kg, all sets at RPE 8, 2.5 kg steps |
| --- | --- | --- |
| Add reps first (double progression) | Preserve working-set count. Use the lowest logged rep count as the floor and two above the highest as the ceiling. Add a rep per set while there is room, then progress weight at the top. | 4 × 9 at 100 kg, building toward 4 × 10. |
| Add weight at fixed reps (linear load) | For uniform sets and a positive equipment step of at most 5%, keep reps fixed and add one step when effort allows. | 4 × 8 at 102.5 kg. |
| Alternate heavy and light sessions (rep cycle) | For uniform sets of 4–10 reps, cycle through reps +2, baseline reps and reps −2. Show it when logged effort supports an estimate and the first heavier step is possible. | 4 × 6 at 105 kg, then a lighter 10-rep exposure if effort allows. |

The presets cover up to ten comparable straight working sets at one load. Rep counts may differ by up to
three for the rep-range preset. A mixed-load session can repeat its exact sets. Warm-ups, drop sets and exercise
entries excluded from progression do not contribute. If any set lacks valid effort or exceeds the target RPE,
or was logged to failure, the chosen preset starts from the last performance and explains how effort can guide
the next session. The estimate-based cycle additionally requires RPE 6 or above on each set. For presets
chosen in Train, load increases are capped at 5% for fixed-rep and double progression and 10% for the cycle.
These caps and the selected rep bounds are heuristics. With further history and no saved choice, the
regular exercise default is used.

Linear **load progression** raises the weight at fixed reps between successful sessions. Linear
**periodization** changes volume and intensity in successive phases. Undulating periodization varies them
more often, typically by workout or week. The exercise-level rep cycle is a way to introduce that variation.
Multi-week block periodization and goal-specific programming belong in Plan. For a fixed rep target with a load
estimated from effort, the existing RPE-based scheme is available in exercise settings. See the [evidence
register](../evidence.md#progression-engine) for effect sizes, sources and the basis for the starting rules.

## Adjusting sets during the workout (proposed)

First implementation: [#471](https://github.com/droidsam1/overreach/pull/471), covering
[#467](https://github.com/droidsam1/overreach/issues/467). It offers an explicit change to the next pending
set only. Automatic changes and applying a change to all remaining sets remain later work.

Train already prefills work from `ProgressionTargets` and starts the rest timer when `WorkoutModel` completes
a working set. Recording effort gives the athlete a way to recalibrate the next set during that rest. The
starting target comes from the current routine, equipment and any lighter-day limits. The effective target
for a pending set can then reflect what the athlete just logged.

### First delivery

Offer a suggestion for the **next pending working set** of the same exercise. Start with straight sets of
reps at a known positive external load and a submaximal target of RPE 6–9. Use the planned reps and effort
for each set. Evaluate the latest set when its logged load matches its effective target. A rep shortfall at
that load can trigger a reduction even when effort is blank. For a pair to qualify, the two adjacent working
sets must be completed in order at the same prescribed load and reps, with the same effort target and
explicitly logged effort. Compare them only with a next set that shares that prescription. A missing or copied
rating or a change to the prescription breaks the pair.

Check in this order.

| Latest completed work | Suggested response |
| --- | --- |
| RPE 10, RPE at least 2 points above target, or reps short at the prescribed load | Offer a reduction immediately. Prioritize a reduction over a rest cue. |
| Two comparable sets each more than 1 RPE point above target | Offer a reduction. |
| One set more than 1 point above target, short of the immediate threshold | Keep the next target and show the existing rest guidance. |
| Two comparable sets each at least 1 point below target, with the second at the same or lower effort | Offer a small increase. |
| Other results, including one easy set or missing effort | Keep the next target. |

The table treats ±1 RPE as the usual tolerance and uses the lower edge after repeated easy work. Start a new
pair after an accepted change. When the athlete stops because of pain or technique, keep manual editing and
leaving the exercise unfinished accessible. Treat warm-ups, deliberately maximal sets, mixed-load
prescriptions, drop sets, assisted or unloaded movements and timed or distance sets as manual in the first
delivery. For intentionally different next sets, use their own prescription and skip the suggestion.

**Choose a feasible change.** Keep reps fixed when an available weight can achieve the intended direction.
For an increase, offer the next selectable weight up to 5% above the current and starting load. For a reduction,
look for the available weight closest to 5% lower for repeat overshoots or 10% lower for an immediate trigger,
within 10% below the current load, breaking ties toward the lighter option. Reuse equipment choices and the
increment rules in [ADR-0050](../adr/0050-strength-targets-for-available-equipment.md). With an unknown or
irregular stack, ask the athlete to confirm an available weight before applying it. If the weight step is too
large, adjust one rep for a small change or up to two fewer for an immediate reduction within the prescribed
range. With fixed reps or no feasible adjustment, offer **Edit next set**. For a hard set, make the option
to leave the exercise unfinished clear. A lighter-day or deload target permits downward changes only. The
limits are starting values for testing. [Evidence register](../evidence.md#intra-session-adjustment--heuristic)

| Starting prescription | Actual work | Example next target |
| --- | --- | --- |
| 25 kg × 8/8/8 at RPE 7 | First set RPE 6 | Keep 25 kg × 8. |
| 25 kg × 8/8/8 at RPE 7 | RPE 6, then 6 at 25 kg × 8 | Offer 26 kg × 8 if 26 kg is selectable. With a 2.5 kg step and an 8–10 range, offer 25 kg × 9. With fixed reps and a 2.5 kg step, keep 25 kg × 8 or let the athlete edit. |
| 25 kg × 8/8/8 at RPE 7 | RPE 6, then 8 at 25 kg × 8 | Keep 25 kg × 8. |
| 25 kg × 8/8/8 at RPE 7 | RPE 10 on set 1 or 2 | Offer 22.5 kg × 8 immediately if that weight is selectable. |

**Show the choice during rest.** Keep it inline beside the next row with **Apply** and **Keep target**.
Give the quantity before the reason, for example “Next set: 22.5 kg × 8. You logged RPE 10, target 7.” Use
the athlete's RPE or RIR display preference. Logging effort remains optional. **Undo** restores the prior
target on a pending set. Preserve manual entries and make the workout-only scope clear. Recompute pending
suggestions after corrections, undoing completion, removing a set or changing equipment. Revalidate the source
and destination before applying. A manually edited or completed destination retires the suggestion. A declined
suggestion stays dismissed until a new qualifying observation.

### Integration and progression

1. Evaluate the rule as a pure `Analytics` function. Return the proposed target, source set IDs and reasons
   with `EvidenceReference`s. Have `WorkoutPresentation` call it on completion and on an explicit effort edit
   after completion. Start effort blank on new sets so copying last set's reps and load cannot create another
   observation. Render the action in `FeatureWorkout` and localize its text in en, es and gl.
2. Keep the starting prescription and the accepted effective targets in the draft, keyed by stable set IDs.
   Reuse the equipment adjustment's target evaluation and record an effort-based reason distinct from load
   availability. Report starting prescription, accepted target and actual work where useful. History stores
   performed work and the target it was judged against. Keep older drafts and backup records readable.
3. Use the effective target to assess adherence. Report how hard each set felt separately from whether the
   athlete completed its load and reps. A lighter accepted target can be met without demonstrating capacity
   for a heavier next session. Apply the existing progression scheme to comparable actual work, with its
   effort and repeated-exposure requirements. Keep lighter-day progression exclusions in this assessment.

**Done when** fixtures cover the examples, two moderate overshoots, a rep shortfall with no rating, missing and
copied effort, mixed or out-of-order work, a too-large weight step, fixed reps, a capped day, and the final set.
Test that applying, correcting, undoing and resuming a draft preserve completed rows and user edits. Verify that
History and the next-session engine distinguish adherence from performance, including legacy records. Try the
rest flow on an iPhone with one hand, large text and VoiceOver. [iPhone UX guide](iphone-ux.md)

### Opt-in pilot

[#470](https://github.com/droidsam1/overreach/issues/470) adds **Auto-adjust pending sets** to the session logger.
Turn it on for each workout. Eligible suggestions apply to the next untouched set after logging completion or
effort. Each pending change shows its reason and **Undo**. **Apply to matching pending sets** extends the change
to untouched sets with the same starting load, reps and target effort. Set count stays an explicit decision.

The just-saved summary shows separate counts for automatic increases and reductions. Overrides include undo and
manual target edits. Effort-band and RPE 10 counts use explicitly rated sets completed with the adjusted load and
prescription still in effect. The effort band runs from above target RPE minus one through target RPE plus one.
Missed reps use completed sets with reps and can overlap with edits. Record the counts before closing the summary
when participating in the [iPhone pilot review](https://github.com/droidsam1/overreach/issues/520).

Evaluate measured rest and repeated overshoots after a reduction before proposing longer rest or one fewer set.
A small powerlifting study provides limited support for testing a separate volume decision.
[Helms et al. 2018, volume study](https://pubmed.ncbi.nlm.nih.gov/29786623/)

## Repeated effort differences between sessions

[#468](https://github.com/droidsam1/overreach/issues/468), implemented with the next-set work in
[#471](https://github.com/droidsam1/overreach/pull/471), compares the exercise with its latest exposure in the
same routine within 42 days. Compare different calendar days and identical recorded starting prescriptions:
straight sets at a positive external load, fixed reps and target RPE 6–9. Preserve starting and effective
targets separately so an accepted reduction cannot make unexpectedly hard work disappear.

In each exposure require at least two off-target ratings in the same direction, ratings on more than half
the planned sets, and a majority of rated sets off target. Easier means RPE ≤ target − 1; harder means
RPE > target + 1. Opposite-direction ratings suppress the finding. A hard set at RPE 10 or at least two
points over target followed by an accepted reduction is the exception to the usual coverage requirement.
Compare only performed sets linked to their prescription. Legacy or missing links, changed equipment,
unavailable loads, intentionally reduced days and recorded effort caps leave the comparison unknown.
The latest exposure blocks searching farther back when its prescription or effort cannot be compared.

Show the actual and target effort, exercise and previous date as a review cue. When several exercises
share a direction, group only findings whose `previousSessionID` matches: unrelated dates are separate
observations. The observation can motivate reviewing an exercise target, but does not choose a cause or
change the plan. Exact thresholds are [product heuristics](../evidence.md#repeated-effort-mismatch--heuristic).

The routine review ([#469](https://github.com/droidsam1/overreach/issues/469)) names the lifts and shows
planned, completed and comparable working sets per exposure. Effective sets describe the affected muscles.
With a matching saved strength routine and complete comparable counts in both workouts, a harder pattern
can preview one fewer set on a later non-priority lift. The exact one-set change is a product heuristic.
The preview keeps lighter-day limits and nearby key runs visible. The athlete can edit the set count and confirm the routine change from the report. Tonnage remains load × reps. Set RPE describes individual sets, and session exertion needs
its own rating. [RPE-based volume study](https://pubmed.ncbi.nlm.nih.gov/29786623/)

## Signals computed from history

- Estimated 1RM per session (Epley) and its trend over 4–8 weeks.
- Performance at a matched load: reps achieved and RPE reported for the same weight over time.
- **RPE creep:** same load and reps, rising RPE across sessions → accumulated fatigue.
- Target hit/miss record per exercise (consecutive misses).
- Weekly effective sets per muscle group and this week's load against the usual week (`StrengthMetrics`,
  `Workload`).
- Weeks since the last deload.

## Stall detection

An exercise is **stalled** when, over its last 3 exposures (or 3 weeks), the e1RM has not improved by more than
~1 % *and* targets were missed at least twice. Suggestions, in order of preference, with the reason shown:

1. Microload (smaller increment) if the miss was by 1 rep.
2. Change the rep range or switch scheme (e.g. linear → double progression).
3. Add a set (if weekly volume for the muscle is below its target range) or remove one (if above).
4. Swap to a close variation for 3–4 weeks.
5. Deload the lift (−10 % for a week) — or the whole program, if several lifts stall at once (see below).

## Deload proposals

Planned changes to these rules, breaks and the deload card: [deloads and breaks](deloads-and-breaks.md).

A deload week = same exercises, −50 % sets, −10 % load, RPE ≤ 7 (`DeloadPlan.standard`). A full week off mid-programme cost some strength in Coleman et al.
(`deload-cost`). A proposal needs a score ≥ 3, a signal from the lifts, and at least one fatigue signal
([ADR-0036](../adr/0036-deload-needs-fatigue.md)). Weights and thresholds are configurable:

| Signal | Available from |
| --- | --- |
| Two or more current lifts stalled (main lifts when designated) | v0.1 |
| RPE creep on several lifts over the last 2 weeks | v0.1 |
| Performance drop: e1RM down > 3–5 % on several lifts | v0.1 |
| Weeks since last deload ≥ planned interval (default 6) | v0.1 |
| Last week's load > 1.5× the usual week (uncoupled) | v0.1 (strength), v0.2 (with walking above baseline and runs, ADR-0056) |
| HRV 7-day trend below the personal range on ≥ 5 of the last 7 days (one HRV statistic, ADR-0024) | v0.2 |
| Resting HR ≥ 5 bpm above its baseline on ≥ 4 of the last 7 days | v0.2 |
| Short sleep (< 6 h) on ≥ 4 of the last 7 nights | v0.2 |
| Low energy (≤ 2/5) or high soreness (3/3) in ≥ 3 check-ins of the last 7 days | v0.2 |
| Sickness in a check-in of the last 7 days → return-to-training note instead of a deload | v0.2 |

Recovery signals (`deload-recovery-signals`) add 1 point each, up to 2 together. The lift signals are a stall,
an e1RM drop or RPE creep. Fatigue can come from an e1RM drop, RPE creep, a weekly load spike or sustained
recovery changes. Today names the stalled exercises behind a proposal. Accepting records a deload week
and resets the interval (ADR-0027).

For naturally cycling users, the HRV and resting-HR signals compare against phase-aware baselines, so normal
luteal shifts don't fire a deload (`docs/design/cycle-aware-training.md`, ADR-0009).

The proposal names the signals that fired, e.g. *"Deload suggested: bench and squat stalled for 3 weeks,
RPE up 1 point at the same loads, 7 weeks since the last deload."* The user accepts, postpones or dismisses it;
the choice is recorded.

## Output types (sketch)

```swift
public struct ExerciseTarget: Sendable {      // next session for one exercise
    public var sets: [PlannedSet]             // weight, reps, target RPE
    public var reasons: [ProgressionReason]
}

public enum ExerciseStatus: Sendable {         // per exercise
    case progressing, holding, stalled(suggestions: [StallSuggestion])
}

public struct DeloadProposal: Sendable {       // whole program
    public var signals: [DeloadSignal]
    public var plan: DeloadPlan                // volume and load reductions, duration
}
```
