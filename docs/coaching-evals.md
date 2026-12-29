# Coaching benchmark runner

The runner sends synthetic athlete summaries, plans and exercise catalogs to Claude through the
coaching CLI tools. It scores the returned v2 plan against fixture assertions and CLI diagnostics.
Claims in the prose answer remain unchecked. The report groups per-check pass rates, mean token
counts and latency by scenario, model and coaching skill setting.

```sh
python3 -m pip install anthropic
swift build --package-path Packages/OverreachCore --product overreach-coach
coach="$(swift build --package-path Packages/OverreachCore --show-bin-path)/overreach-coach"
```

Set `ANTHROPIC_API_KEY` in your environment, then run one synthetic smoke scenario.

```sh
python3 scripts/eval_coaching.py --coach "$coach" --scenario two-day-lifter --runs 1 --out eval-results/smoke.jsonl
python3 scripts/eval_coaching.py --report eval-results/smoke.jsonl
```

The default model is `claude-haiku-5-5`. Omit `--scenario` and `--runs` to use every checked
scenario and the run count from the manifest. Set `--skill off` to use the baseline prompt.
The runner creates a timestamped JSONL file in the git-ignored `eval-results/` directory by default.
It creates a new file each time. Use a fresh path for repeated runs with `--out`.
Payment estimates remain empty until model prices are configured.

## Recommendation quality reviews

Improve the advice athletes see during and between workouts, the guides that explain it, and the evidence
behind it. Use [the training evidence umbrella](https://github.com/droidsam1/overreach/issues/576) for scope.

| Review | Decision to evaluate | Deliverable |
| --- | --- | --- |
| [#855 Strength and hypertrophy](https://github.com/droidsam1/overreach/issues/855) | When to change weight, reps or rest within a workout and at the next exposure | Replay against applicable Liftoscript, Stronger by Science and Helms protocols. Check the rules against ACSM and IUSCA. |
| [#856 Running](https://github.com/droidsam1/overreach/issues/856) | When to progress, repeat, shorten, ease or move a run | Replay current app behavior, compare applicable Run Coach outputs, and use the 92-plan dataset to describe marathon plan structure. |
| [#857 Recovery](https://github.com/droidsam1/overreach/issues/857) | Which biometric, training and check-in signals should change advice | Replay matched cases that differ in one input. Record the change and the reason shown to the athlete. |
| [#858 Findings](https://github.com/droidsam1/overreach/issues/858) | Which rules, guidance and evidence entries warrant a change | [Decision matrix and case scores](coaching-findings.md) with corrections and regression issues. |

The three reviews can proceed independently. The findings depend on all three reports. These reviews run offline
with synthetic athlete histories. The provider benchmark above and the
[iPhone next-set pilot](https://github.com/droidsam1/overreach/issues/520) have their own evaluation protocols.

Pin the Overreach revision, fixture date and comparison sources. Record the input, proposed action, outcome,
user-visible reason and source per case. Tag each check as pass, fail or unavailable. Check feasibility,
fit to the training goal, handling of missing data and symptoms, clarity of the advice, and whether each claim
matches the evidence level and population. Use the existing [evidence register](evidence.md) and
[ADR-0012](adr/0012-evidence-based-rules.md) for rule changes. Treat the results as evidence about tested decisions.
Adherence and performance effects require prospective follow-up.

## Prospective coaching outcomes

This is a proposed observation protocol for [#1012](https://github.com/droidsam1/overreach/issues/1012).
Use [ADR-0073](adr/0073-recommendation-outcome-records.md) for the meaning of recorded actions and
[#520](https://github.com/droidsam1/overreach/issues/520) for the immediate next-set pilot.
The [retrospective reviews](coaching-findings.md) evaluate decisions on fixtures. Follow-up can
describe what happened after advice; self-selection, changing plans and other training prevent
causal or injury-prevention conclusions.

### Register before observing

For one consenting athlete, write down the question, policy revision, eligible routines, units,
outcome definitions and dates locally before starting. Use four consecutive weeks of observation,
with weeks 1–2 and 3–4 as fixed comparison windows. Keep the same routine and intended effort
range for comparable sessions. For the #520 pilot, compare manual suggestions and opted-in
automatic adjustments within that routine, grouping by the recorded mode at exposure. Record the
order and any preference changes. Separate increases from reductions and keep unknown revisions
and unmatched sessions visible. If either mode is absent, report the comparison unavailable.

Record the following stages separately using the exposure and saved set IDs where available.

| Stage | Count or observation |
| --- | --- |
| Offer | Unique displayed or automatically executed exposures, by revision, direction and mode. Exclude withdrawn exposures from response denominators and report them separately. |
| Response | Applied, changed, dismissed and ignored among eligible offers. Preserve unknown actions. Acceptance is applied offers divided by eligible offers, with automatic application reported separately. For pilot overrides count changed or dismissed sets with wasApplied over all sets with wasApplied, including matching sets and Undo. |
| Work | Link saved completed sets by ID. For #520 count followed sets with wasApplied, no dismissal and the proposed load (absolute difference below 0.001 kg, or both absent). Among followed sets with RPE in 0...10, count RPE in (proposed target minus 1, target plus 1] and RPE 10. Report missing ratings over followed sets. Count reps below proposed reps among followed sets with recorded reps. Report other linked work and offers without completed sets separately. |
| Later outcome | At the next comparable session, record the prespecified performance or recovery measure and its date. Keep the original plan, revisions and actual work distinct. Missing follow-up stays missing. |

For adherence, count completed planned sessions over sessions scheduled at window start. Report
cancellations, additions and reschedules separately, counting a rescheduled session once within
its original window. Show completion against the revised plan as a secondary count with its own
denominator. For recovery, compare the same-device overnight RMSSD change from the preceding
night to the first night after the session, only with a positive baseline. Report paired nights
and missing nights. For strength, compare first working-set reps and RPE separately at the same
exercise, load, target and set order. For running, compare speed at matched HR on the same route
or treadmill grade and purpose, with comparable weather and device. Report matched pairs and
excluded runs. The [personal observation specification](design/readiness-and-hybrid-planning.md#comparable-personal-observations)
provides matching examples. Avoid treating volume or strength as a hypertrophy measurement.
Hypertrophy would require independent repeated muscle-size measurements using a consistent
validated method, anatomical site and timing, with measurement error and assessor reliability
reported.

Stop at the registered end date or immediately on withdrawal of consent or an adverse report
requiring the athlete to stop. Record adverse reports and their timing without diagnosing or
attributing cause. Pause comparisons when a policy or measurement changes; report the affected
period separately. Report insufficient or missing observations as such and register any extension
before collecting it. Do not select a favorable window after seeing results.

Keep records on device. Share only explicitly opted-in aggregate counts and denominators, with
no identifiers, raw training records or dates. The existing log does not capture every later
outcome or plan change. Collect those locally by consent for this protocol and mark unavailable
fields. No automatic upload or new stored fields are specified here.

### Synthetic example report

A fictional four-week pilot has 8 sessions planned at the start, two per week. Week 2 is skipped
entirely. Five original sessions are completed in the window and one moves beyond it. One
additional session is added and completed. Original adherence is 5/8. The revised in-window
plan has 8 sessions and 6 completions, or 6/8. Weeks 1–2 have 2/4 original completions and weeks
3–4 have 3/4. The moved session remains attached to its original window for the primary measure.
| Measure | Synthetic observation |
| --- | --- |
| Manual increases | 4 offers, 1 applied, 1 changed, 1 dismissed, 1 ignored. Offer acceptance 1/4. Across applied sets, 1 of 3 was later dismissed. |
| Automatic reductions | 3 offers, 3 applied, 1 later changed. Report automatic applications 3/3 and 1 changed set among 3 applied sets (1/3 overrides). Direction-matched mode comparison is unavailable. |
| Linked work | 5 completed linked sets, 4 followed at the proposed load and 1 changed load. Of the 4 followed sets, 3 are rated, 2 in band and 1 at RPE 10. Report 2/3 in band, 1/3 at RPE 10 and 1/4 missing ratings. One of 4 followed sets with reps missed the target (1/4). Two offers have no linked completed set. |
| Follow-up | 2 comparable strength pairs, 1 matched run and 3 paired recovery nights. One adverse report prompted a stop; later observations are unavailable. |

The counts illustrate reporting only. A changed plan can make revised adherence look higher
while original adherence falls. An applied target can also be overridden before work is logged.
Neither observation establishes that coaching improved performance. Report the stop and missing
follow-up before interpreting any comparison.
