# Training services: one source of truth per question

Status: tasks 1–5 implemented (reviewed 2026-11-21). Decision: ADR-0035.

## Continue from here

Continue with [breaks per discipline](deloads-and-breaks.md#3-breaks-per-discipline-counted-automatically).

## Inventory of drift

Found on `main` at 569b67f (2026-11-21). Line numbers move; search for the names.

| Question | Where it is answered today | How the answers differ |
| --- | --- | --- |
| Last deload or break | `DeloadAdvice.make` (`profile.deloads.last?.start`), `PlanAnalysis.run` (latest planned deload's end) | Start vs end, `last` vs `max`; see the run reading below. Today showed 51 weeks, Plan 2. |
| Deload week in progress | `DeloadAdvice.make`, `WorkoutModel` (`deloadPlan`), `PlanAnalysis.run` | Three copies of the same date check; the workout's plan comes from `DeloadAdvisor.Settings()` defaults. |
| Runs in a range | `TodayModel.readRecentRuns`, `PlanModel.analyse`, `HistoryRunReadings.load`, `AskAIModel.runs` | Today asks unavailable sources and marks any error as failed; Plan and Assistant skip unavailable ones; Assistant drops errors silently; History keeps three states. Deduplication happens in some callers and again inside `DeloadDetection`. |
| Daily metrics | `TodayModel` (merged per day, source priority), `AskAIModel.metrics` | The Assistant sends one row per source and day, unmerged, as `docs/ai-exchange.md` documents; both now read through `SourceReader`. |
| Stalled lifts | `WorkoutModel`, `PlanAnalysis.run`, `DeloadAdvisor`, `ContextPackBuilder` | Different settings fallbacks (skip the lift, or a 2.5 kg default) and different lift sets (all, main, any). |
| Progression settings for an exercise | 13 call sites build `settings[id] ?? ProgressionSettings(for:)` or `ProgressionSettings(incrementKg: 2.5)` | Same as above; routine prescriptions are applied in `DeloadDetection` only. |
| Recovery signals ("HRV low") | `ReadinessRules` (readings), `RecoveryTrend` (days of 7-day trend) | Same words for two measures. |
| History windows | `DeloadDetection.historyDays` read by `TodayModel` and `PlanModel`; Assistant and History choose their own | Each screen decides how much history a rule needs. |

The rules themselves (`DeloadDetection`, `DeloadAdvisor`, `StallDetection`, `ReadinessRules`) exist once. The
drift is in what feeds them and how they are combined, which is the job of an application layer.

## Shared strength planning (#744)

`StrengthPlanningAssessment` in `TrainingServices` owns focused calendar and block strength queries consumed by
Today and Plan. The calendar query enriches shared `WeekProgress` with a typed strength count and optional
completion (nil when its session read is unavailable). The block query returns target completion and the pending
rotation candidate. The calendar week uses the injected user's `Calendar`; block rotation uses the seven-day period
starting at the block's own start. These periods must not be collapsed: a block target can be met while the calendar
week still owes required strength.

Inputs name the session use for calendar progress, block target completion, and rotation ordering separately.
Callers preserve their established source windows: Today uses `Snapshot.allSessions` for calendar and block counts,
and `record.sessions` for rotation ordering; Plan passes its analysis read to both. The service suppresses target
and candidate answers when the session read is unavailable while retaining calendar context for other planned
activity. Today still applies its same-day assignment, eligible-window and booking precedence; Plan still hides a
candidate already scheduled in the block week. `StrengthPlanningAssessmentTests` fixes these semantics with a
midweek rollover fixture: a block starting 30 December, with two completed sessions, reaches its 2-session target
by Monday 4 January while the new calendar week remains at 0/2.

## Progress period consumers

| Surface | Count | Period shown |
| --- | --- | --- |
| Today week card | Required strength and runs | User-calendar week |
| Plan week line | Required strength and runs | User-calendar week |
| Workout `Up next` | Required strength | User-calendar week, with strength named |
| Plan `Current block` | Block week number | Seven days from block start |
| Recovery & Progress imported plan rows | Sessions by block week | Block week number and date interval |
| AI exchange week rows | Calendar summary and planned work | `start` and `end` dates in the user's calendar |

`This week` is reserved for calendar-week answers. A block week keeps its own number and date interval in Progress;
its session counts never stand in for the calendar count in Workout. A failed session read is unavailable, not zero.
When another surface displays one of these facts, reuse `StrengthPlanningAssessment.calendar` and test both surfaces
against the same fixture. Add a row and a cross-model assertion to `RecordedActivityIntegrationTests` when a new
screen displays a training period; add a seeded simulator assertion for its final SwiftUI label in `App/UITests`.
The repository check prevents direct presentation calls to the block-strength rules now wrapped by the service.

## Cross-screen audit (#881)

At `7a54c95c`, compare the same athlete, calendar, cutoff, source choices and filters. The earlier inventory
describes historical problems. This audit follows five current questions from input to display. Paths below
start in `Packages/OverreachCore/Sources/`. Screen files use `Presentation/<Screen>Presentation/<File>.swift`
with the screen named in the text. Test paths start in `Packages/OverreachCore/Tests/`.

### Recovery — what is today's readiness?

**Shared rule, confirmed mismatch in Workout follow-up.** In `TrainingServices/TrainingRecordLoader.swift`,
`TrainingRecordLoader.load` collects merged daily metrics, the profile's cycle context and check-ins.
In `TrainingServices/DailyAssessment.swift`, `ReadinessAssessment.historyRange` includes today and 88 prior
days by default (148 with cycle tracking). The extra 28 days support comparisons. In
`Analytics/ReadinessRules.swift`, `ReadinessRules.readiness` uses a 60-day baseline by default, up to 120 days
for phase matching. Only today's check-in counts. Without an evaluable signal the result is unknown with
`missingData`. A failed check-in range and failed day fallback can also leave a nil answer (#889).

- Today maps `DailyAssessment.readiness` to the light and reasons in `TodayModel.swift`. Assistant's
  `AskAIModel.prepare` in `AskAIModel.swift` uses the full assessment even for a shorter export.
  `AIExchange/ContextToday.swift` maps `ContextPack.Today` to a level and selected rule names.
  The export guard checks `localReadFailed`, which excludes check-in failures.
- Trends uses `ReadinessAssessment.assess` for recovery readings in `RecoveryProgressModel.swift`.
  Plan's `PlanModel.swift` and Today use `TrainingRecord.weekReplan` in `TrainingServices/WeekReplanReview.swift`
  for a proposal using seven daily assessments. History supplies no second readiness verdict.
- Workout's `RoutinesModel.loadUpNext` in `RoutinesModel.swift` takes readiness for a due routine from the
  snapshot but reads yesterday and today again for `PlanReviewer.review` in `Analytics/PlanReview.swift`.
  Yesterday's illness deliberately affects follow-up. Losing that information on the second read is a defect.

**Reproducer (#890, static trace).** Fix noon UTC on a day with an active block, one routine due and no session
done. Inject one scripted check-in repository into both loader and model as in `App/Sources/AppContainer.swift`
at the repository root. Return yesterday sick and today well on the first range call. Throw on the second.
The snapshot retains yesterday's illness, but the second call falls back to an empty list and `planChecks`
loses `restWhileIll`. Return both entries twice as a control. Existing tests isolate the two rules in
`AnalyticsTests/PlanReviewTests.swift` (`illnessComesFirst`) and `TrainingServicesTests/WeekReplanReviewTests.swift`
(`consecutiveReadinessUsesTheDailyCheckInRules`). See also `AnalyticsTests/ReadinessRulesTests.swift` (`noDataIsUnknown`).

### Load — how heavy were the last seven days relative to usual?

**Shared comparison, intentional display differences.** `TrainingRecord.weeklyLoadComparison` in
`TrainingServices/DailyAssessment.swift` passes completed lifts, deduplicated runs (reported effort or heart
rate with reserve) and extra walking to `Workload.weeklyComparison` in `Analytics/WeeklyTrainingLoad.swift`.
Compare days −6 through today against one third of days −27 through −7 (`Analytics/Workload.swift`,
`usualStartOffset`). Missing effort can use typical effort by discipline. Unestimated sessions, inadequate
measured coverage, a failed run read or no usual week suppress the ratio. Without a profile both views skip it.

- Trends maps `RecoveryProgressModel.showWeeklyLoad` to `WeeklyLoadReading` and `WeeklyLoadGapText` in
  `RecentLoad.swift`. It shows the ratio, zone and estimation detail or a reason for missing data.
  No usual week stays silent. Cycling and swimming totals are separate. Their coaching effect remains
  [#862](https://github.com/droidsam1/overreach/issues/862).
- `Analytics/DeloadAdvisor.swift` (`DeloadAdvisor.proposal`) can use a spike as one signal. Today maps it
  through `DeloadAdvice.make` in `DeloadAdvice.swift` to a load reading. Assistant exports `weeklyLoadSpike`
  on a proposal via `ContextPack.Today`. Plan, Workout and History present no independent copy of this ratio.
- `TrainingServicesTests/WeeklyLoadComparisonTests.swift` covers `aFailedRunReadIsNotALightWeek`.
  `TrendsPresentationTests/WeeklyLoadReadingTests.swift` covers `missingDataExplainsTheAbsenceButNoHistoryStaysSilent`.
  **Unverified risk.** A throwing workout store yields empty sessions plus `sessionsFailed` on the snapshot.
  The comparison sees only the record and can still use runs. Trends sets a separate `trainingReadNote`.

### Weekly adherence — how much required strength remains this calendar week?

**Shared, with intentional period differences.** In `TrainingServices/StrengthPlanningAssessment.swift`,
`StrengthPlanningAssessment.calendar` takes `WeekProgress` or its inputs (schedule, sessions, block context,
calendar and now). Dated assignments and optional work affect the required count. With unavailable sessions,
the typed strength answer keeps the plan but has nil `done`, `remaining` and `targetMet`.

Today uses `TodayModel.loadWeekProgress` in `TodayModel.swift` and `TodayWeek.summary` in `TodayWeek.swift`
for combined session progress. Plan's `PlanProgress.swift` maps the week to a fraction in `PlanProgress.weekLine`.
`PlanModel.undatedStrengthRemainingCount` hides the fallback on a failed session read or pending block slot.
The block-relative rotation described above answers a different question. Workout suggests routines, History
lists sessions, Trends tracks performance and Assistant exports context. None supplies this remaining count.
See `TrainingServicesTests/StrengthPlanningAssessmentTests.swift` for
`datedAndOptionalStrengthKeepTheirCalendarRules` and `midweekBlockRolloverKeepsCalendarAdherenceAndBlockRotationDistinct`.

### Exercise progress — is a lift currently stalled?

**Shared rule, different exercise selection.** `Analytics/LiftStatus.swift` (`LiftStatus.assess`) limits eligible
exposures to 365 days (`Analytics/ProgressionTargets.swift`, `historyWindow`). Without one in the last 28 days
it returns `notEnoughData`. `assessAll` uses progression-eligible history, stored settings and the latest
eligible session's routine and focus. Unfinished exercises are excluded from progression.

- `Analytics/PlanAnalysis.swift` (`PlanAnalysis.run`) counts current lifts to unblock. Today uses them as
  deload inputs via `DeloadAssessment.assess` in `TrainingServices/DailyAssessment.swift`. Assistant's
  `AIExchange/ContextPackBuilder.swift` (`ContextPackBuilder.trends`) uses earlier sessions too, exports
  exercises from the selected period and suppresses stalls outside the current selection.
- Workout applies the active session settings in `WorkoutModel.swift` and maps stalled status to
  `stallSuggestions`. Trends' `PerformanceProgress.strengthOptions` in `PerformanceProgress.swift` selects
  exercises visible in the chart window but assesses status at now. History shows the underlying sessions.
  **Unverified risk.** Trends picks the latest completed session containing the exercise for routine context,
  even if that entry was unfinished. `ExerciseExposure.history` in `Analytics/ExerciseExposure.swift` skips
  that entry for the exposure itself.
- See `AnalyticsTests/LiftStatusTests.swift` (`unfinishedExercisesAreLeftOutAsInTheLogger`) and
  `TodayPresentationTests/DeloadAdviceTests.swift` (`sameRoutineHasTheSameStallStatusAcrossSurfaces`).

### Activity totals — on how many distinct days did the athlete train?

**Shared day type, separate projections.** Under [ADR-0072](../adr/0072-shared-recorded-day.md), compare only
overlapping local days. `TrainingServices/RecordedDay.swift` (`TrainingRecord.recordedDays`) groups completed
strength sessions, resolved watch recordings, runs and cardio by start day from local midnight through the
cutoff. Two rides keep two references, one cycling marker and one trained day. Steps or rest alone yield none.

- Today uses `TodayWeekCompletedSessions.recordedDays` in `TodayWeekCompletedSessions.swift` for the calendar
  week through now. `TodayWeek.swift` maps `recordedSports` to cells. Its summary counts trained days only
  without planned sessions. Otherwise it counts session completion. A ride cannot complete a run.
- History's `HistoryRecordedDays.swift` (`HistoryModel.recordedDays`) groups the unfiltered timeline, excluding
  walks. `HistoryCalendarRecordedDays.swift` (`HistoryCalendarRecordedDays.make`) groups the selected month
  through the cutoff for markers and detail. Missing records supply no marker. **Unverified risk.** Today
  can restore a finished linked run from a scheduled completion when the source run is absent. History's
  grouping functions receive no such schedule. These inputs differ even at the same cutoff.
- Plan's `completedTrainingCalendarRows` in `PlanProgress.swift` covers strength and runs. Workout logging,
  Trends discipline totals and Assistant's period export do not report this distinct-day total.
  See `TrainingServicesTests/RecordedDayTests.swift` and `RecordedActivityIntegrationTests/RecordedDayParityTests.swift`
  (`mixedDayPreservesActivitiesIdentityCountsAndOrderedMarkers`, `plannedRunAndLoggedRestRemainDistinctFromARide`).

### Follow-ups by user impact

1. **Incomplete recovery guidance** (unverified risk, [#889](https://github.com/droidsam1/overreach/issues/889)).
   TrainingServices should distinguish an unreadable day from a successful empty check-in. Make both reads
   throw, then recover with a sick check-in. Assert incomplete guidance followed by red, including Assistant.
2. **Lost illness advice** (confirmed, [#890](https://github.com/droidsam1/overreach/issues/890)).
   WorkoutPresentation should reuse snapshot history. In the reproducer require one range call and a rest row.
3. **Partial weekly load** (unverified). TrainingServices should carry strength availability into the comparison.
   With measured runs in both windows and a throwing workout store, require a gap and no spike. Retry with
   a successful empty store and expect a running-only ratio. #888 covers Workout suggestions separately.
4. **Missing source run** (unverified, [#869](https://github.com/droidsam1/overreach/issues/869)).
   TrainingServices should define whether snapshot-only runs count as recorded. Add a linked completion with
   no source run to the parity suite. Require agreement or a labelled plan-only entry, then restore the run
   and require one reference per view.
5. **Lift context after an unfinished entry** (unverified). TrendsPresentation should check prescription
   selection against `LiftStatus.assessAll`. Append an unfinished entry under a different prescription to a
   stalled lift. Require unchanged status for identical settings and eligible history.

## Target shape

```
Presentation (Today, Plan, Workout, History, Assistant)   AIExchange
                 \                                       /
                  TrainingServices   (reads sources, composes rules, answers questions)
                  /                \
            Analytics (pure rules)   Domain (entities, source and repository protocols)
```

`TrainingServices` exposes one entry point per question, for example:

```swift
public struct TrainingServices: Sendable {
    public init(sessions: any WorkoutRepository, profiles: any ProfileRepository, exercises: any ExerciseRepository,
                progression: any ProgressionSettingsRepository, routines: any RoutineRepository,
                metrics: [any MetricsSource], recordedStrength: (any RecordedStrengthSource)?,
                activity: [any ActivitySource], calendar: Calendar)

    public func runs(in range: ClosedRange<Date>) async -> SourceReading<[RunActivity]>
    public func dailyMetrics(in range: ClosedRange<CalendarDay>) async -> SourceReading<[DailyMetrics]>
    public func recoveryStatus(on day: CalendarDay) async -> RecoveryStatus
    public func liftStatus(on day: CalendarDay) async -> [LiftStatus]
    public func deloadRecommendation(on day: CalendarDay) async -> DeloadRecommendation?
}
```

Names and signatures are a starting point. `SourceReading` carries the values, the sources read and those that
failed, so screens can show provenance (ADR-0032). `App/Sources/AppContainer.swift` builds one instance and passes
it to every model that needs it.

## Implementation backlog

### 1. Module and shared reading

- [x] Add the `TrainingServices` target and library to `Packages/OverreachCore/Package.swift` (depends on `Domain`,
  `Analytics`) and a test target.
- [x] Move run reading into it (`SourceReader`): skip unavailable sources, record an available source that throws as
  failed, remove duplicates with `RunDeduplication`. Same for daily metrics (merged per day in source order, as
  `TodayModel` did). Watch strength recordings and walks (`ActivitySource`) are read in one call each and move with
  the services that use them (tasks 2–4).
- [x] Switch `TodayModel`, `PlanModel`, `HistoryRunReadings` and `AskAIModel` to it. Task 4 preserves the
  Assistant's rows per source.
- [x] Tests with fake sources: unavailable, failing, duplicated runs, two sources for one day.

Finish line: presentation reads runs through `SourceReader` and daily metrics through `TrainingRecordLoader`.

### 2. Recovery status

Shipped as pure rules in `Analytics` (`RecoveryHistory`), since they need no reading of their own; the inputs to
`DeloadDetection` move into `TrainingServices` with task 4.

- [x] `RecoveryHistory.lastRecovery` (last day and kind; discipline once deloads task 3 lands) and
  `RecoveryHistory.deloadInProgress`.
- [x] Use them in `DeloadAdvice`, `PlanAnalysis` and `WorkoutModel`; `DeloadAdvisor.proposal` takes the last
  recovery instead of `lastDeload` plus `detectedDeloads`. The week without repeat advice follows any recovery.
- [x] Without any recovery, the interval signal says how much history there is (`noDeloadInHistory`).
- [x] Tests: `RecoveryHistoryTests`; in `DeloadAdviceTests`, Today and `PlanAnalysis` count from the same deload,
  and an accepted deload gives no interval signal.

### 3. Lift status and progression settings

Shipped as pure rules in `Analytics`, as in task 2.

- [x] `ProgressionTargets.settings(for:stored:focus:prescription:)` is the one resolver: stored settings, else the
  exercise default (2.5 kg increment when the exercise left the catalog), the focus's scheme, and a routine's
  prescription on top. `DeloadDetection`, `SessionReview`, `PlanAnalysis`, the deload advice and preview, and the
  plan importer use it. `ProgressionSettings(for:)` stays only where a screen compares with the defaults before
  saving.
- [x] `LiftStatus` per exercise: settings in use (from the latest session that trained it: its routine's
  prescription and focus), progression history and stall status. `ExposureIndex.progressionExposures` leaves out
  unfinished exercises, as the logger does; Plan used to count them. `WorkoutModel`, `PlanAnalysis`,
  `DeloadAdvice` and `ContextPackBuilder` use it. "Trained recently" comes with deloads task 2.
- [x] Tests: `LiftStatusTests` (unfinished exercises, routine prescription, missing exercise).
  `DeloadAdviceTests` checks the same routine in Today, Plan, Workout and the AI context with recent and stale
  history. Each surface requires an eligible exposure in the last 28 days for a current stall.

Finish line: outside `Analytics`, `StallDetection.status` has no callers and `ProgressionSettings(for:)` only
compares with defaults.

### 4. Readiness and the deload recommendation

- [x] `ReadinessAssessment` (history window and the readiness call) and `DeloadAssessment` (in progress, proposal or
  break to confirm, with `TrainingRecord` as its input) live in `TrainingServices`. `TodayModel` and `DeloadAdvice`
  only format them. The history window now always covers the 7 days the recovery signals judge plus their full
  baseline; without cycle tracking it used to stop at 60 days.
- [x] `SourceReader.dailyMetricsBySource` keeps the AI context's documented rows per day and source (task 1 had
  merged them, which dropped Apple Watch SDNN on days with Garmin HRV).
- [x] A `TrainingRecord` loader in `TrainingServices` that reads, for a day, the year of sessions, exercises,
  settings, routines, runs, watch recordings, merged metrics, the week's check-ins, walks and the cycle context.
  `TodayModel` and `AskAIModel` use it; `AppContainer` passes `AskAIModel` the activity and cycle sources it lacks.
  Today and Plan use the same completion criterion for `DeloadDetection`. The Assistant preserves the selected
  export period while it assesses Today over the full baseline.
- [x] Give the AI context pack the same readiness and deload answers Today shows: an optional `today` field
  (readiness level and reasons, deload state and signals, as rule names), documented in `docs/ai-exchange.md`
  (optional field, version stays 1). `AIExchange` may depend on `TrainingServices`.
- [x] Distinct names for the per-reading and 7-day-trend HRV counts (`RecoveryTrend.hrvLowDays` and its text);
  Today calls the deload signal the 7-day HRV average.

Finish line: the AI context and Today state the same readiness level and deload proposal for the same day.

Check-in coverage is tracked independently for the requested history window and for today. A successful range read
is authoritative, including an empty range, and avoids a second point read. If the range fails, a successful point
read (including `nil`) establishes today's answer while historical coverage remains failed. If both reads fail,
today's check-in is unavailable; Today shows incomplete readiness, Workout withholds its readiness conclusion, and
Assistant uses its existing unavailable-data path. An unconfigured repository remains voluntary missing input.

### 5. Guard the boundary

- [x] Add a check (`scripts/check-repo.py`) that fails when a file under
  `Packages/OverreachCore/Sources/Presentation` calls `.runs(from`, `.dailyMetrics(in`, `DeloadDetection.`,
  `DeloadAdvisor.`, `StallDetection.status` or `ReadinessRules.readiness`.
- [x] Mark ADR-0035 accepted and add `TrainingServices` to the layout and dependency rules in `AGENTS.md`.

Finish line: the check passes on `main` and fails on a test file that breaks the rule.
