# Plan review

Read `overreach-coach capabilities` and the target app's advertised import formats before reviewing. Use the exact
candidate, selected source file, plan version and evaluation date. A compact analysis report alone may not contain the
authoritative catalog and current plan required by the importer.

1. Run `simulate` to inspect semantic checks, warnings, projection and unavailable checks.
2. Run `validate` with the target `--plan-version`. Inspect the structured result, not just the exit code.
3. Correct rejected fields and strategy issues, then simulate and validate the revised candidate again.
4. Run `export` only when the evaluation says the candidate can be imported. The CLI creates a new file, reopens it
   and checks its contents; do not overwrite or rename an unverified artifact and call it validated.
5. Confirm the reported output path exists before saying an artifact was created. Only claim validation or export
   based on observed command output and artifact existence. The athlete confirms the import in the app.

Explain errors, warnings and unavailable checks separately. A warning does not necessarily reject import, and a valid
import does not establish that the training choice is optimal, safe or guaranteed to meet a goal.
