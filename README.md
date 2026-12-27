# Overreach

**Push smart, recover smarter.**

Overreach helps people who lift and run decide what to train today. Log your sets, follow a plan and see
how yesterday's training and last night's recovery affect today's session. Today explains why it suggests
pushing ahead, adjusting the session or taking it easy.

**Development status.** The features below describe `main`. See the [changelog](CHANGELOG.md) for what
shipped in 0.1.0 and what has changed since. To try a published build, follow the
[installation guide](docs/install-without-mac.md). For upcoming work, see [priorities](docs/priorities.md).

## What you can do

- **Log a workout.** Start a routine, record sets, reps, weight and effort, and use the rest timer between sets.
  Bring your previous sessions across with the [Strong CSV importer](docs/import.md).
- **Plan a week.** Schedule runs and lifts together. Check how a hard leg session fits around a run and
  review suggested weights and reps for your next lift.
- **Check readiness.** Start with a daily check-in. Connect Apple Health or Garmin Connect for more context
  such as sleep, resting heart rate and HRV. Both connections are optional.
- **Review progress.** Browse past sessions and compare weekly activity in Trends, including Garmin rides
  and swims. Save a JSON backup to restore your training data later.
- **Work with an AI assistant.** Choose what to share with ChatGPT or Claude, then preview a returned plan
  before importing it. See the [coaching walkthrough](docs/coaching-workflow.md).

## Privacy and recommendations

Overreach has no backend, account requirement or telemetry of its own. Training rules run on your iPhone
and explain their results without AI. See [how Today decides](docs/design/today-flow.md).

Garmin sync connects directly to Garmin. The app stores your Personal API key in Keychain and sends it
only to Garmin's token endpoint. Data requests use the resulting access token. Backups and shared reports
exclude the key. Choose where to save backups and review exports before sharing them with another service.

Overreach is a training tool, not a medical device.

## Architecture

A modular Swift Package Manager setup with strict dependency rules:

- `Packages/OverreachCore` — pure Swift domain types, analytics, Strong and Garmin import, reports,
  [AI Exchange](docs/ai-exchange.md) and screen models. TrainingServices provides shared assessments. Builds and tests on Linux.
- `Packages/OverreachKit` — Apple frameworks: persistence, HealthKit, Garmin, AI providers, design system,
  and one UI-only module per feature, so screens can be redesigned without touching the logic.
- `App` — the composition root, generated with [XcodeGen](https://github.com/yonaskolb/XcodeGen).

See [`AGENTS.md`](AGENTS.md) for the full map and [`docs/adr`](docs/adr) for the decisions behind it.

## Getting started

Requirements: macOS with Xcode 16+, iOS 18+ device or simulator, [XcodeGen](https://github.com/yonaskolb/XcodeGen).

```bash
brew install xcodegen
cp App/Config/Local.xcconfig.example App/Config/Local.xcconfig   # set your team id and bundle id prefix
cd App && xcodegen generate && open Overreach.xcodeproj
```

No Mac? Every push to `main` builds an installable `.ipa` on GitHub Actions — see
[`docs/install-without-mac.md`](docs/install-without-mac.md). To try a release, follow the
[tester guide](docs/beta-guide.es.md) (Spanish).

Run the core tests:

```bash
swift test --package-path Packages/OverreachCore
```

## Contributing

Contributions are welcome — read [`CONTRIBUTING.md`](CONTRIBUTING.md) first.

## Disclaimer

Overreach is an independent project. It is not affiliated with, endorsed by or sponsored by Garmin, Strong
or Apple. The Garmin integration uses Garmin's official Connect Personal API with each person's own key, for their
own data under Garmin's Personal API terms.

## Codex repository hooks

Codex can load `.codex/hooks.json` in a trusted project. Review the hook definitions in
`/hooks` before trusting them. Changed definitions require review again. The hooks use
Python 3 and Git from PATH and leave personal Codex settings untouched.

The PreToolUse hook checks apply_patch file headers and supported Bash writes against
the coaching manifest protection. The Stop hook runs the shared fast local check and
requests one retry on failure. The retry guard prevents a continuation loop. The
[shared pre-commit hook](scripts/hooks/pre-commit) checks the staged snapshot when
installed using the opt-in instructions below. Codex trust does not install Git hooks.

Coverage is limited to the supported patch and shell forms. Shell scripts, interpreter
commands, expansions, other tools and direct filesystem access can bypass the check.
Hooks provide guardrails against mistakes and cannot enforce a security boundary.
Run `python3 scripts/hooks/test-codex-hooks.py` for the offline adapter tests and
`python3 scripts/hooks/test-pre-commit.py` for staged snapshot tests.

## Optional repository pre-commit check

The hook runs `scripts/check-repo.py` against the staged files in a temporary directory.
It requires Git and Python 3 (`python3` on PATH for the hook). CI continues to run the same rules.

For each checkout, inspect the effective hooks path with `git config --show-origin --get core.hooksPath`
and check the hooks directory with `git rev-parse --git-path hooks`. If hooks are already configured
or in use, preserve them and invoke `python3 scripts/hooks/pre-commit` from the existing pre-commit
hook, propagating its exit status.

Otherwise, enable worktree-specific configuration and opt in for this checkout with

```bash
git config --local extensions.worktreeConfig true
git config --worktree core.hooksPath scripts/hooks
```

The first command enables worktree configuration for the shared repository. If the repository has
a shared `core.worktree` or `core.bare=true` setting, follow Git's worktree configuration migration
guidance before enabling the extension. To disable this checkout's setting, run
`git config --worktree --unset core.hooksPath`.

## License

To be confirmed (GPLv3 is the current proposal).
