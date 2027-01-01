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

### Easier targets after high effort

A set is clearly hard when it was logged as failed or rated at least 2 RPE above the target (the higher of the
scheme's target and the recorded prescription's). The rule applies when at least half of the latest sets at the
working load, and two of them unless there was only one, were clearly hard ([evidence](../evidence.md#high-effort-reduction--heuristic), #1187). It comes
before the holds that repeat the last work, including those of a preset chosen from a logged baseline.

| Scheme | Easier next target |
| --- | --- |
| Double progression | Same load, fewer reps: each rated set's reps less the RPE above target (failure = RPE 10), the median, not below the range. When the typical set was already at the bottom, one step less load at the bottom of the range. Example: 3×8 at RPE 7, range 5–8, 15 kg, logged 8/8/7 at 8.5/10/10, gives 3×5 at 15 kg. |
| Linear load | One step less load. The 3-session reset still takes precedence. |
| Rep cycle, RPE-based | Estimate from the median set, never above the last load, and at least one step less when the reps are not fewer. |

On assisted work the logged weight is help. Easier means one step more help, in the reset, the below-range rule
and a lighter first start too. Progress takes a configured step of help off, never below none; estimate-based
schemes keep the help, since it cannot be turned into an estimate. Lowered loads stay on the step's grid and at
least one step. A bodyweight exercise with added weight and no configured increment takes 2.5 kg (5 lb)
off. Unloaded work never goes below the bottom of the range through this rule. A first session with default
settings is repeated unless it was clearly hard.

**Reduced days** never count for progression, stalls or deloads. One exception: clearly hard sets on a completed
reduced day, more recent than the last counting session and at a load no easier than the target's, lower that
target the same way. Days apply in order: after one lowers the load, only work at that lower load counts again.
Easy or lighter reduced work changes nothing. Sessions under a recorded effort cap,
changed equipment and unfinished exercises stay excluded.

Time and distance targets (holds, conditioning, default power work) still only repeat or increase.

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

## Adjusting sets during the workout

First implementation: [#471](https://github.com/droidsam1/overreach/pull/471), covering
[#467](https://github.com/droidsam1/overreach/issues/467). The [opt-in pilot](#opt-in-pilot) also covers
automatic changes and applying a change to matching pending sets.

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
prescriptions, drop sets and timed or distance sets as manual. For intentionally different next sets, use their
own prescription and skip the suggestion.

Unloaded bodyweight, band and assisted sets get reps-only reductions (#1187): the weight never changes and
nothing is increased, because a band or assistance value is not the lifted load. Added weight on a bodyweight
exercise follows the table like any external load.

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

## Strength and hypertrophy replay

**Keep the load after one hard but complete set and use the scheduled rest.** A miss changes the next
set immediately. Two easy sets can earn one available step. At the next workout the selected scheme
decides whether to add kilos or reps. Two explanations need work. Completing every rep at high effort
can produce a message about missing reps. At the top of a range the app can also predict an increase
that the equipment rule then blocks.

### Reproduce the comparison

[Issue #855](https://github.com/droidsam1/overreach/issues/855). Synthetic fixtures dated 2026-12-26. Production baseline `5eab1285e5a80bc0a7a92e6ac04de732f02dffb3`, next-set policy
revision 1. Run the [replay tests](../../Packages/OverreachCore/Tests/AnalyticsTests/StrengthReplayTests.swift)
from the checkout containing this report. For a baseline replay, run the same commands in a detached
checkout of `06789c2f`, which added the test with production paths identical to the baseline. The current
test file uses reason codes the baseline lacks.
[#957](https://github.com/droidsam1/overreach/issues/957) has since addressed the two explanation failures
(T and A → C); the findings below describe the baseline.

```sh
swift test --package-path Packages/OverreachCore --filter StrengthReplayTests
swift test --package-path Packages/OverreachCore --filter aReducedDayStillIdentifiesReductionsAndOffersNoIncrease
```

Ask `IntraSessionAdjustment.suggest` after sets one and two. Decline all offers, finish the scripted
work and call `ProgressionTargets.next` with that history. This holds observations fixed even when
the policies disagree. The test starts at the planned set and history boundaries. Train supplies
the explicit ratings, order and reduced-day gate through `NextSetAdjustment` and `WorkoutModel`.
The reduced case also runs `ExerciseExposure.history`. Reasons below paraphrase the English strings
in `NextSetAdjustment`, `ProgressionText` and `StallText`. They were checked in source.
The test checks targets and reason codes. Acceptance, actual rest, symptoms and performance after
taking the advice are unavailable.

Use the same inputs for the hand calculations below. These are isolated rules, with no simulation
of subsequent compliance or proprietary spreadsheet formulas.

- [Liftoscript progression examples](https://github.com/astashov/liftosaur/blob/77df491f3d33d331337b987776bd100a318ade7c/docs/content/liftoscript.md#L356-L406)
  at `77df491f3d33d331337b987776bd100a318ade7c`. Adapt the one-step linear and double examples to
  `Bench Press / 3x6 100kg / progress: lp(2.5kg)`, `Bench Press / 3x6 100kg / progress: dp(2.5kg, 6, 10)`
  and `Bicep Curl / 3x10 20kg / progress: dp(5kg, 8, 12)` (start at 12 for C).
  Check every set against the prescribed reps. On failure repeat, with no optional decrease.
  On success add one step for linear, or one rep per set for double until the ceiling, then add
  one step and restart at the floor. No RPE, day flag, equipment guard or live update in these examples.
- [SBS Program Bundle](https://www.strongerbyscience.com/program-bundle/), public six-program overview,
  2026-12-26, items 1–6. Compare each set's reserve with the stop target for Strength. Read the
  last set for Last Set RIR and Linear Progression. Compare completed reps for Novice Hypertrophy.
  The two failure templates need an intentional final test to failure. The public page links to a separate download.
  The workbook could not be retrieved. Exact training-max updates, bounds on set counts, rounding and athlete copy are
  **unavailable** from this overview. The configurable builder needs a chosen program.
- [Helms et al. 2018](https://doi.org/10.3389/fphys.2018.00247), Tables 2–3 and training methods.
  Use week 2 or 3, second day, bench 3 × 6 at RPE 6–8. Also test week 6, first day, 8–10.
  Inside the band allow discretion. Outside it change the actual load by 2% per half point
  toward the nearest boundary. For a miss use 10 plus one point per missing rep. For example,
  `100 × (1 − 0.04 × (10 + 1 − 8)) = 88`. Check raw kg against the grid before rounding.
  The study used 5–7 minutes between sets and previous records to inform selection. It supplies
  no unique next-session load. Applying its math to curls is an extrapolation.

### Prescriptions and observed decisions

All sets target RPE 8. B is a strength bench press, linear 3 × 6 at 100 kg, 2.5 kg steps.
H repeats B's work with hypertrophy double progression (6–10). A and C are curls on a 5 kg
grid at 20 kg, three sets in the 8–12 range. Use the specified scheme, regular metric grid,
ordinary progression settings and no other plan overrides. A row is one independent session
unless stated. All reps are completed at the planned weight except the explicit misses.
Each live column gives one pending set. The last column gives all three sets for the next visit.
“Keep” means no new prompt. All proposed targets fit the grid unless marked **fail**.

| Case and logged RPE in order | Before set 2 | Before set 3 | Next visit and displayed reason |
| --- | --- | --- | --- |
| E · B 7/7/8 | Keep | 102.5 × 6, two easier sets | 102.5 × 6 each, all reps completed |
| H · same 7/7/8 | Keep | 102.5 × 6, same reason | 100 × 7 each, add reps toward 10 |
| T · B 9.5/8/8 | 100 × 6, use suggested rest because harder than planned | Keep | 100 × 6 each, says reps were missing **(clarity fail)** |
| M · B 5/6/6 reps, 10/8/8 | 90 × 6, logged 5 of 6 | Keep | 100 × 6 each, retry missed reps |
| U · B all effort blank | Keep | Keep | 100 × 6 each, log reserve before adding load |
| R · reduced B 7/7/8 after full 97.5 × 6 × 3 at 8 | Keep | Keep, increases disabled | 100 × 6 each, completed the prior full prescription. Reduced entry excluded |
| P · B 6/6/5 reps at 8/8/10 for four weeks | Keep each week | Keep each week, miss comes last | Repeat 100 after weeks 1–2, reset to 90 after weeks 3–4 for consecutive misses |
| A · curls 10 reps, 7/7/8 | Keep | 20 × 11, two easier sets | 20 × 11 each, build reps toward 12 |
| C · curls 12 reps, 7/7/8 | Keep | Review weight or reps, no replacement | 20 × 12 each, jump too large even at 8 reps |

No timer extension follows T. The athlete sees a cue to take the existing rest. On load changes
Train asks the athlete to check availability. C cannot add a rep within range or take the 25% step
within the 5% live limit. The next-session check separately compares estimated demand at 25 × 8
with 20 × 12. In A the explanation predicts a weight increase at 12 that C blocks.

P deliberately ignores the first reset. `StallDetection` compares weeks 2–4 with week 1.
The best estimated maximum stays flat and the last set misses by one rep each week.
Plan's first suggestion is conditional on equipment, a 1.25 kg jump **(feasibility fail)**.
The 90 kg target fits. The other stall options are double progression, a variation for 3–4 weeks
and a 10% lift reduction. The suggestion list and the logger's reset answer different questions.

### Same work through the comparators

Each pair of Helms entries gives the load before sets 2 and 3. “Free” means the current weight
is allowed and the athlete can choose another in range. For an explicit comparison use the
same 100 kg when free. Each calculation starts from the actual set at 100 kg even after a
declined reduction. Liftoscript outputs are per set for the following exposure. SBS reserve
values use 10 minus RPE, counting 9.5 as zero per Helms. We choose a stop
threshold of two reps in reserve for the SBS Strength example and stop on reaching it or lower.
The first stop ends that path. The final-set variants independently read the actual third set.

| Case | Helms 6–8 / 8–10 (kg) | Liftoscript next | SBS Strength first stop / last reserve / fixed reps |
| --- | --- | --- | --- |
| E, H | Free, free / 104, 104 **off grid** | Linear 102.5 × 6, double 100 × 7 | Set 3 / 2 / complete |
| T | 94 **off grid**, free / free, free | 102.5 × 6, reps met | Set 1 / 2 / complete |
| M | 88 **off grid**, free / 96 **off grid**, free | 100 × 6, one short | Set 1 / 2 / short |
| U | Unavailable both sets, no effort | 102.5 × 6, reps met | Unknown / unknown / complete |
| R | Same arithmetic as E if treated as normal | 102.5 × 6 if counted | Set 3 / 2 / complete if counted |
| P | Free, free in both bands each week | 100 × 6 after every miss | Set 1 / 0 / short each week |
| A | Outside trial. Same arithmetic as E on 20 kg gives free or 20.8 **off grid** twice | 20 × 11 | Set 3 / 2 / complete |
| C | Same extrapolation as A | 25 × 8, ceiling cleared, fits | Set 3 / 2 / complete |

H uses the bench prescription for the within-session calculation. Exercise priority and the rep
range do not enter the trial's formula. P ends on a miss, so no fourth set exists to adjust.
The two Helms schedules illustrate sensitivity to the band. Only the 6–8 schedule matches the
early week and only the 8–10 schedule matches week 6. The fixed four-week plateau, reduced-day
flag and accessory prescription have no equivalent in that trial.

The SBS last reserve column supplies the input for both Last Set RIR and Linear Progression.
For E and T it is identical despite opposite first sets. The fixed-rep column tests the Novice
Hypertrophy completion criterion with the same prescription. A final miss in P does not establish
a programmed failure test. Both failure variants are unavailable throughout. SBS publishes no
reduced-day exclusion on the overview. No SBS row determines an exact next weight, rep change,
rest duration or equipment fit from these inputs alone. The SBS summary and pinned Liftoscript examples
leave between-set load decisions open. A missing comparison earns no agreement credit.

### Decisions for the findings review

**Pass** means the proposal fits the stated constraint. **Fail** identifies a specific mismatch.
**Unavailable** means the observation or rule is missing. The nine cases pass the grid check for
the live and following workout targets. Plan's conditional microload in P fails on this grid.
T and A → C fail the explanation check. Symptoms and effects on strength and size are unavailable
in every case. These checks cover healthy adults who can complete straight working sets.

- **Keep E/H's next-visit distinction and A/C's equipment limits.** The
  [ACSM overview](https://pubmed.ncbi.nlm.nih.gov/41843416/) in healthy adults favors relatively
  heavy loads for maximal strength and higher weekly volume for growth. No maximum or weekly dose
  was supplied, so whether these lifters meet those conditions is unavailable. The matched pair
  changes focus and scheme together. The next-target calculation uses the scheme. Both get the same live offer. A curl can add a rep where a 25% jump is too
  large. The pinned double example would take that jump at C. The [progression evidence](../evidence.md#progression-engine)
  supports both ways to progress. The exact rep ranges, effort tolerance of 0.5 and 5% demand limit
  are coaching choices.
- **Test further before changing E/H increases or M reductions.** Helms studied trained men
  performing squat and bench under supervision. A 7 can be within range or too easy. The miss rule
  also depends on the band. The two-set gate, 5% increase ceiling, 10% immediate cut and RPE 8
  default are [coaching choices](../evidence.md#intra-session-adjustment--heuristic).
  Compare overrides, misses and subsequent effort for increases and decreases separately in the
  [iPhone pilot](https://github.com/droidsam1/overreach/issues/520) and [aggregate replay](https://github.com/droidsam1/overreach/issues/845).
- **Keep T's rest cue and M's immediate option.** The
  [IUSCA position stand](https://journal.iusca.org/index.php/Journal/article/download/81/140/5323#page=11)
  for athletic hypertrophy allows shorter recovery for isolation work than multi-joint work.
  With no elapsed rest in the input, T provides no basis for adding a specific duration.
  Test longer rest against load reduction in comparable trained lifters with measured rest.
  [Pilot](https://github.com/droidsam1/overreach/issues/520) and [aggregate outcomes](https://github.com/droidsam1/overreach/issues/845)
  can flag repeated overshoots. A timed comparison needs additional observations.
- **Keep U and R conservative.** Rep completion alone advances the pinned linear example.
  SBS's reserve-based programs depend on an effort estimate. An unrated set leaves that input
  unknown. A deliberately easier day also makes an unreliable baseline for a regular day.
  Both guards are product choices for athletes who omit ratings or shorten a session.
- **Propose clearer advice for T and A → C.** For linear lifters who completed all reps, name the
  high effort that prevented progression. For athletes on coarse stacks, qualify the increase
  by the available step. The replay contradicts the current explanations even before field testing.
- **Propose checking the increment before offering P's smaller step in Plan.** Show the feasible
  rep-range option first when the grid is known to exclude microloading. Keep the conditional
  wording for unknown equipment. **Test further** before changing the three-miss, 10% reset.
  The pinned linear example can repeat indefinitely. Neither it nor the
  [stall heuristics](../evidence.md#stall-heuristics) establish which choice gets stalled lifters
  progressing sooner. Follow comparable exposures longitudinally. The
  [pilot](https://github.com/droidsam1/overreach/issues/520) and [aggregate replay](https://github.com/droidsam1/overreach/issues/845)
  cover immediate outcomes only.

## Repeated effort differences between sessions

[#468](https://github.com/droidsam1/overreach/issues/468), implemented with the next-set work in
[#471](https://github.com/droidsam1/overreach/pull/471), compares the exercise with its latest exposure in the
same routine within 42 days. Compare different calendar days and identical recorded starting prescriptions:
straight sets with a fixed load (or none) and reps and target RPE 6–9. Preserve starting and effective
targets separately so an accepted reduction cannot make unexpectedly hard work disappear.

In each exposure require at least two off-target ratings in the same direction, ratings on more than half
the planned sets, and a majority of rated sets off target. Easier means RPE ≤ target − 1; harder means
RPE > target + 1. Opposite-direction ratings suppress the finding. A hard set at RPE 10 or at least two
points over target followed by an accepted reduction is the exception to the usual coverage requirement.
Compare only performed sets linked to their prescription. Legacy or missing links, changed equipment,
unavailable loads and recorded effort caps leave the comparison unknown. A completed reduced day can only count
as harder, and is compared on load and reps, since it asks for fewer sets and less effort.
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

## Weekly muscle volume for a stalled lift

The input uses the last complete calendar week in the supplied calendar, with an inclusive start and
exclusive end. The current partial week is excluded. Each completed session contributes independently,
including repeated sessions. Working sets count 1 for a primary muscle and 0.5 for a secondary muscle.
Warm-ups and sets below RPE 6 are excluded. Unrated working sets count, following StrengthMetrics.
Future and unfinished sessions are excluded.

Coverage requires a completed working-set session at or before the week start as evidence that history
reaches the boundary. This cannot establish that every workout was logged. Missing mappings in the week,
ambiguous aggregate mappings or a lift without one specific primary muscle yield unknown. With coverage
and no qualifying sets for the muscle, the result is an observed zero. The stall detector remains unchanged.

## Stall detection

An exercise is **stalled** when, over its last 3 exposures (or 3 weeks), the e1RM has not improved by more than
~1 % *and* targets were missed at least twice. Suggestions, in order of preference, with the reason shown:

1. Change the rep range or switch scheme (e.g. linear → double progression).
2. Ask whether smaller load increments are available, if the last miss was by exactly 1 rep, the configured step is
   at least 2 kg and no recent target was adjusted to the equipment. Advice only: no setting changes.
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

### Bounded muscle set previews

The read-only preview uses the existing direct/secondary fractional accounting for a nominated routine
occurring once per week. It compares up to four planned weeks without changing other exercises, rests,
warm-ups or the block. The caller must supply comparable dated observations, declared priority,
muscle ceilings and a leg-work conflict assessment. Missing coverage, ambiguous mappings, holds,
week overrides and unsupported cadence abstain. Leg totals sum fractional lower-body muscle sets
and include adjacent work. The choice and two-observation tolerance threshold are coaching
heuristics. Population dose-response evidence does not establish that one extra set resolves a stall.
See `volume-dose-response` and `stall-heuristics` in the evidence register.

## Effort targets by exercise and context

[FocusPrescription](../../Packages/OverreachCore/Sources/Analytics/FocusPrescription.swift) supplies
goal-level examples. [ExerciseProgressionDefaults](../../Packages/OverreachCore/Sources/Analytics/ExerciseProgressionDefaults.swift)
selects an exercise-specific scheme. The target numbers below are coaching defaults, not measured
optimal RPEs. RPE 8 is approximately two repetitions in reserve (RIR); the estimate is uncertain,
especially for unfamiliar work or when far from failure. See the [evidence register](../evidence.md#progression-engine).

| Context | Keep or change | Reason |
| --- | --- | --- |
| Heavy primary, strength | Keep the strength default of 4 × 4 at RPE 8 when the profile allows heavy progression. | Specific practice with heavy loads supports strength. Leave a margin for technique and accumulated fatigue; a failed rep is unnecessary. |
| Stable isolation, hypertrophy | Use the isolation profile's 3 × 8–15 at RPE 8 instead of applying the strength default. | Double progression permits small rep increases before a load jump. Hypertrophy can occur across loads with sufficient effort; the exact RPE is heuristic. |
| Novice with unreliable ratings | Keep a conservative, repeatable load and use completed reps and technique as observations. Avoid deriving a heavier load from an uncertain RIR estimate. | A rating alone cannot establish capacity. Ask for effort when useful and allow it to remain blank. This is a conservative interpretation, not a stored experience-specific rule. |
| Priority run tomorrow | Preserve the run's priority and consider an explicitly lighter leg session or moving it. | Acute recovery cost matters even when the lift's normal target is appropriate. The app does not automatically assign a new RPE from tomorrow's run alone. |

Early sets can feel easier than late sets at the same load and reps. Compare the same set position
and prescription where possible. One easy first set does not establish that the final set can
safely reach failure. The [intra-session rules](#adjusting-sets-during-the-workout) require
comparable observations for increases and can reduce after a clearly hard set.

Worked strength example. A primary lift logged 4 x 4 at 100 kg and RPE 8 can use the
RPE-based 4 x 4 target at RPE 8 again. The engine estimates the load from the latest usable
estimated 1RM and rounds to the available increment; it does not promise a weight increase.
If the sets were clearly hard, the reduction rule can lower the next target instead.

Worked hypertrophy example. An isolation lift logged 3 x 15 at 30 kg and RPE 8, with a
2 kg increment and no cap, can progress to 3 x 8 at 32 kg when the jump passes the
estimated-demand check. If the last set failed, the top-of-range condition is unmet and
the high-effort rules can reduce the target. An oversized jump can also hold the load.

### Resolution and limits

[ProgressionTargets.settings](../../Packages/OverreachCore/Sources/Analytics/ProgressionTargets.swift)
uses a routine's explicit prescription first, then stored exercise settings, then the
exercise profile and focus. A strength focus selects the heavy scheme for eligible profiles;
other profiles retain their own rep ranges. FocusPrescription also supplies focus-only fallbacks.
[RoutineExerciseTargets](../../Packages/OverreachCore/Sources/Analytics/RoutineExerciseTargets.swift)
applies active effort caps to the resolved target. A cap limits the target and prevents normal
progression for that reduced exposure. The [exposure filter](../../Packages/OverreachCore/Sources/Analytics/ExerciseExposure.swift)
excludes capped sessions from ordinary progression history.

Missing effort prevents a load increase when the progression logic requires a valid rating;
reps at the same load may still progress. Baseline-selected presets additionally require logged
effort before advancing. For estimated 1RM, missing or below-6 RPE is treated as a set to failure, giving a conservative estimate. Sets above 12 reps are excluded. Unknown experience does
not imply advanced status or select a special novice scheme. Pain takes priority over a training
target: stop the painful movement and use [localized pain guidance](../adr/0051-localized-pain-check-in.md) where
applicable. Progression alone cannot diagnose pain or determine a safe load.

For example, a stored strength scheme of 4 × 4 at RPE 8 does not override an explicit routine
of 3 × 10 at RPE 8.5. If that routine is capped at RPE 7, the effective target is at most 7
and the capped work cannot justify a normal load increase. Conversely, an uncapped routine
with a stable isolation exercise can progress reps under its own prescription. The engine
does not distinguish individual RIR accuracy by exercise or experience, or infer a precise
recovery penalty for a priority run. These examples describe the existing boundaries and
conservative coaching choices. Runtime behavior remains unchanged.
