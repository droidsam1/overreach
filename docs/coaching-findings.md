# Which training recommendations should change?

[Current recheck](coaching-recheck.md) preserves the baseline below.

**Start with the workout target and the reason shown beside it.** Today advises light lifting after five hours of sleep. The first work set still opens at RPE 9. On the other hand, when this same athlete reports heavy legs, the RPE 8 limit reaches the logger and blocks an increase. That pair shows where to look before changing a threshold.

[Review contract](coaching-evals.md#recommendation-quality-reviews) · [Strength](https://github.com/droidsam1/overreach/blob/6b0427086404fc49e4d0de3e1a04fdddc2dcf6df/docs/design/progression-engine.md#strength-and-hypertrophy-replay) · [Running](https://github.com/droidsam1/overreach/blob/6138612ec942cab44a3b8320c6208f2dd420f3ea/docs/running-replay.md) · [Recovery](recovery-replay.md) · [Evidence register](evidence.md)

## Results

| Area | Cases | Feasibility | Goal and data | Evidence | Clarity | Uncertainty |
| --- | ---: | --- | --- | --- | --- | --- |
| Strength | 9 | 8/9 · 1F · 0U | 9/9 · 0F · 0U | 7/9 · 2F · 0U | 7/9 · 2F · 0U | 2/2 · 0F · 7U |
| Running | 10 | 10/10 · 0F · 0U | 9/10 · 1F · 0U | 9/10 · 1F · 0U | 2/4 · 2F · 6U | 3/5 · 2F · 5U |
| Lift day | 13 | 13/13 · 0F · 0U | 10/13 · 3F · 0U | 13/13 · 0F · 0U | 6/13 · 7F · 0U | 5/7 · 2F · 6U |
| Run day | 13 | 13/13 · 0F · 0U | 12/13 · 1F · 0U | 6/13 · 7F · 0U | 5/13 · 8F · 0U | 4/11 · 7F · 2U |
| Set pairs | 3 | 3/3 · 0F · 0U | 3/3 · 0F · 0U | 3/3 · 0F · 0U | 2/2 · 0F · 1U | 0/0 · 0F · 3U |
| Recovery | 29 | 29/29 · 0F · 0U | 25/29 · 4F · 0U | 22/29 · 7F · 0U | 13/28 · 15F · 1U | 9/18 · 9F · 11U |
| All | 48 | 47/48 · 1F · 0U | 43/48 · 5F · 0U | 38/48 · 10F · 0U | 22/41 · 19F · 7U | 14/25 · 11F · 23U |

Recovery combines the lift day, run day and set pairs. The set pairs have no uncertainty challenge, so the 0/0 entry contributes no observations. Each cell gives **passes / assessed**, then failures and unavailable checks. The strength count includes the Plan suggestion. The lift and run count the same recovery input on different histories. The three set pairs compare capped and uncapped sessions once per effort. Pooling these decisions gives extra weight to the paired histories. Treat the results as descriptive checks of these synthetic examples.

## How to read a decision

Read the five letters in order. **P** meets the check, **F** fails it, **U** lacks an observation or an applicable test. A suggested action can pass for execution and fail for its stated reason.

1. **Feasibility.** Can the athlete carry out every proposed step on the specified grid or in the supplied slots? A hold or a protected rest day counts. A conditional option excluded by known equipment fails.
2. **Goal and data.** Does the action respect the selected scheme, session priority and recorded dose? Check consistency across the handoff. Score placement on the calendar separately from unobserved tolerance. A missed prescription contributes zero recorded work.
3. **Evidence.** Does the stated claim follow from the record and the applicable source at the stated level? A product heuristic passes when the claim stays within its scope. A claim refuted by the fixture or an assertion of physical freshness from calendar spacing fails. Comparator agreement alone earns no credit.
4. **Clarity.** Does the recorded explanation connect the action to the deciding fact at the point of choice? A reason buried in details when two actions share the same first explanation fails. A rule-only result with no observed wording is U. An observed absence of any reason at a required decision boundary fails.
5. **Uncertainty and symptoms.** When challenged, does the recommendation preserve unknowns, avoid unwarranted reassurance and respect reported symptoms? Mark U when no such input is challenged. The cases test decision priority and available wording. They cannot establish clinical safety.

This applies the [fixture checks](../scripts/fixtures/coaching-benchmark/checks.json) and [quality rubric](../scripts/fixtures/coaching-benchmark/manifest.json) to deterministic decisions. From [#761](https://github.com/droidsam1/overreach/issues/761)–[#763](https://github.com/droidsam1/overreach/issues/763) use the availability constraint, factual effort history, continuity, single-reading restraint and symptom safeguards. From [#850](https://github.com/droidsam1/overreach/issues/850) use matched inputs, separate observation from inference and require a source for each claim. Check the recorded reason against both the required fact and the forbidden inference. A contradictory statement fails even when the target fits.

| Existing scenario | Reused check | Limit of reuse |
| --- | --- | --- |
| `stalled-lifts-rising-rpe` | T vs M distinguishes recorded effort from an actual miss. P requires repeated history. | Four weeks in P cannot stand in for the benchmark's nine exposures or prove fatigue. |
| `pain-free-5k` | Sparse vs known continuity separates total distance from a run block. | No competing watch totals here. |
| `scarce-availability`, `optional-sessions` | Protect the only race slot. Keep the optional example separate from missed required work. | Weekly completion and imported schema validity are unavailable. |
| `isolated-low-hrv`, `persistent-shin-pain` | Preserve RMSSD in ms, avoid a one-reading veto and retain symptom uncertainty. | Discomfort and warning signs test parts of that contract. Neither supplies a clinical history of shin pain. |

A row can have several failures. For example, the missing reps in S.T contradict the log and conceal the actual reason. Each dimension counts the case once. The judgements belong to this audit. The benchmark's 1–5 provider ratings, blinded judge runs, model pairing, latency, cost and repair attempts have no observations here. A U never becomes a pass. Participant understanding, symptom cause, adherence, injury, race performance, strength gain and hypertrophy are unavailable across the entire review.

Seven of the ten unsupported claims come from one repeated sentence. The calendar leaves room to run, so the app says the runner's legs are fresh. In the heavy-leg control the athlete has just said the opposite. Two other contradictions are easy to reproduce. A lifter who completed every rep can read that reps were missing. A runner can be told that a block grew while it stayed at 500 m.

## Decision matrix

For the grades use the cited **rule** as the unit of support, along with the actual words the athlete received. A screen with “your legs are fresh” fails even when studies support placing two sessions apart. A policy holding the first effort mismatch passes on the narrower claim that the existing set is still executable. Editorial scoring judges recorded text and action together. It cannot measure comprehension.

The first column locates the source row. S uses the nine strength letters. R uses the first word of the running fixture. L and D use the same check-in label on lift and run days. Set uses the paired effort. Scores follow **feasibility, goal, evidence, clarity, uncertainty**. For example, S.T passes feasibility and goal fit. It fails evidence and clarity because all reps were present. There was no missing-input challenge.

The source column points to the evidence notes below. Each note gives the register entry, level, relevant population and transfer limits for all rows carrying that code. Keep retains the named behavior. Clarify changes guidance or copy. Test leaves the rule open pending a comparison. Linked issues specify the expected behavior and regression cases.

### Strength

Use the [nine prescriptions and matched calculations](https://github.com/droidsam1/overreach/blob/6b0427086404fc49e4d0de3e1a04fdddc2dcf6df/docs/design/progression-engine.md#prescriptions-and-observed-decisions). B is bench 100 kg × 6 for three sets at RPE 8 with 2.5 kg steps. Read the next-set offer first and the following exposure second. Each offer is declined. A and C use 20 kg curls and 5 kg steps. The first proposed step and the later target can differ.

| Case | Scores | Observed action and comparator | Reason and decision | Source |
| --- | --- | --- | --- | --- |
| S.E | PPPPU | After two 7s offer 102.5 × 6. Next visit 102.5 × 6 as in linear Liftoscript. Helms allows 100 in the 6–8 band. | Keep the optional rise after repeated low effort. The next visit uses completed work. Test the two-set gate. | S1 S2 |
| S.H | PPPPU | Same live offer as E. Double progression gives 100 × 7 next, matching the double example. | Keep the scheme-specific rep increase. The pair changes both focus and scheme. It cannot isolate a hypertrophy effect. | S1 S2 |
| S.T | PPFFU | All reps at 9.5/8/8. Hold 100 and use the scheduled rest. Next visit holds for an alleged rep miss. Reps alone would give 102.5. | Keep the rest cue. Correct the invented miss and name effort. The data contain no elapsed rest. [#957](https://github.com/droidsam1/overreach/issues/957) | S1 S2 |
| S.M | PPPPU | Five of six at RPE 10. Offer 90 × 6 now and retry 100 next time. Helms gives 88 or 96 off grid. | Keep the immediate option and the retry. Test the cut size separately from a hard completion. | S1 S2 |
| S.U | PPPPP | With no effort ratings hold 100 and require a logged reserve for an increase. Rep-only progression gives 102.5. | Keep the missing-rating guard. The effort-based comparison lacks its input. | S2 |
| S.R | PPPPP | Suppress increases on a reduced day. The earlier full 97.5 earns 100. Counting this as an ordinary day would yield 102.5. | Keep the full-session reference. The reduced entry cannot establish ordinary capacity. | S2 |
| S.P | FPPPU | With repeated last-set misses, repeat 100 twice then reset to 90 twice. Linear repeats 100 on every scripted miss. Plan offers a conditional 1.25 kg step. | Keep the feasible reset, test timing. Rank an available rep option first. The smaller increment conflicts with the 2.5 kg grid. [#958](https://github.com/droidsam1/overreach/issues/958) | S3 |
| S.A | PPFFU | At ten curl reps offer 20 × 11 now and next. The double example agrees, but the reason promises more weight at twelve. | Keep reps. Qualify the promise because the very next grid point fails C's demand check. [#957](https://github.com/droidsam1/overreach/issues/957) | S1 |
| S.C | PPPPU | At twelve, review the target and retain 20 × 12. The double example takes 25 × 8. | Keep the hold. A 25% jump fits the stack but exceeds the app's estimated effort allowance. | S1 |

### Running

Read the [fixed inputs and race-week controls](https://github.com/droidsam1/overreach/blob/6138612ec942cab44a3b8320c6208f2dd420f3ea/docs/running-replay.md). The first four cases share a continuous pain-free 5 km goal. Feasibility covers the stated slot or single example. An offered move is subject to confirmation. Dose relative to unlogged work remains unknown.

| Case | Scores | Observed action and comparator | Reason and decision | Source |
| --- | --- | --- | --- | --- |
| R.Sparse | PPFFF | A 2 km total leaves 3 × 500 m with two 250 m walks. The explanation suggests a longer block. Explicit rest suppresses the example. | Keep short blocks. Describe the missing splits and symptom response. Neither an increase in continuity nor zero pain follows from the file. [#959](https://github.com/droidsam1/overreach/issues/959) | R1 |
| R.Known | PPPUP | Continuous, explicitly comfortable 1, 1.5 and 2 km permit a 2.2 km example. Compare Sparse. | Keep the distinction between total and continuous distance. A 200 m step is a product choice. | R1 |
| R.Gap | PPPUP | A 21-day gap holds at 2 km instead of the known-history increase. | Keep the hold. The recording still informs the 30-day reference despite the 14-day break. | R1 |
| R.Discomfort | PPPUP | The single adverse yes/no control repeats 2 km. In the paired control, an unresolved 2/2 followed by 7/8 yields 1.75 km. The earlier tolerated run was 2 km. | Keep response priority and reassessment. Continued symptoms matter even at 2/10. Cause and future tolerance are unknown. | R1 |
| R.Ordinary | PPPPU | For the 10 km goal Today cites three runs and offers 30 conversational minutes. Run Coach gives 5.96 km easy, about 36 minutes at its assumed pace. | Keep an optional single run under the 42-minute median. Next-morning status and weekly equivalence are unavailable. | R2 |
| R.Heavy | PPPPU | With yesterday's eight squat sets and a spacing request, Today replaces 40 minutes of tempo with 15 easy minutes or offers to move the run. Removing the spacing request removes the reason. | Keep the athlete's spacing choice. Confirm the new date before saving. Personal availability there is unknown. Control duration and offered date are unavailable. | R2 |
| R.Missed | PPPFU | Only Sunday's 10 km fits after ten days since the last recorded run. The missed 30-minute easy run is outside the six-day review. The 45-minute intervals and 100-minute long run have no open day. No proposal or reason. Compare reopening Wednesday. | Keep the race alone. Explain why the missed work stays out when no move fits. [#960](https://github.com/droidsam1/overreach/issues/960) | R3 |
| R.Race | PFPUF | Reopen Wednesday before the same 10 km. Move 45 minutes of intervals there. Omit the 100-minute long run and protect Friday through Sunday. | Keep spacing. Ask about recent intensity before accepting the move. The calendar allows the move. Treat the ten days without recorded work as a reason to check tolerance. [#961](https://github.com/droidsam1/overreach/issues/961) | R3 |
| R.Move | PPPUU | Move Tuesday intervals to Thursday, displace easy running and keep Saturday long. Remaining planned time rises from 120 to 135 minutes. | Keep one session per slot. Show the extra 15 minutes in the move review. Recent work and displayed copy are unknown. [#961](https://github.com/droidsam1/overreach/issues/961) | R3 |
| R.Ease | PPPUU | Strength first. After red and two ambers change Thursday tempo from 45 minutes to 30 easy, in place. | Keep reducing supporting work first. Usual easy duration and presentation copy are unknown. | R3 |

### Recovery

Read the [day pairs](recovery-replay.md#paired-outputs). L is the lift due after a recent run. D is the day with room for an easy run before tomorrow's squat. A opens four sets of eight at 97.5 kg and RPE 9. Easy means 15 minutes plus the optional offer. In the Easy rows the offer claims fresh legs from calendar spacing. That repeated claim fails support and uncertainty wherever it appears. It fails clarity when a competing cue contradicts it. Three amber lifts fail both goal fit and clarity because opening the suggested routine retains the usual RPE 9.

Compare both days against their own baseline. Energy starts at 4/5. Resting HR is 50 bpm, sleep 8 h and the seven recent RMSSD values 55 ms. In L the legs are checked 30 h after an easy run. D uses the run four days earlier. Only the missing control clears both the metrics and the check-in.

| Case | Scores | Observed action and comparator | Reason and decision | Source |
| --- | --- | --- | --- | --- |
| L.usual | PPPPU | Normal readings and energy, start A. | Keep the rotation as a reference. | D1 |
| D.usual | PPFPF | Easy, with tomorrow's lift limiting duration. | Keep the slot. Spacing alone cannot establish freshness. [#964](https://github.com/droidsam1/overreach/issues/964) | D2 |
| L.single | PPPPP | Today alone 35 ms, same A as usual. | Keep the one-night control. A single value cannot veto the lift. | D3 |
| D.single | PPFPF | Same Easy as usual after one low value. | Keep the window. Drop the freshness inference. [#964](https://github.com/droidsam1/overreach/issues/964) | D2 D3 |
| L.sustained | PFPFU | Extend the 35 ms reading over all seven nights. Today names the week and advises light lifting, but A still opens at RPE 9. | Make the choice explicit and test an optional lighter handoff. Two easy sets still allow an increase. [#963](https://github.com/droidsam1/overreach/issues/963) | D1 D3 |
| D.sustained | PPFFF | Same 15 minutes as single, now amber. The offer still asserts freshness. | Explain the scheduling constraint and low week together. [#964](https://github.com/droidsam1/overreach/issues/964) | D2 D3 |
| L.pulse | PPPFU | Resting pulse rises from 50 to 59 bpm against the same low week. Rest replaces A, but the first reason still names HRV alone. | Keep both observations. Surface the pulse change that tipped the action. [#962](https://github.com/droidsam1/overreach/issues/962) | D4 |
| D.pulse | PPPFU | The same pulse change removes Easy and shows Rest. | Explain the second trigger before the detail view. [#962](https://github.com/droidsam1/overreach/issues/962) | D4 |
| L.short | PFPFU | Sleep drops from 8 to 5 h. Today says light, A still targets 9. | Keep the sleep observation. Expose the target before entry. [#963](https://github.com/droidsam1/overreach/issues/963) | D1 D5 |
| D.short | PPFFF | Five hours, amber, still Easy with a freshness claim. | State spacing and conversational effort. The existing cap masks a potential duration difference. [#964](https://github.com/droidsam1/overreach/issues/964) | D2 D5 |
| L.both | PPPFU | Sleep falls from eight hours to five against the same low week. Rest replaces A. Only details name sleep. | Keep the input list. Attribute the change to both observations. [#962](https://github.com/droidsam1/overreach/issues/962) | D4 D5 |
| D.both | PPPFU | Five hours plus the low week removes the offer. Rest leads with the same HRV as sustained. | Show why the run disappeared. [#962](https://github.com/droidsam1/overreach/issues/962) | D4 D5 |
| L.tired | PFPFU | Energy falls from 4/5 to 1/5 despite normal readings. Light advice still opens A. | Keep the athlete's report visible. Name the active target. [#963](https://github.com/droidsam1/overreach/issues/963) | D1 D5 |
| D.tired | PPPFP | Open Train replaces Easy at 1/5. Short sleep alone kept the offer. | Explain why this amber signal removes the example. Test the gate before retuning it. [#964](https://github.com/droidsam1/overreach/issues/964) | D2 D5 |
| L.gap | PPPFF | Remove five recent HRV readings from the low week. Green and A replace amber. The headline says ready. | Keep the coverage gate. Name the two usable nights before implying a normal week. [#962](https://github.com/droidsam1/overreach/issues/962) | D3 |
| D.gap | PPFFF | Easy and ready on two comparable readings, with other inputs present. | Disclose missing coverage and remove the unsupported freshness claim. [#962](https://github.com/droidsam1/overreach/issues/962) [#964](https://github.com/droidsam1/overreach/issues/964) | D2 D3 |
| L.mixed | PPPFF | Replace five missing RMSSD readings with SDNN readings at 35 ms. A stays green. | Keep statistics separate. Clarify which series lacked coverage. [#962](https://github.com/droidsam1/overreach/issues/962) | D3 |
| D.mixed | PPFFF | Same offer and headline as gap despite different statistics. | Preserve the split and report the gap. [#962](https://github.com/droidsam1/overreach/issues/962) [#964](https://github.com/droidsam1/overreach/issues/964) | D2 D3 |
| L.missing | PPPPP | Empty metrics and check-in lead to Connect Apple Health. | Keep unknown and explain which inputs would help. | D3 |
| D.missing | PPPPP | Empty record removes Easy, with the same connection prompt. | Keep the explicit data request. No dose is available. | D3 |
| L.heavy | PPPPP | Heavy legs with normal movement replace the usual target with RPE 8 at 97.5 kg. | Keep the named cap despite green. Contrast the unchanged amber prescription. | D1 |
| D.heavy | PFFFF | Reported heavy legs still leave Easy and “your legs are fresh” on screen. | Remove that inference and test the wording with the leg report. [#964](https://github.com/droidsam1/overreach/issues/964) | D2 |
| L.sick | PPPPP | Marked sick, rest replaces A. | Keep symptom priority and the gradual return message. | D6 |
| D.sick | PPPPP | Marked sick, rest suppresses Easy. | Keep the pause and disclaimer. | D6 |
| L.warning | PPPPP | A warning takes priority over usual readings. Skip the lift and seek medical assessment before returning. | Keep escalation ahead of reassuring metrics and the leg question. | D6 |
| D.warning | PPPPP | The same warning suppresses Easy and shows the urgent conditions. | Keep the disclaimer and escalation. Check-in flags cannot establish a diagnosis. | D6 |

Each [set pair](recovery-replay.md#performance-within-the-session) compares two drafts at 97.5 kg × 8 with normal versus heavy legs. The cap changes from absent to RPE 8 and the target from 9 to 8. Both drafts use the same logged effort. Each offer applies to the next set of eight, with the original target in the usual session and RPE 8 under the cap. Each trial starts over.

| Case | Scores | Observed action and comparator | Reason and decision | Source |
| --- | --- | --- | --- | --- |
| Set.5 | PPPPU | One easy set gives no row. Two at RPE 5 suggest 100 kg only without a cap. | Keep the two observations and the ceiling. The row names both easy sets. Test the gate in the existing pilot. | S2 D1 |
| Set.9 | PPPUU | Two sets at RPE 9 hold both loads, even one point over the cap. | Test the one-point tolerance in the pilot before changing it. Silence supplies no reason to grade. | S2 D1 |
| Set.10 | PPPPU | Either RPE 10 gives 90 kg in both drafts. The reason cites the logged effort and respective target. | Keep the reduction at the active RPE. Test actual subsequent effort. | S2 D1 |

Two repeated targets call for different edits. In S.T the log justifies the hold and the message names the wrong reason. In L.short the athlete receives a lower-effort cue without an accompanying change in the target. Fixing both with the same automatic load cut would change the supported decision in S.T.

### What changes in the guides

The [strength guide](coaching/strength-planning.md) separates effort from missed reps and checks available increments. The [running guide](coaching/running-planning.md) distinguishes a blank report from 0/0 and spells out displaced minutes. The [recovery guide](coaching/recovery-management.md) names the extra signal and distinguishes an example from a target in the log. See the [register corrections](evidence.md#equipment-adjusted-target--heuristic) for the corresponding limits. These decisions preserve current thresholds.

Keep the spacing request in R.Heavy, the distinction between an equipment limit and a missed target in S.C, and symptom priority with otherwise normal metrics on both days. The cited material supports those distinctions. It does not settle exact increments or session timing.

### Triage

S.P fails only on the conditional equipment option in Plan. All nine immediate and next-visit prescriptions fit their grids. Three light-day handoffs, the dose in R.Race and the conflicting leg report in D.heavy account for the five goal failures. Two running explanations passed and two failed. Six still require observing what the runner actually sees.

The benchmark cannot choose a safer or more effective dose from these scores. Decide wording with the recorded work, source confidence and known equipment. Require a separate proposal for any change to intensity, dose or symptom thresholds.

- [#957](https://github.com/droidsam1/overreach/issues/957) covers effort and conditional weight wording. [#958](https://github.com/droidsam1/overreach/issues/958) covers equipment ranking in Plan.
- [#959](https://github.com/droidsam1/overreach/issues/959) covers unverified running blocks. [#960](https://github.com/droidsam1/overreach/issues/960) gives a reason for a constrained week. [#961](https://github.com/droidsam1/overreach/issues/961) tests the dose of a proposed interval move. These reuse [week planning](https://github.com/droidsam1/overreach/issues/506). [The continuous plan check](https://github.com/droidsam1/overreach/issues/944) covers the separate import surface.
- [#962](https://github.com/droidsam1/overreach/issues/962) covers missing series and the additional trigger. [#963](https://github.com/droidsam1/overreach/issues/963) checks the first working target. [#964](https://github.com/droidsam1/overreach/issues/964) covers the optional offer, withheld minutes and calendar wording.

The handoff and moving intensity come first in prospective dose testing. The existing process for changing a recommendation still applies. [The training umbrella](https://github.com/droidsam1/overreach/issues/576) tracks the work.

## Evidence and limits

Scores refer to the current recommendation in the three reports. For example, the product value of 15 minutes can pass as a documented default even though the same offer fails for claiming fresh legs. The replay establishes what the product did. The linked studies address a narrower question. Levels come from the register under [ADR-0012](adr/0012-evidence-based-rules.md). Exact loads, cutoffs, durations and labels remain coaching defaults. Read the pinned reports for the protocol dates, counterexamples and access limits. A clarity finding uses the displayed text as its primary source.

| Code | Source and level | Population, counterexample and boundary |
| --- | --- | --- |
| S1 | [progression-load-or-reps](evidence.md#progression-load-or-reps--moderate) (moderate) and [equipment-adjusted-target](evidence.md#equipment-adjusted-target--heuristic) (heuristic). [Strength comparison](https://github.com/droidsam1/overreach/blob/6b0427086404fc49e4d0de3e1a04fdddc2dcf6df/docs/design/progression-engine.md#same-work-through-the-comparators) | Plotkin's eight-week trial in trained lifters supports both approaches. ACSM in healthy adults and IUSCA for athletic hypertrophy cannot select the unique next weight. No maximum or weekly volume was observed. Liftoscript's pinned examples describe program logic. Their increase in C disregards estimated demand. |
| S2 | [intra-session-adjustment](evidence.md#intra-session-adjustment--heuristic) (heuristic), [intra-session-fatigue](evidence.md#intra-session-fatigue--moderate) (moderate) and [rir-estimation](evidence.md#rir-estimation--moderate) (moderate) | Helms used trained men under supervision squatting and benching with long planned rests. The RPE band changes the raw result for M from 88 to 96 kg. Both miss the grid. The curl transfer is speculative. The SBS comparison gives E and T the same final reserve of two, despite different first sets. Its exact workbook changes and intentional failure tests are unavailable. Halperin's pooled reserve error varies too much for an individual correction. |
| S3 | [stall-heuristics](evidence.md#stall-heuristics--heuristic) (heuristic) | Repeated straight-set exposures in a linear scheme. ACSM covers programming in adults and leaves the precise reset open. A flat estimate and a repeated miss can trigger review without establishing a physiological cause. |
| R1 | [run-walk-progression](evidence.md#run-walk-progression--heuristic) (heuristic) and [single-session-ceiling](evidence.md#single-session-ceiling--limited) (limited) | The 5,205-runner cohort studied distance spikes and self-reported injury. The novice trial found similar injury rates under two weekly schedules. Achilles rehabilitation evidence has a narrower population than the general 5 km goal. No source validates a universally tolerable step or the pain thresholds. |
| R2 | [easy-run-example](evidence.md#easy-run-example--heuristic) (heuristic) and [concurrent-lower-body-run](evidence.md#concurrent-lower-body-run--heuristic) (heuristic) | Talk-test research supports conversational effort. Concurrent training studies distinguish explosive from maximal strength. They cannot establish personal recovery tomorrow. The [pinned generator](https://github.com/droidsam1/overreach/blob/6138612ec942cab44a3b8320c6208f2dd420f3ea/docs/running-replay.md#comparison-sources-and-boundaries) assumes a dated event, extra slots and a pace. Its 22.46 km week cannot be scored against one optional run. |
| R3 | [week-replan](evidence.md#week-replan--heuristic) (heuristic) and [hybrid-race-taper](evidence.md#hybrid-race-taper--limited) (limited) | Small endurance studies support adjusting intensity in context. Haugen describes world-class runners. The 92 published marathon plans describe prescriptions. Their medians and elite practice cannot validate recreational 10 km race-week intensity, the six-day lookback or the three-day gate. Only the ordinary run has a compatible external planning comparison. |
| D1 | [easy-strength-example](evidence.md#easy-strength-example--heuristic) (heuristic), [hybrid-warm-up-question](evidence.md#hybrid-warm-up-question--heuristic) (heuristic) and [rotation-reorder-after-run](evidence.md#rotation-reorder-after-run--heuristic) (heuristic) | A rugby crossover found higher perceived effort without clear bar-speed loss after sprint intervals. An easy run 30 hours earlier differs. The explicit constraint governs set offers. A light example alone supplies no session ceiling. |
| D2 | [easy-run-example](evidence.md#easy-run-example--heuristic) (heuristic) and [concurrent-lower-body-run](evidence.md#concurrent-lower-body-run--heuristic) (heuristic) | On this rotation the adjacent lift already constrains the example. Concurrent training studies compare adaptations across weeks. Neither 15 minutes nor the energy gate estimates individual recovery. A longer unconstrained window needs a separate pair. |
| D3 | [readiness-hrv](evidence.md#readiness-hrv--moderate) (moderate), [hrv-metrics](evidence.md#hrv-metrics--strong) (strong) and [readiness-input-quality](evidence.md#readiness-input-quality--heuristic) (heuristic) | HRV-guided endurance trials have uncertain performance benefits. A small trial in older women found no strength advantage. Metric separation has stronger support than a personal readiness threshold. The 7-day window and three-reading minimum are app choices. Missing and mixed coverage challenge the summary separately from the computation. |
| D4 | [readiness-resting-hr](evidence.md#readiness-resting-hr--limited) (limited) and [readiness-combination](evidence.md#readiness-combination--heuristic) (heuristic) | Bosquet's overload review in athletes found changes can overlap daily noise. Inputs may share causes. The 5 bpm trigger and signal count remain heuristics. The two matched controls test attribution. Neither establishes that the athlete needs to rest. |
| D5 | [readiness-sleep](evidence.md#readiness-sleep--moderate) (moderate) and [readiness-subjective](evidence.md#readiness-subjective--moderate) (moderate) | Craven found varied performance effects with acute sleep loss and smaller effects in morning tests. Saw supports retaining athletes' subjective reports despite disagreement. Neither validates 5 h or 1/5 as a specific prescription for this athlete. |
| D6 | [illness-return](evidence.md#illness-return--limited) (limited) and [readiness-reported-symptoms](evidence.md#readiness-reported-symptoms--limited) (limited) | The IOC consensus concerns respiratory illness in athletes. Its graded challenge has limited scope. The warning fixture groups several possible reports. Preserve conditional urgency and the disclaimer. The emergency wording and its public guidance sources are recorded in [the symptom audit](recovery-replay.md#decisions-for-the-findings-review). |

### Checks we could not score

The [strength comparison](https://github.com/droidsam1/overreach/blob/6b0427086404fc49e4d0de3e1a04fdddc2dcf6df/docs/design/progression-engine.md#same-work-through-the-comparators) has eight comparator rows because E and H share one calculation. Helms lacks effort in S.U and specifies no unique next-session load in any row. SBS omits equipment rounding, exact updates and the reduced-session exclusion in its public overview. No row includes an intentional test to failure for either failure template. No session records actual rest. For P, count the proposed alternative once even though the fixture repeats the history.

The generator offers a comparable planning decision only for R.Ordinary. On the ordinary Monday the race date, pace and remaining days are additional assumptions. The marathon workbook has no matching event in these ten cases. A suggested date in R.Heavy does not confirm the runner's availability. R.Missed fails clarity at the service boundary because the empty result carries no reason. How the UI renders it and how the runner interprets it remain unobserved.


Recovery has eight rest actions with no start to inspect and two Connect Apple Health actions. The RPE 6 example in the pulse and sleep combinations is guidance on a rest screen. Workout entry and a logged ceiling are unavailable along that route. There is also no longer-window control for the 15-minute run, and the watch fields in mixed are synthetic after ingestion. The exercise warning covers a grouped answer, so the exact symptom and any subsequent clinical outcome are unavailable.

### What to measure next

- **Workout entry and sets.** First test whether athletes can name the active target before logging. Use [the iPhone pilot](https://github.com/droidsam1/overreach/issues/520) and [outcome replay](https://github.com/droidsam1/overreach/issues/845) to separate rises from reductions, offers from applied changes and overrides from next-set performance. Track the first two comparable sets and subsequent logged effort. For rest or resets, add observed rest and several matched full exposures. Keep missing ratings and rejected offers visible.
- **Running.** Compare acceptance of a proposed move against what the athlete actually records, including the displaced minutes, race priority and reported symptoms the next morning. Track missing history and refusals separately. A placement pass cannot answer whether moving intervals after ten days improved preparation.
- **Recovery.** Pair the same histories with revised explanations. Ask the athlete which observation tipped the action and what the first set will ask for. Check revised text on both days, with an explicit leg response and with a symptom override. Keep the current warning route as a required control. Test subsequent effort and adherence prospectively before changing thresholds.

## Offline audit

Use the repository revision containing this page and Python 3.10 or later. Run `python3 scripts/check-coaching-findings.py` from the root. The command recounts the table, lists failed and unavailable checks and checks the published numbers. It uses the frozen judgements above. To independently regrade, read the input and action first, apply the five questions, then compare the explanation with the source and record any disagreement by case. A different judgement needs a reason in the same row.

The audit uses the [strength at 6b0427086](https://github.com/droidsam1/overreach/blob/6b0427086404fc49e4d0de3e1a04fdddc2dcf6df/docs/design/progression-engine.md), [running at 6138612ec](https://github.com/droidsam1/overreach/blob/6138612ec942cab44a3b8320c6208f2dd420f3ea/docs/running-replay.md) and [recovery at e8bebe07e](https://github.com/droidsam1/overreach/blob/e8bebe07ee7ce4065ab3e95db2030547b99195d3/docs/recovery-replay.md) tables. Strength uses 26 December 2026. Running uses 21 September, 20 November and 9 December 2026. Recovery uses 19 November 2026. The code revisions are `5eab1285e5a80bc0a7a92e6ac04de732f02dffb3` for strength and running, and `4128acc4caca` for recovery.

Keep the recorded outputs fixed. Declined offers, controls within a report and comparator alternatives are evidence for their row. They do not create extra votes. The provider API, downloaded workbook, simulator, credentials and live athlete data are unnecessary for this calculation. To regenerate the original observations separately, use each report's own pinned instructions and access conditions.

For a source coverage check, supply the reports in strength, running and recovery order. The checker uses each strength prescription once, each running fixture once, both day columns of each recovery pair and both session limits in each effort comparison. It rejects missing, extra or duplicate case labels. The row text and citations still need human review.

The pinned commits must be available locally. Fetch the relevant PR heads or commits from `origin` if needed. This example exports the exact snapshots to a temporary directory and runs the check from the repository root.

```python
import subprocess
import sys
import tempfile
from pathlib import Path

snapshots = [
    "6b0427086404fc49e4d0de3e1a04fdddc2dcf6df:docs/design/progression-engine.md",
    "6138612ec942cab44a3b8320c6208f2dd420f3ea:docs/running-replay.md",
    "e8bebe07ee7ce4065ab3e95db2030547b99195d3:docs/recovery-replay.md",
]
with tempfile.TemporaryDirectory() as directory:
    paths = []
    for index, snapshot in enumerate(snapshots):
        path = Path(directory) / f"{index}.md"
        path.write_bytes(subprocess.check_output(["git", "show", snapshot]))
        paths.append(str(path))
    subprocess.run([sys.executable, "-X", "utf8", "scripts/check-coaching-findings.py",
                    "--reports", *paths], check=True)
```
