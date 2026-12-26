import Domain
import Fixtures
import Foundation
import Testing
import TrainingServices
import WorkoutPresentation

private actor FailingWorkouts: WorkoutRepository {
    private struct ReadFailed: Error {}

    func sessions(from start: Date, to end: Date) async throws -> [StrengthSession] { throw ReadFailed() }
    func save(_ session: StrengthSession) async throws { throw ReadFailed() }
    func deleteSession(id: UUID) async throws { throw ReadFailed() }
}

private actor RecoveringWorkoutCheckIns: CheckInRepository {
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

private struct WorkoutShortSleep: MetricsSource {
    let kind = DataSourceKind.appleHealth
    let day: CalendarDay
    func isAvailable() async -> Bool { true }
    func dailyMetrics(in range: ClosedRange<CalendarDay>) async throws -> [DailyMetrics] {
        var metrics = DailyMetrics(day: day, sources: [.appleHealth])
        metrics.sleepSeconds = 5 * 3_600
        return [metrics]
    }
    func runs(from start: Date, to end: Date) async throws -> [RunActivity] { [] }
}

private actor CheckIns: CheckInRepository {
    let stored: [CheckIn]
    init(_ stored: [CheckIn]) { self.stored = stored }
    func checkIn(for day: CalendarDay) async throws -> CheckIn? { stored.first { $0.day == day } }
    func checkIns(in range: ClosedRange<CalendarDay>) async throws -> [CheckIn] {
        stored.filter { range.contains($0.day) }
    }
    func save(_ checkIn: CheckIn) async throws {}
}

@MainActor
@Suite("Plan follow-up in Train")
struct PlanFollowUpTests {
    private let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC") ?? .current
        return calendar
    }()

    private let squat = Exercise(name: "Squat", primaryMuscles: [.quadriceps], equipment: .barbell)
    private let upper = Routine(name: "Upper")
    private let lower = Routine(name: "Lower")
    private let full = Routine(name: "Full body")
    private let start = CalendarDay(year: 2027, month: 1, day: 4)

    @Test func unavailableCheckInWithholdsRecoveryProposalUntilReadRecovers() async throws {
        let sessions = [0, 2].map {
            StrengthSession(name: "Upper", startedAt: date($0), routineID: upper.id)
        }
        let store = TestStore(exercises: [squat], sessions: sessions, routines: [upper, lower, full])
        var profile = AthleteProfile()
        profile.declaredBlocks = [block]
        try await store.save(profile)
        let checkIns = RecoveringWorkoutCheckIns()
        let now = date(4)
        let loader = TrainingRecordLoader(
            sources: [WorkoutShortSleep(day: start.adding(days: 4, calendar: calendar))],
            activity: [], checkIns: checkIns,
            workouts: store, exercises: store, recordedStrength: nil, routines: store, progression: store, cycle: nil
        )
        let model = RoutinesModel(
            routines: store, exercises: store, profiles: store, workouts: store, checkIns: checkIns,
            training: loader, calendar: calendar, clock: { now }
        )
        await model.load()
        #expect(model.planChecks.isEmpty)
        #expect(model.upNext != nil)
        await checkIns.recover()
        await model.load()
        #expect(model.planChecks.count == 1)
        #expect(model.planChecks.first?.reason.contains("Short sleep") == true)
    }

    private var block: TrainingBlock {
        TrainingBlock(
            focus: .strength, start: start, plannedWeeks: 6, isDeclared: true, name: "Strength",
            routineIDs: [upper.id, lower.id, full.id]
        )
    }

    private func date(_ offset: Int) -> Date {
        start.adding(days: offset, calendar: calendar).startDate(in: calendar).addingTimeInterval(18 * 3_600)
    }

    private func model(
        sessionDays: [Int], today: Int, checkIns: [CheckIn] = [], blockStart: CalendarDay? = nil
    ) async throws -> (RoutinesModel, TestStore) {
        let sessions = sessionDays.map { day in
            StrengthSession(
                name: "Upper", startedAt: date(day), endedAt: date(day).addingTimeInterval(3_600), routineID: upper.id
            )
        }
        let store = TestStore(exercises: [squat], sessions: sessions, routines: [upper, lower, full])
        var profile = AthleteProfile()
        var activeBlock = block
        if let blockStart { activeBlock.start = blockStart }
        profile.declaredBlocks = [activeBlock]
        try await store.save(profile)
        let now = date(today)
        let model = RoutinesModel(
            routines: store, exercises: store, profiles: store, workouts: store, checkIns: CheckIns(checkIns),
            calendar: calendar, clock: { now }
        )
        await model.load()
        return (model, store)
    }

    @Test func showsThisWeeksSessions() async throws {
        let (model, _) = try await model(sessionDays: [0, 2, 4, 7], today: 9)
        #expect(model.upNext?.weekProgress == "This week: 1 of 3 strength sessions")
        #expect(model.planChecks.isEmpty)
    }

    @Test func workoutLabelsTheCalendarCountSeparatelyFromTheBlockReviewWeek() async throws {
        let wednesday = start.adding(days: 2, calendar: calendar)
        let (model, _) = try await model(
            sessionDays: [2, 4, 6, 8, 11, 14], today: 15, blockStart: wednesday
        )
        #expect(model.upNext?.weekProgress == "This week: 1 of 3 strength sessions")
        let interval = expectedBlockInterval(year: 2027, month: 1, from: 13, to: 19, calendar: calendar)
        #expect(model.upNext?.detail == "Strength · week 2 of 6 · \(interval)")
    }

    @Test func failedWorkoutHistoryIsNotShownAsZero() async throws {
        let store = TestStore(exercises: [squat], routines: [upper, lower, full])
        try await store.save(AthleteProfile(declaredBlocks: [block]))
        let now = date(3)
        let model = RoutinesModel(
            routines: store, exercises: store, profiles: store, workouts: FailingWorkouts(),
            calendar: calendar, clock: { now }
        )

        await model.load()

        #expect(model.calendarStrengthProgress == "Strength history unavailable")
        #expect(model.upNext == nil)
        #expect(model.planChecks.isEmpty)
    }

    @Test func proposesAndAppliesFewerSessionsAndALongerBlock() async throws {
        let (model, store) = try await model(sessionDays: [1, 8, 15], today: 22)
        #expect(model.planChecks.map(\.text) == [
            "Plan 1 sessions a week instead of 3.",
            "Add 2 weeks to “Strength” to make up for missed sessions.",
        ])
        #expect(model.planChecks[0].reason.hasSuffix("(coaching heuristic)"))
        #expect(model.planChecks[0].dosePreview.contains(
            "Weekly dose is unknown; equal-volume outcomes cannot be inferred."
        ))
        #expect(model.planChecks[1].reason.hasSuffix("(coaching heuristic)"))
        #expect(!model.planChecks[0].readings.isEmpty)  // frequency: volume and frequency readings
        #expect(model.planChecks[1].readings.isEmpty)   // a heuristic with nothing curated
        #expect(model.planChecks.map(\.actionTitle) == ["Plan 1 a week", "Add 2 weeks"])

        // Extending once is enough: the same missed sessions are not offered again.
        await model.accept(model.planChecks[1])
        #expect(try await store.profile().declaredBlocks.first?.plannedWeeks == 8)
        #expect(model.planChecks.map(\.actionTitle) == ["Plan 1 a week"])

        await model.accept(model.planChecks[0])
        let saved = try #require(try await store.profile().declaredBlocks.first)
        #expect(saved.sessionsPerWeek == 1)
        #expect(model.upNext?.weekProgress == "This week: 0 of 1 strength sessions")
        #expect(model.planChecks.isEmpty)  // one a week is on track
    }

    @Test func adviceWithoutChangesAfterABreakOrAnIllness() async throws {
        let (afterBreak, _) = try await model(sessionDays: [0, 2], today: 20)
        #expect(afterBreak.planChecks.map(\.text) == [
            "18 days since your last session. Keep the plan and ease back in.",
        ])
        #expect(afterBreak.planChecks.first?.actionTitle == nil)

        let ill = CheckIn(day: start.adding(days: 22, calendar: calendar), isSick: true)
        let (whileIll, _) = try await model(sessionDays: [1, 8, 15], today: 22, checkIns: [ill])
        #expect(whileIll.planChecks.first?.reason.hasSuffix("(limited evidence)") == true)
        #expect(whileIll.planChecks.count == 1)
    }

    @Test(arguments: [TrainingFocus.strength, .hypertrophy])
    func previewsActualDoseBeforeAcceptingAndLeavesDeclinedPlanIntact(focus: TrainingFocus) async throws {
        let routines = (1...3).map { index in
            Routine(name: "Day \(index)", exerciseIDs: [squat.id], prescriptions: [
                .init(exerciseID: squat.id, scheme: .linearLoad(sets: 3, reps: 8, targetRPE: 8)),
            ])
        }
        var plan = block
        plan.focus = focus
        plan.routineIDs = routines.map(\.id)
        let sessions = [1, 8, 15].map {
            StrengthSession(name: "Squat", startedAt: date($0), routineID: routines[0].id)
        }
        let store = TestStore(exercises: [squat], sessions: sessions, routines: routines)
        var profile = AthleteProfile()
        profile.declaredBlocks = [plan]
        try await store.save(profile)
        let now = date(22)
        let model = RoutinesModel(
            routines: store, exercises: store, profiles: store, workouts: store,
            calendar: calendar, clock: { now }
        )
        await model.load()
        let check = try #require(model.planChecks.first)
        #expect(check.dosePreview.contains("Target rotation average: 9 → 3 working sets/week."))
        #expect(check.dosePreview.contains(
            "This removes 6 working sets/week on average. Equal gains are not guaranteed."
        ))
        #expect(check.dosePreview.contains { $0.contains("strength may benefit from more frequent practice") })
        #expect(!check.reason.contains("nearly the same strength"))
        // Reading or declining the proposal never changes the plan, routines or logged work.
        await model.load()
        #expect(try await store.profile().declaredBlocks == [plan])
        #expect(try await store.allRoutines() == routines)
        await model.accept(check)
        #expect(try await store.profile().declaredBlocks.first?.sessionsPerWeek == 1)
        #expect(try await store.allRoutines() == routines)
        #expect(try await store.sessions(from: date(0), to: now) == sessions)
    }

    // MARK: Daily recovery

    private func recoveryModel(
        _ readiness: Readiness?, sessionDays: [Int] = [0, 2], today: Int = 4, hasBlock: Bool = true
    ) async throws -> (RoutinesModel, TestStore) {
        let sessions = sessionDays.map { StrengthSession(name: "Upper", startedAt: date($0), routineID: upper.id) }
        let store = TestStore(exercises: [squat], sessions: sessions, routines: [upper, lower, full])
        var profile = AthleteProfile()
        profile.declaredBlocks = hasBlock ? [block] : []
        try await store.save(profile)
        let now = start.adding(days: today, calendar: calendar).startDate(in: calendar).addingTimeInterval(20 * 3_600)
        let model = RoutinesModel(
            routines: store, exercises: store, profiles: store, workouts: store, checkIns: CheckIns([]),
            readiness: { _, _ in readiness }, calendar: calendar, clock: { now }
        )
        await model.load()
        return (model, store)
    }

    @Test func aLowerLightExplainsWhyTodaysSessionShouldBeEasier() async throws {
        let amber = Readiness(level: .amber, reasons: [.hrvBelowBaseline(nights: 3), .hrvMayReflectCycle])
        let (model, store) = try await recoveryModel(amber)
        let check = try #require(model.planChecks.first)
        #expect(model.planChecks.count == 1)
        #expect(check.text == "Keep Lower easy today.")
        #expect(check.reason == "HRV below your usual range. (moderate evidence)")  // context reasons are left out
        #expect(check.actionTitle == nil)
        #expect(!check.readings.isEmpty)
        #expect(try await store.profile().declaredBlocks == [block])  // the plan stays as entered
        #expect(model.upNext?.title == "Lower")
    }

    @Test func aRedLightAndWarningSignsProposeARecoveryDayAndRest() async throws {
        let elevated = Readiness(level: .red, reasons: [.restingHeartRateElevated(bpmAboveBaseline: 8)])
        let (red, _) = try await recoveryModel(elevated)
        #expect(red.planChecks.first?.text
            == "Make Lower a recovery day: a walk or a very easy session. If you lift, keep it light (RPE 6 or less).")
        #expect(red.planChecks.first?.reason == "Resting HR 8 bpm above your usual. (moderate evidence)")

        let (warning, _) = try await recoveryModel(Readiness(level: .red, reasons: [.exerciseWarningSigns]))
        #expect(warning.planChecks.first?.text == "Skip Lower today and reassess how you feel.")
        #expect(warning.planChecks.first?.reason == "Symptoms to discuss with a clinician (limited evidence)")
    }

    @Test func normalOrUnavailableReadingsAddNoProposal() async throws {
        for readiness in [Readiness(level: .green), Readiness(level: .unknown, reasons: [.missingData]), nil] {
            let (model, _) = try await recoveryModel(readiness)
            #expect(model.planChecks.isEmpty)
        }
    }

    @Test func noProposalWithoutAnActiveBlockOrAfterTrainingToday() async throws {
        let (noBlock, _) = try await recoveryModel(Readiness(level: .red), hasBlock: false)
        #expect(noBlock.planChecks.isEmpty)
        #expect(noBlock.upNext == nil)
        let (trained, _) = try await recoveryModel(Readiness(level: .red), sessionDays: [0, 2, 4], today: 4)
        #expect(trained.planChecks.isEmpty)
    }
}
