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
