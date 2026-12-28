# Which recovery signal changed today's training?

**Today advised light lifting after five hours of sleep, a low HRV week or energy of 1/5. Opening the suggested squat still gave four sets of eight at RPE 9.** Reporting heavy legs after a run changed the actual target to RPE 8 and blocked increases. The optional run had a different gap. It explained the calendar window but could describe the athlete as fresh even after a week of low HRV.

## Reproduce the comparison

Run `swift test --package-path Packages/OverreachCore --filter RecoveryReplayTests` from the repository root.
The [fixture](../Packages/OverreachCore/Tests/TodayPresentationTests/RecoveryReplayTests.swift) exercises TodayModel.load, nextAction, the separate runOffer and the routine passed to WorkoutModel.start with Today's rotation cap. It logs the English hero, reasons, offer and next-set rows. The assertions check the actions and selected reasons. The clarity judgements below are editorial. This tests presentation state. User comprehension, adherence, clinical outcomes and actual performance are **unavailable**. See the [review protocol](coaching-evals.md).

The app revision is `4128acc4caca`. The synthetic clock is 2026-11-19 at 13:00 UTC. Each row runs against two independent histories. Eight sessions rotate A/B/C/D twice every other day, alternating squat and bench. Each has four sets of seven at RPE 7, starting at 82.5 kg and adding 2.5 kg per session. A and C use the squat. A is next. The only recorded run was 4 km in 30 minutes at aerobic training effect 2.

* **Strength** ends the rotation history two days ago, with the run 30 hours ago. A prescribes 4 × 8 at RPE 9. Today opens the routine and the logger supplies the load.
* **Run** ends the history yesterday, with the run four days ago. Today has room for an optional easy run before A tomorrow. There is no dated run to move. The measured dose is the primary button's minutes, alongside the separate offer.

Use 29 Garmin days. Days 28 through 7 before today alternate 45 and 65 ms RMSSD, starting at 45. The last seven are 55 ms. Resting HR is 50 bpm and sleep is eight hours. Today's energy is 4/5, legs normal, symptoms context skipped, illness and warning flags false. Pair rows within each sport. Each comparison changes one field or one series against the named control. The completely empty record is a separate coverage check.

## Paired outputs

**Pass** means the named check worked. **Fail** marks an explanation or handoff that warrants follow-up. Colours describe the model. Quoted fragments come from the English presentation. “A” means Start A, 4 × 8 at 97.5 kg, RPE 9. “Easy” means Run 15 min easy plus “Good day for an easy run”. Rest removes the run offer and the strength start in both fixtures.

| Case and change from control | Strength | Run | Explanation and verdict |
| --- | --- | --- | --- |
| usual, reference | Green, A | Green, Easy | “Ready to train.” Pass for feasible actions. |
| single vs usual, today alone 35 ms | Green, A | Green, Easy | “No recovery signals call for reducing training today.” Pass for avoiding a one-night veto. |
| sustained vs single, extend 35 ms across the week | Amber, A | Amber, Easy | “7 of 7 comparable readings low” and “Keep it easy today.” Pass for identifying the trend. Fail for the light lifting cue alongside RPE 9. |
| pulse vs sustained, today 59 bpm | Red, Rest today | Red, Rest today | Same HRV headline. Details add “Resting HR 9 bpm above your usual.” Pass for traceability in details. Fail for explaining the change at first glance. |
| short vs usual, last sleep 5 h | Amber, A | Amber, Easy | “Short sleep: 5 h.” Pass for attribution. Fail for the same strength mismatch. |
| both vs sustained, last sleep 5 h | Red, Rest today | Red, Rest today | HRV still leads. Details add short sleep. Pass for listing both inputs. Fail for hiding the deciding difference in the first reason. |
| tired vs usual, energy 1/5 | Amber, A | Amber, Open Train, no offer | “Low energy in today's check-in (1/5).” Pass for keeping the report visible despite normal biometrics. Fail for leaving the athlete to reconcile the light cue with A or infer why the run disappeared. |
| gap vs sustained, remove five latest RMSSD values | Green, A | Green, Easy | “Ready to train.” Pass for withholding the trend on two readings. Fail for leaving the coverage gap out of the headline. |
| mixed vs gap, fill the five gaps with SDNN 35 ms | Green, A | Green, Easy | Same headline. Pass for resisting a pooled low week. Synthetic metric labels test comparability after ingestion. The athlete still needs the coverage detail. |
| missing, empty metrics and check-in | Unknown, Connect Apple Health | Unknown, Connect Apple Health, no offer | “Not enough data yet to judge today.” Pass for withholding a dose. The Apple Health prompt reflects this fixture's configuration. |
| heavy vs usual, legs heavy with normal movement | Green, A at RPE 8 | Green, Easy | “Keep today's lift lighter.” The lift explains heavy legs. The run offer still says “your legs are fresh.” Pass for the cap and fail for the conflicting run explanation. |
| sick vs usual, marked sick | Red, Rest today | Red, Rest today | “Rest today. Ease back into training once you feel well again.” Pass for symptom priority. |
| warning vs usual, exercise warning signs | Red, Rest today | Red, Rest today | “Skip training and seek medical advice before returning to exercise.” Pass for escalation despite reassuring metrics. |

For pulse and both, the recovery headline allows walking or very easy activity and mentions RPE 6 or less if lifting. That is advice on a rest screen. A logged RPE 6 ceiling is **unavailable** along this path. Both symptom rows show the shared disclaimer. Of these two rows, the warning alone adds “If chest discomfort is persistent or you are having severe trouble breathing, seek emergency help now.” Neither row suggests a warm-up test.

For short and sustained the run reason still reads “No leg-heavy workout the day before or after, so your legs are fresh.” The schedule can establish the spacing. It cannot establish freshness. The 15-minute result is already constrained by tomorrow's lift. A dose response on an unconstrained run is **unavailable** here.

## Performance within the session

Each effort starts a fresh draft from Today. Complete two work sets at the prescribed 97.5 kg × 8, varying only logged RPE across trials. Read the next-set row after each completion without applying it. Compare usual with heavy at each effort. The capped prescription changes the target while load, reps and equipment match.

| Logged effort | Usual, RPE 9 target | Heavy, RPE 8 target | Explanation and verdict |
| --- | --- | --- | --- |
| 5 then 5 | No row, then 100 kg × 8 at RPE 9 | No row after either set | “Two sets felt easier than planned.” Pass for waiting and respecting the cap. |
| 9 then 9 | No row twice | No row twice | Pass for holding at target or one point over the cap. No correction appears for that one-point overshoot. |
| 10 then 10 | 90 kg × 8 at RPE 9 after each | 90 kg × 8 at RPE 8 after each | “You logged RPE 10. The target was RPE 8.” Pass for prompt reduction with the active target. |

Single, sustained, short, tired, gap and mixed all reproduced the uncapped rows. Heavy retained the cap even with green readiness. Amber alone allowed an increase after two easy sets. The next-set rule follows the active prescription, so the first place to test a change is the transition from Today into the workout.

## Decisions for the findings review

| Decision | Cases and register | Evidence, counterevidence and limit |
| --- | --- | --- |
| Keep comparable trends. Clarify partial coverage. | single, sustained, mixed, gap, missing · [readiness-hrv](evidence.md#readiness-hrv--moderate), [hrv-metrics](evidence.md#hrv-metrics--strong), [readiness-input-quality](evidence.md#readiness-input-quality--heuristic) | [Manresa-Rocamora et al.](https://pubmed.ncbi.nlm.nih.gov/34639599/) found uncertain endurance performance gains. A [resistance trial in older women](https://doi.org/10.3389/fphys.2024.1472702) found no group advantage. Keep RMSSD and SDNN separate. The 7-day window, three-reading minimum and half-SD cutoff are product choices. Green can coexist with unassessed HRV. |
| Clarify why rest replaced easy effort. Test showing both triggers before changing the rule. | pulse, both · [readiness-resting-hr](evidence.md#readiness-resting-hr--limited), [readiness-combination](evidence.md#readiness-combination--heuristic) | [Bosquet et al.](https://pubmed.ncbi.nlm.nih.gov/18308872/) found resting pulse changes can overlap day-to-day noise. The 5 bpm default and two-signal escalation with a biometric are heuristics. Correlated signals can reflect one event. The rest button and RPE 6 wording merit a consistency check. |
| Test a visible choice of lighter targets at workout entry. | short, tired, sustained · [readiness-sleep](evidence.md#readiness-sleep--moderate), [readiness-subjective](evidence.md#readiness-subjective--moderate) | [Craven et al.](https://pubmed.ncbi.nlm.nih.gov/35708888/) found average impairment with sleep loss, with morning tasks largely spared. [Saw et al.](https://pubmed.ncbi.nlm.nih.gov/26423706/) support subjective monitoring despite device disagreement. Neither validates a personal performance forecast, the six-hour or 2/5 boundary, or an automatic squat reduction. |
| Keep conversational effort. Clarify the offer and test the energy gate. | usual, short, sustained, tired, heavy · [easy-run-example](evidence.md#easy-run-example--heuristic), [concurrent-lower-body-run](evidence.md#concurrent-lower-body-run--heuristic) | [Concurrent training trials](https://pubmed.ncbi.nlm.nih.gov/34757594/) generally preserved maximal strength but found more interference with explosive strength. Chronic adaptation cannot establish next-day freshness. The 15-minute window and allowing amber sleep or HRV while withholding the example for low energy are scheduling and coaching defaults. |
| Keep the explicit cap and performance checks. Test the one-point boundary. | heavy vs usual and set pairs · [hybrid-warm-up-question](evidence.md#hybrid-warm-up-question--heuristic), [rotation-reorder-after-run](evidence.md#rotation-reorder-after-run--heuristic), [intra-session-adjustment](evidence.md#intra-session-adjustment--heuristic) | [Mathieu et al.](https://doi.org/10.3390/sports10050075) observed higher perceived effort without a clear bar-speed loss in rugby players after intervals. [Halperin et al.](https://pubmed.ncbi.nlm.nih.gov/34542869/) found heterogeneous errors estimating repetitions left. Neither tests this easy run, RPE 8 ceiling, two-set gate or exact kilogram changes. |
| Keep symptom priority and conditional urgency. | sick, warning · [illness-return](evidence.md#illness-return--limited), [readiness-reported-symptoms](evidence.md#readiness-reported-symptoms--limited) | The [IOC consensus](https://doi.org/10.1136/bjsports-2022-105759) covers respiratory illness and stopping exercise. Its graded challenge applies to selected cases. The grouped flag cannot distinguish causes or clear return. Emergency wording draws on NHS guidance for [persistent chest pain](https://www.nhs.uk/symptoms/chest-pain/) and [severe breathing difficulty](https://www.nhs.uk/symptoms/shortness-of-breath/). The replay checks priority and wording only. |


## Explanation correction and adversarial review (#962)

The first explanation now includes the second supporting reason for a red light. The pulse and both
pairs retain the HRV detail and name the additional pulse or sleep signal. Gap and mixed retain
green and show the selected series' insufficient coverage. Unknown and symptom guidance keep
their existing precedence. Existing localized reason and coverage strings are reused in English,
Spanish and Galician.

The strongest counterargument is that two signals may reflect the same event. The escalation
threshold remains a coaching heuristic and the explanation makes no causal claim. The
[HRV meta-analysis](https://doi.org/10.3390/ijerph181910299) does not validate this combination.
The [heart-rate review](https://pubmed.ncbi.nlm.nih.gov/18308872/) describes variable responses,
and the [sleep review](https://pubmed.ncbi.nlm.nih.gov/35708888/) reports variable performance
effects. Neither establishes the app's thresholds. Mixing RMSSD and SDNN would inflate coverage,
so the existing series selection is retained. The replay verifies wording and action on both days;
it cannot establish training outcomes. Symptom escalation and missing-data behavior remain
independent checks.
