# Overreach — guide for agents

This is the shared guide for every coding agent (Codex reads `AGENTS.md`, Claude Code reads it through
`CLAUDE.md`). Keep it a map: rules live in [CODING_STANDARDS.md](CODING_STANDARDS.md), mechanical rules live in
checks.

## What Overreach is

Overreach (*push smart, recover smarter*) is an open-source iOS app for hybrid athletes (strength + running).
It replaces a gym logger like Strong, pulls recovery data from Apple Health and Garmin Connect, and turns
all of it into daily, explainable training recommendations ("Should I train today? How hard? Run or lift?").

- One user per install. No backend, no accounts. Data, credentials and API keys stay on the device.
- Recommendations come from a deterministic rules engine (`Analytics`). AI only interprets numbers the app
  has already computed.
- The Assistant shares training context and imports plans. See [AI exchange](docs/ai-exchange.md).
- Not a medical device. Never present output as a diagnosis.

[Product and roadmap](docs/product.md) · [Evidence](docs/evidence.md) · [ADRs](docs/adr/) ·
[History import](docs/import.md) · [Installing without a Mac](docs/install-without-mac.md)

## Repository layout

```
App/                      iOS app target (generated with XcodeGen from App/project.yml)
  Sources/                Composition root: OverreachApp, AppContainer, RootView
  Resources/              Asset catalog, Localizable.xcstrings, InfoPlist.xcstrings
  Config/                 Base.xcconfig + Local.xcconfig.example (Local.xcconfig is git-ignored)
  project.yml             XcodeGen spec (Info.plist and entitlements are generated from it)
Packages/
  OverreachCore/          Pure Swift. No Apple-only frameworks. Builds and tests on Linux.
    Domain                Entities + repository/source protocols
    Analytics             Load, progression, fatigue, ACWR, readiness rules (pure functions)
    StrongImport          Strong CSV parsing + exercise → muscle-group mapping
    GarminImport          Garmin Personal API responses → domain values, endpoints, sync plan (ADR-0022)
    Reports               Markdown report for sharing with ChatGPT/Claude
    AIExchange            Versioned messages exchanged with AI chat apps (ADR-0017, docs/ai-exchange.md)
    TrainingServices      Application layer: reads sources once, answers shared training questions (ADR-0035)
    Presentation/         Per-feature screen state, intents and texts (ADR-0014). Linux-testable.
      PresentationKit     Display names, search, L10n
      <X>Presentation     @Observable models, screen state and intents of feature X
  OverreachKit/           Apple frameworks (SwiftUI, SwiftData, HealthKit, Keychain)
    Persistence           SwiftData repositories, device-local drafts and portable backups (ADR-0004/0018)
    HealthKitSource       Apple Health reader/writer
    GarminSource          Garmin Connect Personal API client (optional, isolated; ADR-0022)
    AIKit                 Model server adapters for the Domain LLMProvider protocol
    LocalAlerts           Local notifications (rest timer, Garmin key expiry reminder)
    DesignSystem          Colors, spacing, reusable components and charts. No domain types.
    DomainDisplay         The only place domain states become DesignSystem values (for example `WeekDayKind`).
    Feature*              SwiftUI views of one screen/flow (Today, Workout, History, Trends,
                          Exercises, Plan, Assistant, Settings, Onboarding). UI only (ADR-0014).
docs/                     Product definition, design notes, evidence register and ADRs
scripts/                  Local checks, merge drivers and test helpers
.agents/skills/           Agent skills (see Skills)
```

## Dependency rules (enforced in Package.swift and SwiftLint)

1. `Domain` depends on nothing.
2. `Analytics`, `StrongImport`, `GarminImport`, `Reports` depend only on `Domain` (and `Reports` on `Analytics`).
3. Data modules (`Persistence`, `HealthKitSource`, `GarminSource`, `AIKit`, `LocalAlerts`) depend on `Domain`
   (+ `Reports` for `AIKit`) and implement its protocols.
4. `FeatureX` depends on `XPresentation`, `PresentationKit`, `DesignSystem`, `DomainDisplay` and `Domain` (value types only;
   `AIKit` only for Today and Assistant). It imports no `Analytics`, no other feature and no concrete data module.
5. `<X>Presentation` depends on `Domain`, `Analytics`, `TrainingServices` and `PresentationKit`
   (`AssistantPresentation` also on `AIExchange`); never on SwiftUI or another presentation module. It reads
   sources and asks shared training questions through `TrainingServices` (ADR-0035). `DesignSystem` takes display
   values only. `AIExchange` uses `TrainingServices` for the shared daily assessment.
6. `App` is the only place that knows concrete implementations. It builds `AppContainer` and injects
   protocols into features.

A new capability (nutrition, another watch) is a new data module plus a new feature module.

## Before you write code

Read the sections of [CODING_STANDARDS.md](CODING_STANDARDS.md) for what you touch; Presentation, Recommendations,
Stored data and Localization cost the most rework when missed. iPhone flows and navigation follow the
[iPhone UX guide](docs/design/iphone-ux.md). Changing the Today recommendation: start from
[how Today decides](docs/design/today-flow.md).

When a change would grow a [budgeted Swift file](scripts/file-size-budget.json), put the new behavior in a new type or file.

## Working in parallel

- Batch related implementation steps with [Luna](.agents/skills/implement-batch/SKILL.md) when available
  ([ADR-0071](docs/adr/0071-batch-implementation.md)). Start with at most two subagents for independent workstreams.
- Give each subagent a fresh context and the model selected for its role. Include the issue, worktree, owned
  files, interface, checks and handoff. Escalate for harder work or failed acceptance checks.
- Subagents hand off the PR, SHA, checks and blockers, then stop polling. One coordinator follows the
  [CI and merge procedure](.agents/skills/ship-next/SKILL.md#ci-and-merge) for the batch.

Several agents work at once, each in its own branch or worktree.

- **Fresh main.** Before analysing, reviewing or answering questions about code, run `git fetch` and read
  `origin/main` (a fresh worktree or `git show origin/main:<path>`), not the local checkout. If the checked-out
  branch is behind, say so instead of analysing it.
- **Next task.** Use [ship-next](.agents/skills/ship-next/SKILL.md) for the next Overreach priority
  (`$ship-next` in Codex, `/ship-next` in Claude Code). For a read-only lookup, run
  `python3 scripts/claim-task.py --next --dry-run`.
  Pass a task link for a named task or `--none "<reason>"` for work outside the backlog.
  The oldest claim keeps a task. When resuming a feature after a merge, check the previous PR.
  Where `claim-task.py` cannot open the PR, open a draft PR whose body starts with `Task: <link>`.
- **Planning work.** Open one issue per task and use GitHub dependencies for blockers. Add ready issues to
  [Priorities](docs/priorities.md), an umbrella for a group of tasks and an ADR for architectural decisions.
- A PR's branch belongs to the session that opened it. To update or merge someone else's PR, ask that session or the
  user; work on your own branch instead.
- ADR numbers: take the highest number on `origin/main` plus one, and re-check after rebasing.
- `CHANGELOG.md` and `*.xcstrings` have merge drivers that `scripts/check-local.py` registers. After resolving a
  String Catalog conflict by hand, run `python3 scripts/check-localization.py --fix`.
- Commits and PR titles use Conventional Commits with a scope, as in `feat(plan): …` or `fix(history): …`.
- For implementation requests, open a PR and merge it with `scripts/merge-pr.py` when the user asked for the merge
  or the session allows it; otherwise report the green PR and wait.
- Every PR needs a fresh adversarial review with no blocking findings and green CI for the exact merged head.
- One task per session: once its PR merges, end with the summary and leave the next task to a new session. Every
  call re-reads the whole conversation, so a long one makes each step dearer; for the same reason, send long output
  (full test runs, builds, logs) to a file and read only the failures.

## Local hooks

- Opt in to [Git pre-commit](scripts/hooks/README.md) to check repository rules on staged files.
- In trusted projects, [Codex](.codex/hooks.json) checks patch and Bash targets and runs fast checks on Stop.
- With [Claude Code hooks](.claude/settings.json) enabled, edits and Bash share the same protections and Stop check.
- Both protect the coaching manifest and [generated contexts](scripts/hooks/README.md#agent-checks).

## Commands

Before opening or updating a PR, run `python3 scripts/check-local.py` (Windows: `py -3 scripts/check-local.py`). It
checks what the diff against `origin/main` touches and prints a log path; without Docker it checks line length only.
CI also runs the Apple packages and the simulator build; read its failures with `scripts/ci-failures.py`, not the
raw logs.

```bash
python3 scripts/check-local.py [--base origin/<branch>] [--fix-eol] [--clean-core]   # local check (--fast: line endings, repo rules)
python3 scripts/ci-failures.py [PR | run id | URL]     # errors of failed CI jobs, by job (default: HEAD's runs)
python3 scripts/merge-pr.py [PR]                       # wait for checks, squash-merge, delete the PR's branches
gh workflow run ui-diagnostics.yml --ref <branch> -f ui_test=OverreachUITests/ClassName/testMethod  # targeted UI run
python3 scripts/check-repo.py                          # repository rules (ADRs, evidence keys, priorities, skills)
python3 scripts/claim-task.py --next [--worktree | --dry-run]       # claim the next task or explain the choice without a PR
python3 scripts/check-task-claim.py                    # no older PR claims this branch's task
python3 scripts/check-localization.py [--fix]          # translations; --fix rewrites catalogs in canonical form
python3 scripts/add-strings.py --template | <file> | --prune   # missing keys as JSON; add es+gl; drop unused
python3 scripts/device-checklist.py [--issue N]        # ten-minute iPhone check (docs/device-checklist.md)
python3 scripts/session-usage.py [--days N]            # tokens and estimated cost of each agent session
swift test --package-path Packages/OverreachCore       # pure-Swift core (macOS and Linux)
./scripts/test-core.sh                                 # same in Docker (or scripts/test-core.ps1 on Windows)
swift build --package-path Packages/OverreachKit       # Apple-framework modules (macOS)
swiftlint && swift format lint --recursive Packages App/Sources

# Xcode project (requires: brew install xcodegen)
cp App/Config/Local.xcconfig.example App/Config/Local.xcconfig   # once; set your team + bundle id
cd App && xcodegen generate && open Overreach.xcodeproj
```

## Hook entry points

- Codex PreToolUse: trusted [Codex hooks](.codex/hooks.json) guard supported patch and Bash writes via [the adapter](scripts/hooks/codex-hooks.py).
- Codex Stop: trusted [Codex hooks](.codex/hooks.json) run [fast local checks](scripts/hooks/check-on-stop.py) before ending a turn.
- Claude PreToolUse: [project settings](.claude/settings.json) invoke [coaching file protection](scripts/hooks/protect-coaching-files.py) for supported edit and Bash tools.
- Claude Stop: [project settings](.claude/settings.json) invoke [fast local checks](scripts/hooks/check-on-stop.py) before ending a turn.
- Git pre-commit: opt in through the [README installation steps](README.md#optional-repository-pre-commit-check) to [check staged files](scripts/hooks/pre-commit).

## Skills

Shared skills live in `.agents/skills/` (Codex) with identical copies in `.claude/skills/` (Claude Code):
review, retro, writing-for-agents and run-walk-recordings (Garmin `.fit` runs). Use writing-for-agents when editing
this file.

## Known constraints

- Free Apple ID signing: the app expires after 7 days; iCloud/CloudKit and TestFlight need the paid account.
- Garmin does not write HRV to Apple Health; HRV comes from the official Garmin Connect Personal API with the
  user's own key (`GarminSource`, ADR-0022). Keep it optional and isolated. The key stays in the Keychain and
  never goes into backups, reports or logs. Rate limits are unpublished: throttle and back off.
- iOS background refresh is not guaranteed: sync on app launch/foreground.
- Minimum iOS 18 (ADR-0007).
