# Overreach audit

19–20 December 2026 · `fix/code-audit` · 94 issues reviewed · No issues closed by this branch.

## Changes

[Go to issues](#issues) · [Go to checks](#checks)

### Backup and restore

- **Unreadable or newer backups** — `fix(backup): preserve unreadable and newer backups` (c8e0b8b4)
- **Data before the first workout** — `fix(backup): protect data saved before the first workout` (361d4729)
- **Read-only folder preview** — `refactor(backup): inspect folders without enabling writes` (5aba3b04)
- **Folder activation after restore** — `fix(backup): activate selected folders only after recovery succeeds` (b10eaa95)
- **Selected folder after confirmation** — `fix(backup): retain the selected folder through alert dismissal` (e933dab6)
- **Version 1 backup recovery** — `test(backup): restore the frozen v1 snapshot through SwiftData (#840)` (25550581)
- **Confirmed file after dialog dismissal** — `fix(backup): retain confirmed file bytes through dialog dismissal (#11)` (7a2b77c7)
- **Backup writes after conflicts** — `fix(backup): guard manual and automatic writes after restore conflicts (#11)` (7d2a152b)
- **Protection across all backup requests** — `fix(backup): protect failed restores across all backup callers (#11)` (2a14fcfb)
- **New confirmation when a file changes** — `fix(backup): ask again when a restore source changes (#11)` (4296f538)
- **Protect backups after restart and allow only export in temporary storage** — `fix(backup): protect failed restores across restarts and temporary storage (#11)` (cb5f6ab1)

### iPhone checks

- **iPhone accessibility tests** — `test(ui): audit seeded iPhone screens and attach each state (#837)` (b23a8889)
- **Simulator captures and review guide** — `ci(ui): collect manual device checks and document capture review (#838)` (7e66b621)
- **Short iPhone checklist** — `feat(tooling): generate short iPhone device checklist` (7deff44e)
- **Device test report form** — `chore(github): add iPhone device check report form` (13289698)
- **Checklist validation** — `fix(tooling): make device checklist runnable and safe` (3e8655e0)
- **Recovery steps in the checklist** — `fix(tooling): align device checks with recovery steps` (c2ab855d)
- **Separate setup from timed checks** — `fix(tooling): distinguish device setup from timed checks (#841)` (be868da3)
- **Restore button wording** — `docs(backup): match the restore picker label in device checks (#841)` (74ab986f)

### Coaching and recommendations

- **Proposal for recommendation records** — `docs(adr): propose versioned workout recommendation outcomes (#843)` (26c8deb5)
- **Optional coaching review** — `feat(coaching): add opt-in answer judge` (1116b3ab)
- **Reviewer response format** — `fix(coaching): specify judge response schema` (7a9f0ebb)
- **Missing coaching scores** — `fix(coaching): report unjudged runs with null rubric ratings (#763)` (e40ed8a9)
- **Skip empty coaching answers** — `fix(coaching): skip judge calls when no answer is available (#763)` (f52af9d3)

### Developer tools

- **Checks before a commit** — `feat(tooling): check staged repository rules in isolation (#775)` (954b5b3b)
- **Coaching file protection in Claude** — `feat(hooks): protect the coaching manifest before Claude edits (#773)` (2745ce63)
- **Offline checks when Claude stops** — `feat(hooks): run fast offline checks on Claude Stop (#774)` (78bb8b50)
- **Repository checks in Codex** — `feat(hooks): reuse repository checks in trusted Codex projects (#776)` (e895c95d)
- **Generated coaching files** — `feat(hooks): route coaching context edits through the generator (#777)` (452ce357)
- **Agent setup guide** — `docs(agents): map repository hooks and activation (#778)` (6580ccc2)
- **Merged PR metrics** — `feat(tooling): collect merged PR delivery metrics with coverage` (74cdf3c8)
- **Quoted arguments and comments** — `fix(hooks): distinguish quoted arguments and shell comments (#773)` (6d946e23)

### Audit notes and repository updates

- **Private audit instructions** — `chore(git): keep the local audit prompt out of version control` (af111edb)
- **First audit report** — `docs(audit): add a commit-by-commit change report` (4b51f134)
- **Pull request steps** — `docs(audit): record the pull request workflow` (da062f52)
- **Findings and test limits** — `docs(audit): report findings and backup verification limits` (d26f102a)
- **Recovery review** — `docs(audit): record recovery review changes` (189dec9a)
- **Restore test coverage** — `docs(audit): update restore test coverage` (01b714e3)
- **Workflow and coaching updates** — `chore(audit): sync upstream workflow and coaching changes` (a77ae424)
- **Tooling priorities** — `chore(audit): sync revised tooling priorities` (89026b6c)
- **Issue status and checks** — `docs(audit): reconcile open issues and record verification by commit` (ca0b43e5)
- **Tests for changed backup files** — `docs(audit): record shared backup guards and changed-source tests` (d0ba18dd)
- **Product priorities and issue list** — `chore(audit): sync product validation priorities and refresh the issue register` (1de039cc)
- **Audit summary** — `docs(audit): summarize coverage, fixes and open checks` (c39742ee)
- **Recovery results and remaining tests** — `docs(audit): record backup recovery changes and verification limits` (94540a65)
- **This report** — `docs(audit): list changes and issues by commit name`

## Issues

[GitHub issues](https://github.com/droidsam1/overreach/issues) · Each change lists its main commit.

### Implemented locally

- **#769** Delivery metrics — `feat(tooling): collect merged PR delivery metrics with coverage`
- **#773** Protect the coaching manifest — `feat(hooks): protect the coaching manifest before Claude edits (#773)`
- **#774** Check the project when Claude stops — `feat(hooks): run fast offline checks on Claude Stop (#774)`
- **#775** Check staged files before commit — `feat(tooling): check staged repository rules in isolation (#775)`
- **#776** Run checks in Codex — `feat(hooks): reuse repository checks in trusted Codex projects (#776)`
- **#777** Protect generated files — `feat(hooks): route coaching context edits through the generator (#777)`
- **#778** Document agent checks — `docs(agents): map repository hooks and activation (#778)`
- **#842** Report iPhone test results — `chore(github): add iPhone device check report form`
- **#843** Design recommendation records — `docs(adr): propose versioned workout recommendation outcomes (#843)`

### Local changes awaiting verification or approval

- **#11** Verify data after re-signing and reinstalling on iPhone — `fix(backup): protect failed restores across restarts and temporary storage (#11)`
- **#763** Approve the paid coaching evaluation and publish results — `feat(coaching): add opt-in answer judge`
- **#837** Run the accessibility tests — `test(ui): audit seeded iPhone screens and attach each state (#837)`
- **#838** Run the simulator matrix — `ci(ui): collect manual device checks and document capture review (#838)`
- **#839** Review the screenshots against the iPhone guide — `ci(ui): collect manual device checks and document capture review (#838)`
- **#840** Run the local SwiftData restore test — `test(backup): restore the frozen v1 snapshot through SwiftData (#840)`
- **#841** Try the checklist on an iPhone — `feat(tooling): generate short iPhone device checklist`

PR #853 also added a SwiftData restore test for #840 on main.

### Merged separately on main

- **#779** Review benchmark cases — `test(review): add scored benchmark cases (#832)`
- **#808** Today readiness and movement — `refactor(today): extract readiness and movement presentation (#854)`

### Remaining 76 issues reviewed without a local commit

<details>
<summary>Show issues by status at the time of the audit</summary>

#### Found on main during the original audit

- **#380** Muscle balance alerts for routines and history (ADR-0047)
- **#500** Recommend running windows and compare weather conditions
- **#506** Adaptive week re-planning after missed sessions or sustained low readiness
- **#540** Open .overreach plan files in the import preview
- **#556** Change exercise when a load is unavailable
- **#557** Simplify load adjustments and clarify machine weights
- **#587** Compare effort across repeated easy runs
- **#672** Preserve Garmin action labels at compact accessibility text size
- **#761** Run the Claude coaching benchmark and score the results

#### Waiting for device checks, data or approval

- **#21** Review icons, error messages and the app on a real device
- **#22** Release v0.1.0 and beta guide
- **#90** Simplify screens and reveal detail progressively
- **#247** Review iPhone screens for consistency with Today
- **#349** Validate circadian thresholds against real histories
- **#384** Check the balance of a training block before starting
- **#501** Check Apple Health fallback and optional Garmin integration
- **#520** Review automatic next-set adjustment outcomes on iPhone
- **#537** Check running intensity views with large text and VoiceOver
- **#592** Validate fuelling-pattern thresholds on real histories before release
- **#625** Evaluate on-demand agents for PR exceptions
- **#660** Add optional age-based running reference bands

#### Tracking issues

- **#472** AI coaching, plan evaluation and MCP
- **#576** Review evidence for training and recovery rules
- **#656** Redesign Progress and personal coaching benchmarks
- **#724** Explain app failures with local diagnostics
- **#765** Measure agent delivery and enforce repository guardrails
- **#766** Measure the Overreach review skill
- **#767** Run coaching evals in CI and choose models from evidence
- **#768** Plan on-device coaching in the Assistant
- **#805** Split oversized Swift files and limit their growth
- **#836** Validate app behaviour with CI, local replay and iPhone checks

#### Diagnostics awaiting a decision on #724

- **#725** Define and persist the local diagnostic journal
- **#726** Preview and share diagnostics from Settings
- **#727** Explain weather forecast and setup failures
- **#728** Trace Garmin sync and credential failures
- **#729** Trace Apple Health reads, writes and permissions
- **#730** Explain Today and training assessment failures
- **#731** Trace workout drafts, completion and rest alerts
- **#732** Trace plan and routine operations
- **#733** Trace History, Exercises and Trends failures
- **#734** Trace imports, backup and restore
- **#735** Trace Assistant, onboarding and settings failures
- **#736** Trace startup, store recovery and background work
- **#737** Collect safe crash and hang diagnostics with MetricKit
- **#738** Audit diagnostic coverage and validate a signed IPA

#### Metrics and coaching

- **#770** Decide how to attribute agent sessions to PRs
- **#771** Join local agent usage to merged PRs
- **#772** Publish measured delivery outcomes in the README
- **#780** Approve the seeded review benchmark cases
- **#781** Score model reviews against the seeded defects
- **#782** Approve the coaching CI model and spending policy
- **#783** Gate coaching changes on deterministic eval cases
- **#784** Publish weekly coaching evaluation artifacts
- **#785** Approve the model comparison budget and settings
- **#786** Compare models using coaching and review scores
- **#787** Approve the model table for ship-next
- **#788** Apply approved model choices to ship-next
- **#789** Define the in-app coaching tool workflow in an ADR
- **#790** Expose shared coaching operations in OverreachCore
- **#791** Add tool-call support to approved LLM providers
- **#792** Connect the Assistant to the coaching tool flow
- **#793** Replay coaching provider responses offline
- **#794** Approve spending for the first coaching benchmark report
- **#850** Compare free and guided coaching workflows

#### Code organization

- **#809** Extract Today rotation and strength choices
- **#810** Extract Today week review, running plan and deload actions
- **#811** Extract Today dashboard decisions and check-in presentation
- **#812** Extract workout draft data and set editing
- **#813** Extract workout setup, progression choice and exercise preparation
- **#814** Extract workout equipment editing and draft recovery
- **#815** Extract Plan running and hybrid calendar extensions
- **#816** Extract Plan display rows, recovery and replanning
- **#817** Extract Today view prompts and deload sections
- **#818** Extract Today view options and navigation sections

#### Recording and replay awaiting a decision on #843

- **#844** Save next-set recommendation outcomes
- **#845** Report next-set outcomes locally

</details>

## Checks

- Passed · 45 focused Python tests, 37 tooling tests, repository rules, 2,484 translations and Swift syntax.
- File sizes · Passed against the previous local commit. Three budgets differ from `origin/main` in GarminService, HistoryModel and TodayModel.
- Pending · Run Core tests with Docker and SwiftData tests with Xcode. Verify recovery on iPhone after a partial restore.
- Publication · The original push failed with HTTP 403. All audit commits remain local.
