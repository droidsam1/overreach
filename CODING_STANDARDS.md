# Coding standards

Judgment rules for writing and reviewing Overreach code. A reviewer applies the sections that match the files in
the diff. Rules a tool can decide are listed at the end and are not repeated here.

## Task intent and surface coverage

- Start from the user's original outcome, not only the issue's implementation wording. Record the outcome and
  acceptance criteria before changing code. When the original context is missing, use linked reports and issues,
  and call out assumptions in the PR.
- Search the repository for the concept and trace each affected consumer end to end. Name the screens, shared
  services, imports, exports and stored data that consume or show it, as applicable. Identify shared owners,
  intentional differences and explicit deferrals; do not infer that a screen is unaffected just because its code
  is outside the first search result.
- Map every affected surface to evidence in the PR: a test, a check, a documented manual observation, or a clear
  reason it is deferred. Keep unrelated surfaces lightweight. See the [ship-next](.agents/skills/ship-next/SKILL.md)
  and [review](.agents/skills/review/SKILL.md) workflows for the author and reviewer steps.
- Reviewers independently derive the affected surface list from the original outcome, linked reports and code
  search, then compare it with the author's map and evidence. A list-only implementation is not proof of parity:
  for example, #861's Garmin activity work could look complete in History while calendar and Today consumers were
  still missing; coaching effects were explicitly deferred to #862.

## Swift and concurrency

- Swift 6 with strict concurrency. Domain types are `Sendable` value types; repositories are actors or `Sendable`
  protocols with `async` APIs.
- SwiftUI with `@Observable` models (`@MainActor`); no third-party architecture frameworks (ADR-0003).

## Presentation (ADR-0014)

- `XModel` and its screen state live in `XPresentation` (OverreachCore); `XView` in `FeatureX` renders state and
  calls intents.
- Views keep layout, styling, accessibility, static copy and purely visual `@State` (sheet open, focus).
  Presentation models turn application results into screen state and handle user intents.
- When features answer the same training question, give the rule one implementation. Put pure training rules in
  `Analytics` and shared assessments that read sources in `TrainingServices`. Presentation models decide what
  each screen shows from those results. Test the rule where it lives and cover affected screen behavior in
  Presentation tests.
- One model per screen or flow; sub-screens get a model from the parent.
- Presentation tests are the feature's contract: a redesign is safe when they pass.
- Interface changes follow the [iPhone UX guide](docs/design/iphone-ux.md): action hierarchy, progressive
  disclosure, before/after usability checks.
- If a change would grow a [budgeted Swift file](scripts/file-size-budget.json), put the new behavior
  in a separate type or file.

## Data

- Daily data is keyed by `CalendarDay` (year/month/day in the user's calendar), never by a raw `Date`.
- Store SI units (kg, meters, seconds, ms for HRV); convert only for display.
- Every metric is optional. Missing data degrades gracefully: no crash, no blocked screen.

When sources overlap, document which observation wins and how duplicates are identified. Test a repeated
sync, a missing source and the same activity arriving from two sources. Keep credentials out of logs,
backups and AI exports. Follow the [Garmin integration guide](docs/design/garmin-integration.md) for
request limits and retries.

## Diagnostics (ADR-0076)

For an operation that can fail or fall back, follow [ADR-0076](docs/adr/0076-local-diagnostic-journal.md).

- Record at the operation boundary through the injected `DiagnosticSink`; `App` owns the single journal.
- Phases of one attempt share its ID; a notice that reports the outcome carries that ID.
- Give each distinction worth seeing its own enum case in `Domain`. Keep existing raw values.
- Recording leaves the operation unchanged. Record outcomes, not high-frequency steps.
- Events carry fixed cases, the attempt ID, a time and record counts only: no error text, URLs, secrets, personal or health data.
- Test the failure path: the recorded operation and outcome.

## Recommendations (ADR-0012)

- Anything that produces a recommendation returns its reasons, each with an evidence level.
- A rule that recommends, proposes or evaluates (progression, stalls, deloads, readiness, load, cycle, walking,
  nutrition) rests on the most robust recent evidence: current meta-analyses, position stands and RCTs, searched
  before writing the rule, then checked against expert committees, elite coaches, specialist forums and professional
  heuristics ([where to look](docs/evidence.md#where-to-look)); those never raise a level. Where evidence runs out,
  use a labelled heuristic.
- Record the evidence in [docs/evidence.md](docs/evidence.md) and cite its key in code with `EvidenceReference`;
  `check-repo.py` fails on a key with no entry.
- Health-facing advice ships with the evidence disclaimer and after an adversarial evidence review
  ([ADR-0052](docs/adr/0052-evidence-review-instead-of-clinical-sign-off.md)); no human sign-off gate.
- For a changed decision, test a realistic scenario on each side of the boundary. Check the recommendation
  and its reasons, including what happens when an input is missing.

## Stored data (ADR-0018)

- A new field in a persisted type is optional or decoded with a default.
- A change to existing stored data bumps the backup format and adds a migration step in `BackupCodec.migrate`.
- Test restoring an older backup through the repository and verify the restored values. Keep the frozen v1
  fixture unchanged. Add a separate fixture when the affected data first appeared in a later version.

## AI Exchange (ADR-0017)

- Treat the messages and the template that describes them as a public API. Define the wire format with dedicated
  Swift types and a published, machine-readable schema. Document field types, constraints, units, defaults and
  operation semantics in the contract, with valid examples.
- Keep the published schema, the template sent to the AI and what the app accepts in sync. Test their agreement
  and link to a stable, compatible revision when pointing to an external schema.
- Identify each message with `format` and `version`. Keep compatible additions optional and preserve existing
  behavior. Bump the version for breaking changes and test previously documented imports through the importer.
- Make imports idempotent. Use stable IDs for imported items and test that replaying the same message leaves the
  resulting training data unchanged after the first successful import.

## Localization (ADR-0015)

- User-facing strings go through `App/Resources/Localizable.xcstrings` with English keys and es and gl
  translations. Models use `L10n.text` or `L10n.format("Step {1} of {2}", …)`.
- Review ambiguous labels in their screen context. Use distinct keys when identical English labels have
  different meanings.
- Write code, comments and project documentation in English. Localized user guides such as the
  [Spanish tester guide](docs/beta-guide.es.md), translations and quoted examples can use other languages.

## Tests

- Activate scenario-specific UI test fixtures from the tests that need them and inject data into the model under test.
- Swift Testing (`import Testing`, `@Test`, `#expect`).
- Pure logic in `OverreachCore` is covered, with realistic fixtures.
- A fix starts with a test that fails without it, at the lowest layer that shows the bug: Presentation for what a
  screen shows or does, `App/UITests` only for a flow that no model reaches.

## Releases and decisions

- Place new changelog entries beside related entries in their section to reduce concurrent edits at the section start.
- Each release adds its highlights to `ReleaseNotes.all` (OnboardingPresentation) for "What's new". A feature
  worth showing to new users also gets a page in the first-run tour.
- A non-obvious decision gets an ADR in `docs/adr/` from the [template](docs/adr/0000-template.md).
- No secrets in the repository; signing settings live in `App/Config/Local.xcconfig` (git-ignored).

## Checked by tools

| Rule | Check |
| --- | --- |
| UI imports no `Analytics`; views don't `.filter`/`.sorted` data | SwiftLint custom rules (`.swiftlint.yml`) |
| Lines a branch changes add no lint warnings | `new-lint-warnings.py` via `check-local.py` and CI |
| Strings are in the catalog, translated, with matching placeholders; catalogs sorted | `check-localization.py` |
| Unique ADR numbers, `# NNNN — Title` headings | `check-repo.py` |
| Evidence keys used in code have an entry in `docs/evidence.md` | `check-repo.py` |
| Each "Ready to implement" row in `docs/priorities.md` links one unique issue | `check-repo.py` |
| Frozen v1 backup fixture unchanged | `check-repo.py` |
| Every released version has "What's new" highlights | `check-repo.py` |
| Skill copies in sync, agent guide links resolve, no tracked bytecode | `check-repo.py` |
| A `fix(...)` PR changes a test, or its body says `No regression test: <reason>` | `check-fix-tests.py` via `check-local.py` and CI |
| Module dependencies | `Package.swift` |
