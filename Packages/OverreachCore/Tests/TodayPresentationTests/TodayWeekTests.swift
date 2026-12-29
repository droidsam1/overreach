import Domain
import Fixtures
import Foundation
import PlanPresentation
import PresentationKit
import Testing
import TodayPresentation

private actor WeekSource: MetricsSource {
    nonisolated let kind = DataSourceKind.appleHealth
    let days: [DailyMetrics]
    let activities: [RunActivity]
    private(set) var accessRequests = 0

    init(days: [DailyMetrics], activities: [RunActivity] = []) {
        self.days = days
        self.activities = activities
    }

    func isAvailable() async -> Bool { true }
    func requestAccess() async { accessRequests += 1 }
    func dailyMetrics(in range: ClosedRange<CalendarDay>) async throws -> [DailyMetrics] {
        days.filter { range.contains($0.day) }
    }
    func runs(from start: Date, to end: Date) async throws -> [RunActivity] {
        activities.filter { (start...end).contains($0.startedAt) }
    }
}

private struct OneCheckIn: CheckInRepository {
    let stored: CheckIn
    func checkIn(for day: CalendarDay) async throws -> CheckIn? { day == stored.day ? stored : nil }
    func checkIns(in range: ClosedRange<CalendarDay>) async throws -> [CheckIn] {
        range.contains(stored.day) ? [stored] : []
    }
    func save(_ checkIn: CheckIn) async throws {}
}

private actor RecoveringTodayCheckIns: CheckInRepository {
    private struct Unavailable: Error {}
    private var fails = true
    func recover() { fails = false }
    func checkIn(for day: CalendarDay) async throws -> CheckIn? {
        if fails { throw Unavailable() }
        return nil
    }
    func checkIns(in range: ClosedRange<CalendarDay>) async throws -> [CheckIn] {
        if fails { throw Unavailable() }
        return []
    }
    func save(_ checkIn: CheckIn) async throws {}
}

private struct OneStrengthRecording: RecordedStrengthSource {
    let activity: RecordedStrengthActivity
    func strengthActivities(from start: Date, to end: Date) async -> [RecordedStrengthActivity] { [activity] }
}

@MainActor
@Suite("Today with a week of data")
struct TodayWeekTests {
    private let now = Date(timeIntervalSince1970: 1_790_000_000)
    private let calendar = Calendar(identifier: .gregorian)

    @Test func unreadableCheckInWithholdsGuidanceAndRecoveryRestoresIt() async throws {
        let checkIns = RecoveringTodayCheckIns()
        let source = WeekSource(days: [day(0, sleepHours: 8, hrv: nil, steps: 4_000)])
        let store = TestStore()
        var profile = AthleteProfile()
        profile.deloads = [DeloadRecord(start: CalendarDay(now, calendar: calendar), days: 7)]
        try await store.save(profile)
        let model = TodayModel(
            sources: [source], checkIns: checkIns, profiles: store, workouts: store, calendar: calendar
        )
        await model.load(now: now)
        #expect(model.readinessLevel == .unknown)
        #expect(model.deloadAdvice == nil)
        #expect(model.sleepHours != nil)
        await checkIns.recover()
        await model.load(now: now)
        #expect(model.readinessLevel != .unknown)
        #expect(model.deloadAdvice != nil)
    }

    private func day(_ offset: Int, sleepHours: Double?, hrv: Double?, steps: Int?) -> DailyMetrics {
        var metrics = DailyMetrics(day: CalendarDay(now, calendar: calendar).adding(days: offset, calendar: calendar),
                                   sources: [.appleHealth])
        metrics.sleepSeconds = sleepHours.map { $0 * 3_600 }
        metrics.hrvSDNNMs = hrv
        metrics.steps = steps
        return metrics
    }

    @Test func todayShowsItsValuesAndTheWeekAverages() async throws {
        var today = day(0, sleepHours: 7, hrv: 50, steps: 9_000)
        today.deepSleepSeconds = 1.2 * 3_600
        today.remSleepSeconds = 1.5 * 3_600
        let source = WeekSource(days: [day(-8, sleepHours: 2, hrv: 10, steps: 100), day(-2, sleepHours: 6, hrv: 40, steps: 7_000), today])
        let model = TodayModel(sources: [source], calendar: calendar, format: Format(locale: Locale(identifier: "en_US")))

        await model.load(now: now)

        #expect(model.sleepHours == 7)
        #expect(model.steps == 9_000)
        #expect(model.week.count == 2)  // eight days ago is out of the week
        #expect(model.sleepCaption == "Deep 1.2 h · REM 1.5 h (watch estimate)")
        #expect(model.hrvCaption == "SDNN · 7-day avg 45 ms")
        #expect(model.stepsCaption == "7-day avg 8,000")
        #expect(model.sourcesText == "From Apple Health")
        #expect(!model.showsBodyBattery)
        #expect(!model.showsConnectHealth)
        #expect(model.hrvCoverageNote == "Still building your usual HRV range (SDNN, Apple Health: 2 of 14 comparable readings needed).")
        #expect(model.showsReadinessDetails)
    }

    @Test func withBothWatchesTodayShowsRMSSDAndAveragesOnlyRMSSD() async {
        // Apple's SDNN every night, Garmin's RMSSD tonight and two nights ago (ADR-0025).
        var today = day(0, sleepHours: nil, hrv: 60, steps: nil)
        today.hrvRMSSDMs = 38
        var twoNightsAgo = day(-2, sleepHours: nil, hrv: 58, steps: nil)
        twoNightsAgo.hrvRMSSDMs = 42
        let source = WeekSource(days: [day(-1, sleepHours: nil, hrv: 70, steps: nil), twoNightsAgo, today])
        let model = TodayModel(sources: [source], calendar: calendar, format: Format(locale: Locale(identifier: "en_US")))

        await model.load(now: now)

        #expect(model.hrvMs == 38)
        #expect(model.hrvCaption == "RMSSD · 7-day avg 40 ms")
    }

    @Test func lowHRVShowsTheMeasuredDenominatorAndConfiguredWindow() async {
        let baseline = (6...25).map { day(-$0, sleepHours: nil, hrv: 55, steps: nil) }
        let recent = [0, -1, -3].map { day($0, sleepHours: nil, hrv: 35, steps: nil) }
        let model = TodayModel(
            sources: [WeekSource(days: baseline + recent)],
            readinessSettings: .init(rollingDays: 5), calendar: calendar
        )

        await model.load(now: now)

        #expect(model.readinessLevel == .amber)
        #expect(model.readinessLines.map(\.text) == [
            "HRV (SDNN, Apple Health) below your usual range (3 of 3 comparable readings low in the last 5 days)."
        ])
        #expect(model.hrvCoverageNote == nil)
    }

    @Test func aMissingRecentReadingShowsWhyHRVWasSkipped() async {
        let baseline = (7...25).map { day(-$0, sleepHours: nil, hrv: 55, steps: nil) }
        let model = TodayModel(
            sources: [WeekSource(days: baseline + [day(-1, sleepHours: nil, hrv: 35, steps: nil)])], calendar: calendar
        )

        await model.load(now: now)

        #expect(model.readinessLevel == .unknown)
        #expect(model.showsReadinessCard)
        #expect(model.hrvCoverageNote == "Too few comparable HRV readings (SDNN, Apple Health) in the last 7 days (1 available, 3 needed).")
    }

    @Test func aSourceOutageSaysWhenHRVWasLastRead() async {
        // The watch stopped syncing ten days ago: the series has a baseline but nothing recent (ADR-0032).
        let baseline = (10...40).map { day(-$0, sleepHours: nil, hrv: 55, steps: nil) }
        let model = TodayModel(
            sources: [WeekSource(days: baseline)], calendar: calendar,
            format: Format(locale: Locale(identifier: "en_US"))
        )

        await model.load(now: now)

        #expect(model.readinessLevel == .unknown)
        #expect(model.showsReadinessCard)
        let note = model.hrvCoverageNote ?? ""
        #expect(note.hasPrefix("HRV not used today: no recent reading (SDNN, Apple Health). The latest was on"))
    }

    @Test func lowHRVExplainsTheComparisonWithoutInventingMissingNightsOrWorkouts() async {
        let days = (0...30).map { offset in
            let hrv: Double? = switch offset {
            case 0...3: 34
            case 4, 6: nil
            default: 43
            }
            var value = day(-offset, sleepHours: offset == 0 ? 7.6 : nil, hrv: hrv, steps: nil)
            value.restingHeartRate = offset == 0 ? 60 : 59
            return value
        }
        let model = TodayModel(sources: [WeekSource(days: days)], calendar: calendar,
                               format: Format(locale: Locale(identifier: "en_US")))
        await model.load(now: now)

        #expect(model.readinessLevel == .amber)
        #expect(model.readinessSummary?.contains("4 of 5 comparable readings low in the last 7 days") == true)
        #expect(model.readinessLines.first?.kind == .supporting)
        #expect(model.readinessAdvice == "Keep it easy today. Run at a pace you can talk at, or lift with light effort.")
        #expect(model.readinessLines.first?.text.contains("4 of 5 comparable readings low") == true)
        #expect(model.readinessLines.first?.source?.absoluteString == "https://doi.org/10.3390/ijerph181910299")
        #expect(model.readinessObservations.contains {
            $0.kind == .context && $0.text == "Sleep last night was 7.6 h."
        })
        #expect(model.readinessObservations.contains {
            $0.kind == .context
                && $0.text == "Resting heart rate today is within your usual range (60 bpm, baseline average 59 bpm)."
        })
        #expect(model.readinessTrainingContext == nil)
        let hrv = model.readinessSources.first
        #expect(hrv?.title == "Sleep HRV (SDNN, Apple Health)")
        #expect(hrv?.details.contains("5 usable readings in the last 7 days.") == true)
    }

    @Test func showsOnlyWorkoutsFromTheDayBeforeTheLatestComparableReading() async throws {
        let days = (0...25).map { offset in
            day(-offset, sleepHours: nil, hrv: offset == 0 ? nil : (offset < 7 ? 32 : 50), steps: nil)
        }
        let older = RunActivity(id: "prior-workout", source: .appleHealth, name: "Intervals",
                                startedAt: days[2].day.startDate(in: calendar).addingTimeInterval(18 * 3_600),
                                durationSeconds: 1_800, distanceMeters: 4_000)
        let sameDay = RunActivity(id: "same-day", source: .appleHealth, name: "Not before the reading",
                                  startedAt: days[1].day.startDate(in: calendar).addingTimeInterval(18 * 3_600),
                                  durationSeconds: 1_800, distanceMeters: 4_000)
        let model = TodayModel(sources: [WeekSource(days: days, activities: [sameDay, older])], calendar: calendar)
        await model.load(now: now)

        let context = try #require(model.readinessTrainingContext)
        #expect(context.workouts.count == 1)
        #expect(context.workouts.first?.contains("Intervals") == true)
        #expect(model.readinessObservations.contains {
            $0.kind == .unavailable && $0.text == "Resting heart rate is unavailable for today."
        })
        #expect(model.readinessObservations.contains {
            $0.kind == .unavailable && $0.text == "Sleep data for last night is unavailable."
        })
    }

    @Test func theDevicesEstimatesSayWhatTheyAre() {
        let model = TodayModel(sources: [], calendar: calendar, format: Format(locale: Locale(identifier: "en_US")))

        #expect(model.vo2MaxCaption == "Watch estimate, follow the trend")
        #expect(model.bodyBatteryCaption == "Garmin's estimate")
        #expect(model.stressCaption == "Garmin's estimate")
    }

    @Test func readinessReasonsOfferFurtherReading() async {
        var days = (1...20).map { day(-$0, sleepHours: 7.5, hrv: 55, steps: nil) }
        days.append(day(0, sleepHours: 4, hrv: 55, steps: nil))
        let model = TodayModel(sources: [WeekSource(days: days)], calendar: calendar)

        await model.load(now: now)

        let sleep = model.readinessLines.first { $0.text.hasPrefix("Short sleep") }
        #expect(sleep?.readings.isEmpty == false)
        #expect(sleep?.readings.allSatisfy { $0.url.host?.contains("fitnessrevolucionario") == true } == true)
    }

    @Test func connectingAsksForAccessAndReloads() async {
        let source = WeekSource(days: [])
        let model = TodayModel(sources: [source], calendar: calendar)
        await model.load(now: now)
        #expect(model.showsConnectHealth)

        await model.connectHealth(now: now)
        #expect(await source.accessRequests == 1)
    }

    @Test func todaysCheckInFeedsTheReadinessLight() async {
        let todayKey = CalendarDay(now, calendar: calendar)
        let checkIns = OneCheckIn(stored: CheckIn(day: todayKey, isSick: true))
        let model = TodayModel(sources: [WeekSource(days: [])], checkIns: checkIns, calendar: calendar)

        await model.load(now: now)

        #expect(model.readinessLevel == .red)
        #expect(model.readinessAdvice == "Rest today. Ease back into training once you feel well again.")
        #expect(
            model.readinessLines.map(\.text) == ["Marked as sick in today's check-in. Rest until the symptoms ease."]
        )
        #expect(model.readinessLines.first?.evidence == EvidenceLevel.limited.displayName)
    }

    @Test func shortSleepExplainsTheAmberLight() async {
        let model = TodayModel(
            sources: [WeekSource(days: [day(0, sleepHours: 5, hrv: nil, steps: nil)])], calendar: calendar,
            format: Format(locale: Locale(identifier: "en_US"))
        )

        await model.load(now: now)

        #expect(model.readinessLevel == .amber)
        #expect(model.readinessLines.map(\.text) == ["Short sleep: 5 h."])
        #expect(model.readinessLines.map(\.evidence) == [EvidenceLevel.moderate.displayName])
    }

    @Test func withoutDataTheLightSaysWhatItNeeds() async {
        let model = TodayModel(sources: [WeekSource(days: [])], calendar: calendar)

        await model.load(now: now)

        #expect(model.readinessLevel == .unknown)
        #expect(model.readinessAdvice == "Not enough data yet to judge today.")
        #expect(model.readinessLines.count == 1)
    }

    @Test func amberShowsALighterExampleFromTheNextUndatedRoutine() async throws {
        let squat = Exercise(name: "Squat", primaryMuscles: [.quadriceps], equipment: .barbell)
        let newExercise = Exercise(name: "New exercise", primaryMuscles: [.glutes])
        let first = Routine(name: "First", exerciseIDs: [squat.id])
        let next = Routine(name: "Lower body", exerciseIDs: [squat.id, newExercise.id], prescriptions: [
            RoutinePrescription(exerciseID: squat.id, scheme: .linearLoad(sets: 4, reps: 6, targetRPE: 8)),
        ])
        let previous = StrengthSession(
            name: first.name, startedAt: now.addingTimeInterval(-3 * 86_400), endedAt: now.addingTimeInterval(-250_000),
            entries: [ExerciseEntry(exerciseID: squat.id, sets: [WorkoutSet(weightKg: 70, reps: 6, rpe: 8)])],
            routineID: first.id
        )
        let store = TestStore(exercises: [squat, newExercise], sessions: [previous], routines: [first, next])
        let block = TrainingBlock(focus: .strength, start: day(-40, sleepHours: nil, hrv: nil, steps: nil).day,
                                  plannedWeeks: 8, isDeclared: true, routineIDs: [first.id, next.id])
        try await store.save(AthleteProfile(declaredBlocks: [block]))
        try await store.save(ProgressionSettings(scheme: .linearLoad(sets: 3, reps: 10, targetRPE: 9), incrementKg: 2.5),
                             for: squat.id)
        let model = TodayModel(sources: [WeekSource(days: [day(0, sleepHours: 5, hrv: nil, steps: nil)])], profiles: store,
                               workouts: store, exercises: store, routines: store, progression: store, calendar: calendar)

        await model.load(now: now)

        #expect(model.strengthOption == nil)
        #expect(model.nextAction == .startStrength(next))
        #expect(model.offersLightLiftChoice(for: next))
        #expect(!model.offersLightLiftChoice(for: first))
        #expect(model.primaryActionTitle() == "Start Lower body")
        model.setShowsOptionalStrength(true)
        let option = try #require(model.strengthOption)
        #expect(option.heading == "Up next in your plan · Lower body")
        #expect(option.exerciseRows.map(\.title) == ["Squat"])
        #expect(option.exerciseRows.first?.reference == "Usual target · 4 × 6 at 70 kg")
        #expect(option.exerciseRows.first?.suggestion == "Easy option · 2 × 6, with at least 4 reps left")
        #expect(await store.sessions(from: .distantPast, to: now) == [previous])
    }

    @Test func amberWithoutAPlanUsesTheMostRecentFamiliarSession() async throws {
        let squat = Exercise(name: "Squat", primaryMuscles: [.quadriceps])
        let previous = StrengthSession(
            name: "Gym", startedAt: now.addingTimeInterval(-86_400), endedAt: now.addingTimeInterval(-82_800),
            entries: [ExerciseEntry(exerciseID: squat.id, sets: Array(repeating: WorkoutSet(reps: 8, rpe: 5), count: 3))]
        )
        let store = TestStore(exercises: [squat], sessions: [previous])
        let model = TodayModel(sources: [WeekSource(days: [day(0, sleepHours: 5, hrv: nil, steps: nil)])],
                               workouts: store, exercises: store, calendar: calendar)
        await model.load(now: now)

        model.setShowsOptionalStrength(true)
        let option = try #require(model.strengthOption)
        #expect(option.heading == "Based on a recent session · Gym")
        #expect(option.exerciseRows.first?.suggestion == "Easy option · 1 × 8, with at least 5 reps left")
    }

    @Test func alreadyCompletedStrengthAndSicknessHideTheOption() async {
        let today = CalendarDay(now, calendar: calendar)
        let now = today.startDate(in: calendar).addingTimeInterval(12 * 3_600)
        let source = WeekSource(days: [day(0, sleepHours: 5, hrv: nil, steps: nil)])
        let store = TestStore()
        let recording = RecordedStrengthActivity(id: "gym", source: .garmin, startedAt: now.addingTimeInterval(-3_600),
                                                 durationSeconds: 3_000)
        let trained = TodayModel(sources: [source], workouts: store,
                                 recordedStrength: OneStrengthRecording(activity: recording), calendar: calendar)
        await trained.load(now: now)
        #expect(trained.readinessLevel == .amber)
        #expect(!trained.canRequestStrengthOption)
        #expect(trained.strengthOption == nil)

        let sick = TodayModel(sources: [source], checkIns: OneCheckIn(stored: CheckIn(day: today, isSick: true)),
                              workouts: store, calendar: calendar)
        await sick.load(now: now)
        #expect(sick.readinessLevel == .red)
        #expect(sick.nextAction == .rest)
        #expect(sick.primaryActionTitle() == "Rest today")
        #expect(!sick.canRequestStrengthOption)
        #expect(sick.strengthOption == nil)

        let overnight = StrengthSession(name: "Late lift", startedAt: now.addingTimeInterval(-45_000),
                                        endedAt: now.addingTimeInterval(-42_000))
        let logged = TodayModel(sources: [source], workouts: TestStore(sessions: [overnight]), calendar: calendar)
        await logged.load(now: now)
        #expect(logged.readinessLevel == .amber)
        #expect(!logged.canRequestStrengthOption)
        #expect(logged.strengthOption == nil)
    }

    @Test func anEmptyHistoryOffersAnEffortCueWithoutInventingAnExercise() async throws {
        let source = WeekSource(days: [day(0, sleepHours: 5, hrv: nil, steps: nil)])
        let model = TodayModel(sources: [source], workouts: TestStore(), calendar: calendar)
        await model.load(now: now)

        model.setShowsOptionalStrength(true)
        let option = try #require(model.strengthOption)
        #expect(option.heading == nil)
        #expect(option.exerciseRows.isEmpty)
        #expect(option.guidance.contains("at least four reps left"))
    }

    @Test(arguments: [6.0, 7.0, nil] as [Double?])
    func amberDoubleDayUsesComparableEasySetsAlongsideTheRun(rpe: Double?) async throws {
        let squat = Exercise(name: "Squat", primaryMuscles: [.quadriceps])
        let routine = Routine(name: "Lower", exerciseIDs: [squat.id], prescriptions: [
            RoutinePrescription(exerciseID: squat.id, scheme: .linearLoad(sets: 4, reps: 6, targetRPE: 8)),
        ])
        let rotation = Routine(name: "Undated", exerciseIDs: [squat.id])
        let previous = StrengthSession(
            name: rotation.name, startedAt: now.addingTimeInterval(-86_400), endedAt: now.addingTimeInterval(-82_800),
            entries: [ExerciseEntry(exerciseID: squat.id, sets: [WorkoutSet(weightKg: 70, reps: 6, rpe: 8)])]
        )
        let easySets = Array(repeating: WorkoutSet(weightKg: 60, reps: 6, rpe: rpe), count: 2)
        let easyStart = now.addingTimeInterval(-3 * 86_400)
        let easySession = StrengthSession(
            name: routine.name, startedAt: easyStart, endedAt: easyStart.addingTimeInterval(3_600),
            entries: [ExerciseEntry(exerciseID: squat.id, sets: easySets)]
        )
        let store = TestStore(exercises: [squat], sessions: [easySession, previous], routines: [routine, rotation])
        let today = CalendarDay(now, calendar: calendar)
        let run = PlannedRun(day: today, purpose: .intervals, durationMinutes: 40)
        let assignment = PlannedStrength(day: today, routineID: routine.id)
        var goal = TrainingGoal(kind: .hybrid, running: RunningGoal(distanceMeters: 5_000), nextRun: run)
        goal.setStrengthSchedule([assignment])
        let block = TrainingBlock(focus: .strength, start: today, isDeclared: true, routineIDs: [rotation.id])
        let profile = AthleteProfile(goal: goal, declaredBlocks: [block])
        try await store.save(profile)
        let source = WeekSource(days: [day(0, sleepHours: 5, hrv: nil, steps: nil)], activities: [RunActivity(
            id: "past-run", source: .appleHealth, startedAt: now.addingTimeInterval(-2 * 86_400),
            durationSeconds: 2_400, distanceMeters: 6_000
        )])
        let model = TodayModel(sources: [source], profiles: store, workouts: store, exercises: store, routines: store,
                               progression: store, calendar: calendar)

        await model.load(now: now)

        #expect(model.readinessLevel == .amber)
        #expect(model.scheduledStrengthToday?.id == assignment.id)
        #expect(model.scheduledStrengthToday?.title == "Strength · Lower")
        #expect(model.scheduledRunsToday.map(\.id) == [run.id])
        #expect(model.nextAction == .startStrength(routine))
        #expect(model.primaryActionTitle() == "Start Lower")
        #expect(model.runningOption?.advice == "Try 15 min at a conversational pace in place of the planned session.")
        #expect(model.runningOption?.adjustment?.original == run)
        #expect(model.runningOption?.adjustment?.minutes == 15)
        #expect(!model.canRequestStrengthOption)
        let comparison = try #require(model.strengthOption)
        #expect(comparison.heading == nil)
        #expect(comparison.exerciseRows.first?.reference == "Usual target · 4 × 6 at 70 kg")
        let suggestion = rpe == 6 ? "Easy option · 2 × 6, start at 60 kg with at least 4 reps left"
            : "Easy option · 2 × 6, with at least 4 reps left"
        #expect(comparison.exerciseRows.first?.suggestion == suggestion)
        #expect(await store.profile() == profile)
        #expect(Set(await store.sessions(from: .distantPast, to: now).map(\.id)) == [previous.id, easySession.id])
    }

    @Test(arguments: [
        (false, false, 1), (true, false, 1), (false, true, 1), (false, false, 2),
    ])
    func todayHonorsTheWeeklyStrengthTarget(datedStrength: Bool, optionalRun: Bool, target: Int) async throws {
        let start = CalendarDay(year: 2026, month: 11, day: 19)
        let friday = start.adding(days: 1, calendar: calendar)
        let fridayNoon = friday.startDate(in: calendar).addingTimeInterval(12 * 3_600)
        let thursdayNoon = start.startDate(in: calendar).addingTimeInterval(12 * 3_600)
        let routine = Routine(name: "Transition A")
        let finished = StrengthSession(name: routine.name, startedAt: thursdayNoon,
                                       endedAt: thursdayNoon.addingTimeInterval(3_600), routineID: routine.id)
        let block = TrainingBlock(focus: .mixed, start: start, plannedWeeks: 1, isDeclared: true,
                                  routineIDs: [routine.id], sessionsPerWeek: target,
                                  minSessionsPerWeek: target == 2 ? 1 : nil)
        let store = TestStore(sessions: [finished], routines: [routine])
        var goal = TrainingGoal(kind: .hybrid, running: RunningGoal(distanceMeters: 5_000))
        if datedStrength { goal.setStrengthSchedule([PlannedStrength(day: friday, routineID: routine.id)]) }
        if optionalRun {
            goal.setRunningSchedule([PlannedRun(day: friday, purpose: .easy, durationMinutes: 20, isOptional: true)])
        }
        try await store.save(AthleteProfile(goal: goal, declaredBlocks: [block]))
        var metrics = DailyMetrics(day: friday, sources: [.appleHealth])
        metrics.sleepSeconds = 8 * 3_600
        let model = TodayModel(sources: [WeekSource(days: [metrics])], profiles: store, workouts: store,
                               routines: store, calendar: calendar)

        await model.load(now: fridayNoon)

        #expect(model.readinessLevel == .green)
        // The week card counts the required minimum, including when a block aims for more.
        if datedStrength {
            #expect(model.nextAction == .startStrength(routine))
        } else if optionalRun {
            switch model.nextAction {
            case .reviewRun, .runEasy: break
            default: Issue.record("Offer the optional run after meeting the strength target")
            }
            #expect(model.scheduledRunsToday.first?.title.contains("Optional") == true)
        } else {
            #expect(model.nextAction == .rest)
            #expect(model.heroTitle == "Weekly strength goal complete.")
            #expect(model.yourWeek?.summary == "1 of 1 sessions")
            #expect(!model.canRequestStrengthOption)
            #expect(model.strengthChoices.isEmpty)
        }
    }

    @Test func todayAndPlanAgreeWhenOnlyTheBlockWeekStrengthTargetIsMet() async throws {
        let wednesday = CalendarDay(year: 2026, month: 12, day: 9)
        let friday = wednesday.adding(days: 2, calendar: calendar)
        let monday = wednesday.adding(days: 5, calendar: calendar)
        let mondayNoon = monday.startDate(in: calendar).addingTimeInterval(12 * 3_600)
        let routine = Routine(name: "Block strength")
        let block = TrainingBlock(focus: .mixed, start: wednesday, plannedWeeks: 1, isDeclared: true,
                                  routineIDs: [routine.id], sessionsPerWeek: 2, minSessionsPerWeek: 2)
        var goal = TrainingGoal(kind: .hybrid, running: RunningGoal(distanceMeters: 5_000))
        goal.setRunningSchedule([PlannedRun(day: monday, purpose: .rest)])
        let profile = AthleteProfile(goal: goal, declaredBlocks: [block])
        func session(_ day: CalendarDay) -> StrengthSession {
            let started = day.startDate(in: calendar).addingTimeInterval(8 * 3_600)
            return StrengthSession(name: routine.name, startedAt: started,
                                   endedAt: started.addingTimeInterval(3_600), routineID: routine.id)
        }
        var metrics = DailyMetrics(day: monday, sources: [.appleHealth])
        metrics.sleepSeconds = 8 * 3_600
        let source = WeekSource(days: [metrics])

        let rolloverStore = TestStore(sessions: [session(wednesday), session(friday)], routines: [routine])
        try await rolloverStore.save(profile)
        let rollover = TodayModel(sources: [source], profiles: rolloverStore, workouts: rolloverStore,
                                  routines: rolloverStore, calendar: calendar)
        await rollover.load(now: mondayNoon)

        let plan = PlanModel(
            profiles: rolloverStore, workouts: rolloverStore, exercises: rolloverStore,
            progression: rolloverStore, routines: rolloverStore, clock: { mondayNoon }, calendar: calendar
        )
        await plan.load()

        #expect(rollover.yourWeek?.summary == "0 of 2 sessions")
        #expect(rollover.nextAction == .rest)
        #expect(rollover.heroTitle != "Weekly strength goal complete.")
        #expect(plan.progress?.week?.title == "This week: 0 of 2 sessions")
        #expect(plan.undatedStrengthRemainingCount == 2)
        #expect(plan.pendingBlockStrength == nil)
    }

    @Test func aDatedStrengthRestDaySuppressesTheUndatedSuggestion() async throws {
        let today = CalendarDay(now, calendar: calendar)
        let run = PlannedRun(day: today, purpose: .rest)
        var goal = TrainingGoal(kind: .hybrid, running: RunningGoal(distanceMeters: 5_000), nextRun: run)
        goal.setStrengthSchedule([PlannedStrength(day: today)])
        let store = TestStore()
        try await store.save(AthleteProfile(goal: goal))
        let model = TodayModel(sources: [WeekSource(days: [day(0, sleepHours: 5, hrv: nil, steps: nil)])],
                               profiles: store, workouts: store, calendar: calendar)

        await model.load(now: now)

        #expect(model.readinessLevel == .amber)
        #expect(model.scheduledStrengthToday?.title == "Strength rest day")
        #expect(model.scheduledRunsToday.first?.title == "Running rest day")
        #expect(!model.canRequestStrengthOption)
        #expect(model.strengthOption == nil)
        #expect(model.runningOption == nil)
    }

    @Test func aPendingRaceSuppressesTheOptionalLift() async throws {
        let today = CalendarDay(now, calendar: calendar)
        let goal = TrainingGoal(kind: .hybrid, nextRun: PlannedRun(day: today, purpose: .race))
        let store = TestStore()
        try await store.save(AthleteProfile(goal: goal))
        let source = WeekSource(days: [day(0, sleepHours: 5, hrv: nil, steps: nil)])
        let model = TodayModel(sources: [source], profiles: store, workouts: store, calendar: calendar)

        await model.load(now: now)

        #expect(model.readinessLevel == .amber)
        #expect(!model.canRequestStrengthOption)
        #expect(model.strengthOption == nil)
    }

    @Test(arguments: [true, false])
    func assignedRoutineShowsCompletedOnlyWhenItsSessionHasFinished(isFinished: Bool) async throws {
        let today = CalendarDay(now, calendar: calendar)
        let midday = today.startDate(in: calendar).addingTimeInterval(12 * 3_600)
        let routine = Routine(name: "Upper")
        let recorded = StrengthSession(name: routine.name, startedAt: midday.addingTimeInterval(-3_600),
                                       endedAt: isFinished ? midday.addingTimeInterval(-300) : nil,
                                       routineID: routine.id)
        var goal = TrainingGoal(kind: .hybrid)
        goal.setStrengthSchedule([PlannedStrength(day: today, routineID: routine.id)])
        let store = TestStore(sessions: [recorded], routines: [routine])
        try await store.save(AthleteProfile(goal: goal))
        let model = TodayModel(sources: [WeekSource(days: [day(0, sleepHours: 5, hrv: nil, steps: nil)])],
                               profiles: store, workouts: store, routines: store, calendar: calendar)

        await model.load(now: midday)

        #expect(model.readinessLevel == .amber)
        #expect(model.scheduledStrengthToday?.title == "Strength · Upper")
        #expect(model.scheduledStrengthToday?.status == (isFinished ? "Completed" : nil))
        #expect(model.strengthOption == nil)
    }

    @Test func appliesTheEasyRunToTodaysPlannedSession() async throws {
        let today = CalendarDay(now, calendar: calendar)
        let first = today.adding(days: -2, calendar: calendar)
        let run = PlannedRun(day: today, purpose: .intervals, durationMinutes: 40, distanceMeters: 8_000,
                             prescription: .init(repetitions: 6), originalDay: first)
        let tomorrow = PlannedRun(day: today.adding(days: 1, calendar: calendar), purpose: .long, durationMinutes: 90)
        var goal = TrainingGoal(kind: .hybrid, running: RunningGoal(distanceMeters: 5_000))
        goal.setRunningSchedule([run, tomorrow])
        let store = TestStore()
        try await store.save(AthleteProfile(goal: goal))
        let source = WeekSource(days: [day(0, sleepHours: 5, hrv: nil, steps: nil)], activities: [RunActivity(
            id: "past-run", source: .appleHealth, startedAt: now.addingTimeInterval(-12 * 86_400),
            durationSeconds: 2_400, distanceMeters: 6_000
        )])
        let model = TodayModel(sources: [source], profiles: store, calendar: calendar)
        await model.load(now: now)
        let adjustment = try #require(model.runningOption?.adjustment)
        #expect(model.nextAction == .runEasy(minutes: 15))
        #expect(model.primaryActionTitle() == "Run 15 min easy")
        #expect(adjustment.runID == run.id)
        #expect(adjustment.applyTitle == "Change to 15 min easy")

        await store.setFailing(true)
        await model.applyRunningAdjustment(now: now)
        #expect(model.choiceSaveError != nil)
        #expect(await store.profile().goal?.scheduledRuns.first == run)
        await store.setFailing(false)
        await model.retryChoiceSave()
        #expect(model.choiceSaveError == nil)

        let saved = try #require(await store.profile().goal?.scheduledRuns)
        #expect(saved.map(\.id) == [run.id, tomorrow.id])
        #expect(saved[0] == PlannedRun(id: run.id, day: today, purpose: .easy, durationMinutes: 15, originalDay: first))
        #expect(saved[1] == tomorrow)
        #expect(model.runningOption?.adjustment == nil)
    }

    @Test func keepingTheRunCancelsAFailedAdjustmentRetry() async throws {
        let today = CalendarDay(now, calendar: calendar)
        let run = PlannedRun(day: today, purpose: .intervals, durationMinutes: 40)
        var goal = TrainingGoal(kind: .hybrid, running: RunningGoal(distanceMeters: 5_000))
        goal.setRunningSchedule([run])
        let store = TestStore()
        try await store.save(AthleteProfile(goal: goal))
        let source = WeekSource(days: [day(0, sleepHours: 5, hrv: nil, steps: nil)], activities: [RunActivity(
            id: "past-run", source: .appleHealth, startedAt: now.addingTimeInterval(-12 * 86_400),
            durationSeconds: 2_400, distanceMeters: 6_000
        )])
        let model = TodayModel(sources: [source], profiles: store, calendar: calendar)
        await model.load(now: now)
        #expect(model.runningOption?.adjustment != nil)
        await store.setFailing(true)
        await model.applyRunningAdjustment(now: now)
        #expect(model.choiceSaveError != nil)
        model.keepPlannedRun(now: now)
        await store.setFailing(false)
        await model.retryChoiceSave()
        #expect(model.choiceSaveError == nil)
        #expect(await store.profile().goal?.scheduledRuns == [run])
    }

    @Test func keepingThePlannedRunSavesNothingAndHidesTheProposalForToday() async throws {
        let today = CalendarDay(now, calendar: calendar)
        let goal = TrainingGoal(kind: .hybrid, running: RunningGoal(distanceMeters: 5_000),
                                nextRun: PlannedRun(day: today, purpose: .intervals, durationMinutes: 40))
        let store = TestStore()
        let profile = AthleteProfile(goal: goal)
        try await store.save(profile)
        let source = WeekSource(days: [day(0, sleepHours: 5, hrv: nil, steps: nil)], activities: [RunActivity(
            id: "past-run", source: .appleHealth, startedAt: now.addingTimeInterval(-12 * 86_400),
            durationSeconds: 2_400, distanceMeters: 6_000
        )])
        let model = TodayModel(sources: [source], profiles: store, calendar: calendar)
        await model.load(now: now)
        #expect(model.runningOption?.adjustment != nil)

        model.keepPlannedRun(now: now)
        await model.load(now: now)

        #expect(model.runningOption == nil)
        #expect(await store.profile() == profile)
    }

    @Test func comparesTheConcreteEasyRunWithTodaysHybridPlan() async throws {
        let today = CalendarDay(now, calendar: calendar)
        let store = TestStore()
        let goal = TrainingGoal(kind: .hybrid, running: RunningGoal(distanceMeters: 5_000, targetSeconds: 900),
                                nextRun: PlannedRun(day: today, purpose: .intervals, durationMinutes: 40))
        try await store.save(AthleteProfile(goal: goal))
        let source = WeekSource(days: [day(0, sleepHours: 5, hrv: nil, steps: nil)], activities: [RunActivity(
            id: "past-run", source: .appleHealth, startedAt: now.addingTimeInterval(-12 * 86_400),
            durationSeconds: 2_400, distanceMeters: 6_000
        )])
        let model = TodayModel(sources: [source], profiles: store, calendar: calendar)

        await model.load(now: now)

        #expect(model.readinessLevel == .amber)
        #expect(model.runningOption?.goal == "Run 5 km in 15:00")
        #expect(model.runningOption?.plan == "Today's running plan · Intervals · 40 min")
        #expect(model.runningOption?.adjustment?.original == goal.nextRun)
        #expect(model.runningOption?.adjustment?.minutes == 30)
        #expect(model.runningOption?.isOptional == false)
        #expect(model.runningOption?.advice == "Try 30 min at a conversational pace in place of the planned session.")
        #expect(try await store.profile().goal == goal)
    }

    @Test func anOrdinaryDistanceGoalAfterALongRunUsesRecentMinutes() async throws {
        let store = TestStore()
        var goal = TrainingGoal(kind: .hybrid, running: RunningGoal(distanceMeters: 10_000))
        func run(daysAgo: Int, kilometers: Double) -> RunActivity {
            RunActivity(
                id: "run-\(daysAgo)", source: .appleHealth,
                startedAt: now.addingTimeInterval(-Double(daysAgo) * 86_400),
                durationSeconds: kilometers * 360, distanceMeters: kilometers * 1_000
            )
        }
        let long = run(daysAgo: 2, kilometers: 10)
        var report = RunPainReport(long)
        report.answer(during: 0, after: 0, settledByMorning: nil)
        goal.record(report)
        try await store.save(AthleteProfile(goal: goal))
        let runs = [run(daysAgo: 7, kilometers: 7), run(daysAgo: 5, kilometers: 7), long]
        let source = WeekSource(days: [day(0, sleepHours: 8, hrv: nil, steps: nil)], activities: runs)
        let model = TodayModel(sources: [source], profiles: store, calendar: calendar)
        await model.load(now: now)

        #expect(model.readinessLevel == .green)
        let option = try #require(model.runningOption)
        #expect(option.isOptional)
        #expect(option.advice == "If you want to run today, try 30 min at a conversational pace.")
        #expect(option.context?.contains("3 recent runs") == true)
        #expect(!model.hasRunWalkGuidance)
    }

    @Test(arguments: [false, true])
    func aPainFreeGoalShowsTheRunWalkExampleInOneLine(continuous: Bool) async throws {
        let store = TestStore()
        let running = RunningGoal(distanceMeters: 5_000, aimsForPainFree: true, requiresContinuousRunning: continuous)
        var goal = TrainingGoal(kind: .hybrid, running: running)
        try await store.save(AthleteProfile(goal: goal))
        let source = WeekSource(days: [day(0, sleepHours: 5, hrv: nil, steps: nil)], activities: [RunActivity(
            id: "past-run", source: .appleHealth, startedAt: now.addingTimeInterval(-2 * 86_400),
            durationSeconds: 900, distanceMeters: 2_000
        )])
        let model = TodayModel(sources: [source], profiles: store, calendar: calendar)

        await model.load(now: now)

        #expect(model.runningOption?.advice
            == "If you want to run today, try 2 × (0.5 km easy · walk 0.25 km) · 0.5 km easy.")
        #expect(model.runningOption?.evidence == EvidenceLevel.heuristic.displayName)
        #expect(model.hasRunWalkGuidance)

        goal.setRunningSchedule([PlannedRun(day: CalendarDay(now, calendar: calendar), purpose: .rest)])
        try await store.save(AthleteProfile(goal: goal))
        await model.load(now: now)
        #expect(!model.hasRunWalkGuidance)
    }

    @Test(arguments: [false, true])
    func repeatedBlocksExplainMissingAnswers(answered: Bool) async throws {
        let store = TestStore()
        let running = RunningGoal(distanceMeters: 5_000, aimsForPainFree: true, requiresContinuousRunning: true)
        var goal = TrainingGoal(kind: .hybrid, running: running)
        let run = RunActivity(id: "sparse", source: .appleHealth, startedAt: now.addingTimeInterval(-2 * 86_400),
                              durationSeconds: 900, distanceMeters: answered ? 2_090 : 2_000)
        var report = RunPainReport(run)
        if answered {
            report.answer(during: 0, after: 0, settledByMorning: nil)
        }
        goal.record(report)
        try await store.save(AthleteProfile(goal: goal))
        let source = WeekSource(days: [day(0, sleepHours: 5, hrv: nil, steps: nil)], activities: [run])
        let model = TodayModel(sources: [source], profiles: store, calendar: calendar,
                               format: Format(locale: Locale(identifier: "en_US")))
        await model.load(now: now)
        let option = try #require(model.runningOption)
        #expect(option.advice == "If you want to run today, try 2 × (0.5 km easy · walk 0.25 km) · 0.5 km easy.")
        #expect(option.explanation?.contains(answered ? "Longest recent session used: 2.09 km."
                                                     : "Longest recent session used: 2 km.") == true)
        #expect(option.explanation?.contains("Repeat your current running stretches.") == true)
        #expect(option.explanation?.contains(answered ? "Running continuity was not recorded."
                                                     : "Running continuity and symptom answers are missing.") == true)
        #expect(model.hasRunWalkGuidance)
        goal.setRunningSchedule([PlannedRun(day: CalendarDay(now, calendar: calendar), purpose: .rest)])
        try await store.save(AthleteProfile(goal: goal))
        await model.load(now: now)
        #expect(!model.hasRunWalkGuidance)
    }

    @Test func verifiedContinuousRunExplainsTheLongerStretch() async throws {
        let store = TestStore()
        let running = RunningGoal(distanceMeters: 5_000, aimsForPainFree: true, requiresContinuousRunning: true)
        var goal = TrainingGoal(kind: .hybrid, running: running)
        let run = RunActivity(id: "continuous", source: .garmin, startedAt: now.addingTimeInterval(-2 * 86_400),
                              durationSeconds: 900, distanceMeters: 2_000, runWalk: .init(
                                running: .init(distanceMeters: 2_000, durationSeconds: 900, segments: 1,
                                               longestSegmentMeters: 2_000)
                              ))
        var report = RunPainReport(run)
        report.answer(during: 0, after: 0, settledByMorning: nil)
        goal.record(report)
        try await store.save(AthleteProfile(goal: goal))
        let source = WeekSource(days: [day(0, sleepHours: 5, hrv: nil, steps: nil)], activities: [run])
        let model = TodayModel(sources: [source], profiles: store, calendar: calendar,
                               format: Format(locale: Locale(identifier: "en_US")))
        await model.load(now: now)
        let option = try #require(model.runningOption)
        #expect(option.advice.contains("2.2 km easy"))
        #expect(option.explanation?.contains("Your running stretch grows by a small step.") == true)
    }

    @Test func reachingTheGoalDistanceDoesNotClaimTheStretchGrew() async throws {
        let store = TestStore()
        var goal = TrainingGoal(kind: .hybrid, running: RunningGoal(
            distanceMeters: 2_050, aimsForPainFree: true, requiresContinuousRunning: true
        ))
        let run = RunActivity(id: "continuous", source: .garmin, startedAt: now.addingTimeInterval(-2 * 86_400),
                              durationSeconds: 900, distanceMeters: 2_050, runWalk: .init(
                                running: .init(distanceMeters: 2_050, durationSeconds: 900, segments: 1,
                                               longestSegmentMeters: 2_050)
                              ))
        var report = RunPainReport(run)
        report.answer(during: 0, after: 0, settledByMorning: nil)
        goal.record(report)
        try await store.save(AthleteProfile(goal: goal))
        let source = WeekSource(days: [day(0, sleepHours: 5, hrv: nil, steps: nil)], activities: [run])
        let model = TodayModel(sources: [source], profiles: store, calendar: calendar,
                               format: Format(locale: Locale(identifier: "en_US")))
        await model.load(now: now)
        let option = try #require(model.runningOption)
        #expect(option.explanation?.contains("Repeat your current running stretches.") == true)
        #expect(option.explanation?.contains("Your running stretch grows") == false)
    }
}
