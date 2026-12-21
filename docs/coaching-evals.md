# Coaching benchmark runner

The runner sends synthetic athlete summaries, plans and exercise catalogs to Claude through the
coaching CLI tools. It scores the returned v2 plan against fixture assertions and CLI diagnostics.
Answer checks remain unchecked by default. Opt into a separate answer judge with `--judge on`;
the judge sees only the answer text, scenario facts and answer-check lists. Invalid JSON or any
quote that is not an exact answer substring marks the corresponding check `judge_error`.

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

Judged runs are opt-in and use `claude-sonnet-5-5` at temperature 0 by default. The judge is given
an explicit response schema and ordered check and rubric items. Blank positive-evidence quotes and
malformed responses produce `judge_error`; reports show the count. Set an approved
judge model explicitly with `--judge-model`. JSONL records contain answer text, judge model and
judge input/output token counts. Reports include judged pass rates and mean rubric rating.
The publication report remains pending owner authorization in #794; no paid result is included.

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
| [#858 Findings](https://github.com/droidsam1/overreach/issues/858) | Which rules, guidance and evidence entries warrant a change | Score the three reports, update approved evidence and guides, and file implementation tasks with regression cases. |

The three reviews can proceed independently. The findings depend on all three reports. These reviews run offline
with synthetic athlete histories. The provider benchmark above and the
[iPhone next-set pilot](https://github.com/droidsam1/overreach/issues/520) have their own evaluation protocols.

Pin the Overreach revision, fixture date and comparison sources. Record the input, proposed action, outcome,
user-visible reason and source per case. Tag each check as pass, fail or unavailable. Check feasibility,
fit to the training goal, handling of missing data and symptoms, clarity of the advice, and whether each claim
matches the evidence level and population. Use the existing [evidence register](evidence.md) and
[ADR-0012](adr/0012-evidence-based-rules.md) for rule changes. Treat the results as evidence about tested decisions.
Adherence and performance effects require prospective follow-up.
