# Offline coaching CLI

Portable coaching instructions are packaged in [docs/coaching/manifest.json](coaching/manifest.json). Start with its
dispatcher and load only the references needed for the athlete's question.

`overreach-coach` reads Overreach files and evaluates plan proposals using the same Swift reader and importer as
the iOS Assistant preview. It runs locally on Linux and macOS 15+ with Swift 6. The CLI has no third-party
dependencies and makes no network calls. It never writes to the app or imports a plan.

From a checkout, build and run the executable:

```sh
swift build --package-path Packages/OverreachCore -c release --product overreach-coach
coach="$(swift build --package-path Packages/OverreachCore -c release --show-bin-path)/overreach-coach"
"$coach" capabilities
"$coach" schema --plan-version 2
```

You can run the binary in place or copy it to a directory on your PATH. On Windows, build and run inside
a Linux Swift environment, such as WSL or the repository's `swift:6.0` Docker environment.

## Inputs

- `--input FILE` defaults to an `overreach.context` v1 JSON export. Save the JSON object the Assistant shares to
  your file. The adapter uses `catalog` for exercise names and refuses to infer a missing catalog from logged
  exercises. Context results carry `source: sharedContext`. Use exact catalog names. Exercise IDs are stable
  within the adapter. Custom aliases, unshared exercise metadata, dated strength, original run completion details
  and other local state can be absent, so the app's preview on the live install can differ.
- `--source backup --input FILE` reads Overreach portable backup formats 1–8 using the app's backup codec. The
  adapter overlays stored exercises by ID on the bundled built-in catalog, as when restoring into an install
  seeded with that catalog. Use a CLI checkout with the same built-in catalog as the target install.
  Results carry `source: backupWithBundledCatalog`. Backups themselves omit unchanged built-in exercises and
  may omit data from Apple Health. For the report, the adapter uses up to 24 weeks of records through the as-of
  day and starts coverage on the first observation in that window.
- `--candidate FILE` accepts an `overreach.plan` v1 or v2 proposal. The dry-run commands also accept pasted text
  containing JSON, using the same reader as the app. Export takes a standalone JSON plan.
- Use `-` for stdin in either input position. The context or backup limit is 32 MiB and the proposal limit is
  1 MiB. Plan projection rejects stored plans beyond 512 blocks, 520 weeks per block or 100 sessions per week.
- `--as-of YYYY-MM-DD`, `--time-zone AREA/CITY` and `--week-start N` set the evaluation calendar.
  The defaults are the context's last day or the backup creation day, UTC, and Monday. Weekday numbers run from
  1 (Sunday) to 7 (Saturday). Set the date and calendar to those of the target install for the closest match.

## Weekly availability

Pass `--availability FILE` to `simulate`, `compare`, `validate` or `export` with either source.

```json
{"format":"overreach.availability","version":1,"weeks":[{"weekStart":"2027-01-04","strengthSlots":1,"runSlots":0}]}
```

Weeks are keyed by block week start. Each `weekStart` is a unique calendar date in `YYYY-MM-DD` form.
Both slot counts are integers from 0 to 14. Missing weeks have no availability limit. A malformed
file returns exit 3. Evaluation warnings use `strengthAvailability` and `runAvailability` when the
plan calls for more sessions than the supplied slots.

## Run a dry run and export

```sh
"$coach" catalog --input context.json
"$coach" current --input context.json
"$coach" report --input context.json > analysis.json
"$coach" simulate --input context.json --candidate proposal.json
"$coach" compare --input context.json --candidate proposal.json
"$coach" validate --input context.json --candidate corrected.json --plan-version 2
"$coach" export --input context.json --candidate corrected.json --plan-version 2 --output import.json
```

Use the report, catalog and schema to draft the proposal. Look at `result.errors` and `result.warnings` to
revise it. Simulate, compare and validate return the same `overreach.plan-evaluation` so clients can use
`proposed`, `current` and `changes` together. Validation follows the app's reader and semantic checks.
The stricter producer schema is available through `schema`. The app can accept extra fields with warnings.

Pass the highest plan schema version supported by the target app as `--plan-version`. It is mandatory for
export. Use the Assistant's advertised import formats in the target app's context to select the version. A newer
proposal is rejected with no conversion. Export preserves the original JSON including explicit plan IDs.
It creates a new file, reopens it and verifies its contents with the import reader before reporting success.
Open the resulting file in the app when you're ready to review and import it.

## Output and exit status

Stdout contains one compact JSON object followed by a newline when the command produces a result. The schema
and capabilities commands return their own documents. Other results use the `overreach.coach-result` v1
envelope with `source` and `result`. On successful export, `result` contains `path` and `planVersion`.
Evaluation documents can contain exercise names and other data from the supplied files. Stderr diagnostics
contain fixed messages without input contents or file paths.

| Exit | Meaning |
| --- | --- |
| 0 | Result returned, or export created and verified |
| 2 | Invalid command or arguments |
| 3 | Unreadable, oversized, malformed or unsupported input, missing catalog, or incompatible plan target |
| 4 | Proposal rejected by the app reader or preview checks. Stdout carries the evaluation and corrections |
| 5 | Output could not be written or verified, including an existing destination |

See [Ask AI: file-based hybrid coaching workflow](coaching-workflow.md) for the end-to-end file workflow, version
negotiation, export preview and troubleshooting. See [AI exchange](ai-exchange.md) for the context and plan fields
and the evaluation semantics.

For a compatible desktop client, see the optional [local MCP adapter](coaching-mcp.md).



## Chat apps without code execution  Use the following instructions when the assistant cannot run the validator:  > Save the reply as `overreach-plan.overreach`. The file must contain only one JSON object, with no Markdown fences, > comments or trailing commas. Set `format` to `overreach.plan` and `version` to 1 or 2. Use the exact field names, > types, allowed values and ranges in the [v1 schema](schemas/overreach.plan.v1.schema.json) or the current > [v2 schema](schemas/v2-routine-variants/overreach.plan.v2.schema.json). Use exercise names from the `catalog` in > my Overreach context. Before sending, check that every routine has a name and at least one exercise; IDs are > unique; every block references a plan routine or an existing routine; prescriptions reference exercises in > their routine; and all dates, ranges and run references are valid. Do not claim that the plan passed automated > validation. I will review it in Overreach before importing.  Worked example (synthetic data only):  ```json {"format":"overreach.plan","version":1,"routines":[{"id":"starter","name":"Starter",  "focus":"strength","exercises":["Bench Press (Barbell)"]}]} ```


