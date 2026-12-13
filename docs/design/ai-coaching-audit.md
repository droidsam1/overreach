# AI coaching capability audit

Reviewed against `origin/main` at `39afa03` for [#473](https://github.com/droidsam1/overreach/issues/473).
The proposed file workflow is in [ADR-0055](../adr/0055-offline-ai-coaching.md).

## Current hybrid contract

[#466](https://github.com/droidsam1/overreach/pull/466) merged `overreach.plan` v2. The current
[hybrid contract](ai-hybrid-planning-contract.md) covers goal priority, required and optional sessions,
stable IDs, replace and extend semantics, week adjustments, and deterministic placement. Reuse
the [published schema and field reference](../ai-exchange.md#overreachplan-v2--ai--app).
[#489](https://github.com/droidsam1/overreach/pull/489) merged continuity handling. An unsplit recording
with unknown run/walk data does not establish a continuous 5 km. [#490](https://github.com/droidsam1/overreach/pull/490)
preserves assistance in lighter weeks.

Product issues [#491](https://github.com/droidsam1/overreach/issues/491),
[#492](https://github.com/droidsam1/overreach/issues/492) and [#493](https://github.com/droidsam1/overreach/issues/493)
own adjusted interval distance, required-run placement priority and Today rotation behavior.
Use their regression cases in [#476](https://github.com/droidsam1/overreach/issues/476) and consume
the shared fixes when they land. [#483](https://github.com/droidsam1/overreach/issues/483) owns measurable skill
goals. Coaching can use the current skill routine and hold fields.

## Capability matrix

| Capability | Current API and source | Tests | Units and meaning | Gap and owner |
|---|---|---|---|---|
| Source coverage | [TrainingRecordLoader.load; SourceReader.readRuns / readDailyMetrics](../../Packages/OverreachCore/Sources/TrainingServices/TrainingRecordLoader.swift) | [SourceReaderTests](../../Packages/OverreachCore/Tests/TrainingServicesTests/SourceReaderTests.swift) | Calendar days, source IDs, per-source failures; runs deduplicated | TrainingServices: carry source coverage through to each reported metric. |
| Strength frequency and adherence | [PlanReviewer.blockProgress; TrainingServices.WeekProgress.make](../../Packages/OverreachCore/Sources/Analytics/PlanReview.swift) | [PlanReviewTests](../../Packages/OverreachCore/Tests/AnalyticsTests/PlanReviewTests.swift), [WeekProgressPlanTests](../../Packages/OverreachCore/Tests/TrainingServicesTests/WeekProgressPlanTests.swift) | Sessions per week; required minimum and completed counts | TrainingServices: aggregate observed frequency across the requested block, including zero weeks with known coverage; distinguish optional completions. |
| Effective sets | [StrengthMetrics.effectiveSets](../../Packages/OverreachCore/Sources/Analytics/StrengthMetrics.swift) | [StrengthMetricsTests](../../Packages/OverreachCore/Tests/AnalyticsTests/StrengthMetricsTests.swift) | Weighted sets by muscle; working sets with RPE ≥ 6 or missing RPE; primary 1, secondary 0.5 | Analytics: expose primary and secondary contributions and missing-RPE coverage alongside the existing total. |
| Exercise trends | [LiftStatus.assessAll; ContextPackBuilder.build](../../Packages/OverreachCore/Sources/Analytics/LiftStatus.swift) | [LiftStatusTests](../../Packages/OverreachCore/Tests/AnalyticsTests/LiftStatusTests.swift), [ContextPackTests](../../Packages/OverreachCore/Tests/AIExchangeTests/ContextPackTests.swift) | Exposure count, progression status, kg and estimated 1RM in kg | Reports: carry sample counts, applicable windows and estimate provenance; preserve insufficient-data status. |
| Run segments and comparability | [RunningBlocks.reconstruct; RunningBlockComparison.observations](../../Packages/OverreachCore/Sources/Analytics/RunningBlocks.swift) | [RunningBlocksTests](../../Packages/OverreachCore/Tests/AnalyticsTests/RunningBlocksTests.swift), [RunningBlockComparisonTests](../../Packages/OverreachCore/Tests/AnalyticsTests/RunningBlockComparisonTests.swift) | Seconds, meters, s/km, bpm and HR coverage; requires a usable track | Reports: summarize available segments and report missing track coverage; whole-session pace stays distinct from a running segment. |
| Run continuity and pain | [RunActivity.runWalk; RunWalkProgression.advise; LocalizedPainGuidance.evaluate](../../Packages/OverreachCore/Sources/Domain/RunActivity.swift) | [RunWalkProgressionTests](../../Packages/OverreachCore/Tests/AnalyticsTests/RunWalkProgressionTests.swift), [ContextPackPainTests](../../Packages/OverreachCore/Tests/AIExchangeTests/ContextPackPainTests.swift), [ContextPackRunWalkTests](../../Packages/OverreachCore/Tests/AIExchangeTests/ContextPackRunWalkTests.swift) | Running/walking time and distance in s/m; pain categories and next-morning response | Reports: retain continuity confidence and unanswered pain fields; keep activity feedback and localized check-ins distinct. |
| Recovery and deload | [TrainingRecordLoader.Snapshot.assessment; RecoveryHistory.lastRecovery; EverydayMovement.signals](../../Packages/OverreachCore/Sources/TrainingServices/DailyAssessment.swift) | [ReadinessRulesTests](../../Packages/OverreachCore/Tests/AnalyticsTests/ReadinessRulesTests.swift), [RecoveryHistoryTests](../../Packages/OverreachCore/Tests/AnalyticsTests/RecoveryHistoryTests.swift), [DeloadRecoveryTests](../../Packages/OverreachCore/Tests/AnalyticsTests/DeloadRecoveryTests.swift), [EverydayMovementTests](../../Packages/OverreachCore/Tests/AnalyticsTests/EverydayMovementTests.swift) | HRV ms with statistic, resting HR bpm, sleep and walking duration, readiness reasons and recovery days | TrainingServices: summarize coverage and carry existing reasons with evidence; preserve source/statistic before comparing HRV. |
| Muscle balance and workload | [MuscleBalanceVolume.history / projection; MuscleBalance.findings](../../Packages/OverreachCore/Sources/Analytics/MuscleBalanceVolume.swift) | [MuscleBalanceTests](../../Packages/OverreachCore/Tests/AnalyticsTests/MuscleBalanceTests.swift) | Weighted sets per muscle, running context and evidence-linked findings | Analytics: reuse projections for candidate comparisons; Reports: serialize findings with evidence and windows. |
| Existing exports | [ContextPackBuilder.build; Reports.MarkdownReportRenderer.render; AskAIModel.prepare / confirmPreview](../../Packages/OverreachCore/Sources/AIExchange/ContextPackBuilder.swift) | [ContextPackTests](../../Packages/OverreachCore/Tests/AIExchangeTests/ContextPackTests.swift), [MarkdownReportRendererTests](../../Packages/OverreachCore/Tests/ReportsTests/MarkdownReportRendererTests.swift), [AskAIModelTests](../../Packages/OverreachCore/Tests/AssistantPresentationTests/AskAIModelTests.swift) | Context v1 JSON with explicit units and Markdown for humans | AIExchange and Reports: add a compact structured result and reuse existing selection policy; preserve both existing exports. |
| Structure and semantics | [PlanMessageReader.read; PlanImporter.plan; SessionCeiling.warnings](../../Packages/OverreachCore/Sources/AIExchange/PlanImporter.swift) | [PlanSchemaTests](../../Packages/OverreachCore/Tests/AIExchangeTests/PlanSchemaTests.swift), [PlanHybridTests](../../Packages/OverreachCore/Tests/AIExchangeTests/PlanHybridTests.swift), [PlanSessionsTests](../../Packages/OverreachCore/Tests/AIExchangeTests/PlanSessionsTests.swift) | Schema fields, catalog and scheduling errors, separate warnings; minutes and meters for plan dose | AIExchange: expose typed diagnostics and file-level results via the same importer. |
| Placement, preview and save | [RunSessionPlacement.days; PlanImport.outcome; PlanImportModel.read / confirm](../../Packages/OverreachCore/Sources/AIExchange/PlanOutcome.swift) | [HybridPlanningTests](../../Packages/OverreachCore/Tests/AnalyticsTests/HybridPlanningTests.swift), [PlanImportOutcomeTests](../../Packages/OverreachCore/Tests/AssistantPresentationTests/PlanImportOutcomeTests.swift), [PlanImportHybridTests](../../Packages/OverreachCore/Tests/AssistantPresentationTests/PlanImportHybridTests.swift) | Dated changes, counts and unresolved slots; persistence after confirmation | Core: project week-by-week dose and compare candidates from the same snapshot; app: retain final preview and confirmation. |

Use the [evidence register](../evidence.md) for rule meaning and limitations, including
effective-set weighting, single-session ceiling, HRV statistic and comparability, localized pain, and session
placement. The compact report carries coverage for each window and preserves evidence levels from Core.

## Synthetic reference case

Use a fixed Gregorian calendar, UTC, with Monday week start and an analysis date of 2027-01-03.
Six complete observed weeks ending on the analysis date have 2, 3, 2, 2, 3, 2 logged strength sessions and 0, 1, 2, 1, 0, 2 runs.
Include a duplicate watch run, one run/walk recording with segments, one run without track or continuity data,
and one symptom response that did not settle by the next morning. A seven-day travel week begins 2027-01-18.
Daily walking is usually 75–100 minutes where coverage exists, with two days missing. Include variable sleep,
a missing recovery day and both RMSSD and SDNN on different dates. Use a synthetic catalog plus stable fixture IDs.

Ask for six weeks supporting strength and hypertrophy and a pain-free continuous 5 km. Two strength sessions
are reliable, a third is optional, and up to two short runs fit in normal weeks. During travel only one short
strength slot and no run slots are available. Compare a baseline proposal with a travel-adjusted proposal.
Verify the weekly counts, run deduplication, historical continuity and missing-data flags. Verify that optional
sessions never increase missed commitments and that the travel constraint is visible in the evaluation.
The worked example must preserve the evidence gap for pain and completion of the continuous 5 km goal.

## Deterministic benchmark baseline

The versioned [synthetic benchmark manifest](../../scripts/fixtures/coaching-benchmark/manifest.json) names the
eleven acceptance scenarios, the human review rubric and the fields to record for repeated provider runs. Its
seed and profile version make fixture evolution explicit. The offline [benchmark check](../../scripts/test-coaching-benchmark.py)
runs in Linux CI alongside the CLI contract check. It verifies report period and as-of provenance, validates a
synthetic plan against the published v2 schema, evaluates a feasible two-day strength block, and confirms that an
unknown exercise is rejected by the same catalog-aware importer used by the app.

This is the deterministic baseline, not a model score: it does not call providers, estimate coaching quality, or
claim every scenario has a full athlete-history fixture yet. Repeated model/provider comparisons, cost and latency
capture, and completed scenario histories belong in the end-to-end workflow task (#480). Live calls remain opt-in
and are never required for CI. Human reviewers should rate the rubric per run and retain failures and raw scenario
outcomes; averages alone conceal regressions.

This excerpt is current plan v2 JSON for the goal and one optional run. A complete fixture would also include
the block and available routine references. The travel constraint is an evaluation input. The date and proposal ID are synthetic.

```json
{
  "format": "overreach.plan",
  "version": 2,
  "mode": "extend",
  "goal": {
    "kind": "hybrid",
    "priority": "strength",
    "running": { "distanceMeters": 5000, "aimsForPainFree": true, "continuous": true }
  },
  "runs": [
    { "id": "sample-easy-1", "day": "2027-01-10", "purpose": "easy", "required": false, "durationMinutes": 20 }
  ]
}
```

An illustrative compact analysis envelope carries counts with their window and coverage. The analysis and evaluation
field names below are proposed examples for #475 and #476.

```json
{
  "format": "overreach.analysis",
  "version": 1,
  "asOf": "2027-01-03",
  "timeZone": "UTC",
  "period": { "from": "2026-11-23", "to": "2027-01-03" },
  "strength": { "unit": "sessions/week", "observed": [2, 3, 2, 2, 3, 2], "coveredWeeks": 6 }
}
```

With only that summary as input, an evaluator cannot check the current plan state. For example:

```json
{
  "format": "overreach.plan-evaluation",
  "version": 1,
  "candidate": { "format": "overreach.plan", "version": 2 },
  "unavailableChecks": [{ "code": "missingPlanState", "area": "importSemantics" }]
}
```
