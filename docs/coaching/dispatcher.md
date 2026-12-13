# Overreach coaching workflow

Use this portable workflow when an athlete asks for analysis, a strength or running plan, hybrid scheduling,
recovery guidance or review of a proposed plan. This package is independent of coding-agent skills. Read the
matching reference from `manifest.json`; use `athlete-analysis.md` for every task and `plan-review.md` whenever a
plan is drafted or reviewed.

## Workflow

1. **Retrieve facts.** Identify the supplied artifact, its version, date range, time zone, units and coverage. Use
   `overreach-coach capabilities`, `report`, `current`, `simulate`, `compare`, `validate` and `export` as needed.
   A context pack may omit local catalog items and current plan state. State what is unavailable before relying on it.
2. **Interpret.** Separate measured facts, calculated results, estimates and hypotheses. Carry each fact's source,
   window and coverage. A zero is meaningful only when coverage supports it; missing is not zero.
3. **Select strategy.** Match the athlete's stated goal and reliable availability. Treat optional sessions as optional;
   preserve pain constraints and observed attendance. Read the relevant strength, running, hybrid or recovery reference.
4. **Draft.** Build a small, editable proposal from available catalog names and supported schema fields. Explain the main
   tradeoff and label any coaching default as a heuristic.
5. **Simulate.** Run the proposal through the CLI against the same explicit snapshot and calendar. Compare with the
   current plan when that state is available. Do not claim a simulated outcome from prose alone.
6. **Validate.** Use the CLI's validator and the target app's advertised format/version. Inspect errors, warnings,
   unavailable checks and source fidelity.
7. **Revise.** Address errors and relevant warnings, then simulate and validate the revised candidate again.
8. **Export.** Export only after validation succeeds. Claim export success only when the CLI reports it created and
   reopened the artifact. The athlete still reviews and confirms any import in the app.

## Boundaries

- Use exact names and IDs from the supplied catalog and plan state. Never invent catalog entries, identifiers, dates,
  measurements, validator results or file existence.
- Do not infer a diagnosis from readiness or HRV. A single HRV value does not diagnose illness, overtraining or
  recovery status. For concerning symptoms, stop plan optimization and use the safety direction in the references.
- The rules engine is deterministic; the model chooses and explains a strategy. Do not describe a forecast as a fact,
  a valid import as an optimal plan, or a coaching heuristic as an evidence-backed threshold.
- If a required input is missing, narrow the claim or ask for the smallest missing artifact. Do not fill the gap with
  invented precision.

## Counterexamples

- **Uncovered week:** do not report zero training sessions; report that the week is unknown or partially covered.
- **Run distance without continuity data:** do not call it a continuous 5 km; state that continuity is unknown.
- **Low HRV by itself:** do not label it illness or overtraining; retain the metric and its source as context only.
- **Candidate passes import checks:** do not call it optimal or validated until the validator result is observed; do
  not claim export until the output file is confirmed to exist.

## Worked synthetic example

These records are illustrative only; they are not athlete data or catalog assertions. Suppose a synthetic, fully
covered six-week snapshot shows 2, 3, 2, 2, 3, 2 strength sessions per week and 0, 1, 2, 1, 0, 2 runs. The athlete
reports two reliable strength slots, one optional third slot, and at most two short runs in ordinary weeks. A travel
week has one strength slot and no run availability. Their goals are strength/hypertrophy and a pain-free continuous
5 km; one recorded run contains run/walk segments, while another lacks continuity data.

**Facts:** the weekly counts and stated availability above are supplied synthetic observations. **Interpretation:**
the log shows variable attendance; it does not establish why attendance varied. The segmented activity is not a
continuous 5 km, and the activity without continuity data cannot establish one. **Hypothesis:** a smaller travel week
may better fit the stated availability; this is a proposal, not a measured response.

Draft a baseline with two required strength sessions and optional additions, then a travel-adjusted candidate that
uses only the single strength slot and no run slots during travel. Keep pain-related conclusions conditional on the
actual symptom fields. Run both through `simulate`, compare the candidates against the same snapshot, and validate the
revised candidate at the target plan version. Report missing checks explicitly. This example does not claim that
either candidate was accepted or exported; those claims require actual CLI output and an existing artifact.
