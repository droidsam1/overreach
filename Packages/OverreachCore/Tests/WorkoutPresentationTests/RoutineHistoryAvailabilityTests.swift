import Domain
import Fixtures
import Foundation
import Testing
import TrainingServices
import WorkoutPresentation

private actor SwitchableHistory: WorkoutRepository {
    private struct ReadFailed: Error {}
    private let stored: [StrengthSession]
    private var failing = false
    private(set) var successfulReads = 0

    init(_ stored: [StrengthSession]) { self.stored = stored }
    func fail(_ value: Bool) { failing = value }
    func sessions(from start: Date, to end: Date) throws -> [StrengthSession] {
        if failing { throw ReadFailed() }
        successfulReads += 1
        return stored.filter { $0.startedAt >= start && $0.startedAt <= end }
    }
    func save(_ session: StrengthSession) throws {}
    func deleteSession(id: UUID) throws {}
}

private actor PausedCheckIns: CheckInRepository {
    private var paused: CheckedContinuation<Void, Never>?
    private var started: CheckedContinuation<Void, Never>?
    private var reads = 0

    func waitUntilPaused() async {
        if paused != nil { return }
        await withCheckedContinuation { started = $0 }
    }

    func resume() {
        paused?.resume()
        paused = nil
    }

    func checkIn(for day: CalendarDay) -> CheckIn? { nil }
    func checkIns(in range: ClosedRange<CalendarDay>) async -> [CheckIn] {
        // Only the older load waits; the newer one reads straight through.
        reads += 1
        guard reads == 1 else { return [] }
        await withCheckedContinuation {
            paused = $0
            started?.resume()
            started = nil
        }
        return []
    }

    func save(_ checkIn: CheckIn) throws {}
}

@MainActor
@Suite("Routine history availability")
struct RoutineHistoryAvailabilityTests {
    private let now = Date(timeIntervalSince1970: 1_790_000_000)
    private let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0) ?? .current
        return calendar
    }()

    @Test(arguments: [false, true])
    func failureAndRecoveryPreserveTheSuccessfulRotation(useLoader: Bool) async throws {
        let firstRoutine = Routine(name: "A")
        let secondRoutine = Routine(name: "B")
        let today = CalendarDay(now, calendar: calendar)
        let block = TrainingBlock(
            focus: .strength, start: today.adding(days: -2, calendar: calendar),
            plannedWeeks: 4, isDeclared: true, routineIDs: [firstRoutine.id, secondRoutine.id]
        )
        let session = StrengthSession(name: "A", startedAt: now.addingTimeInterval(-86_400),
                                      endedAt: now.addingTimeInterval(-82_800), routineID: firstRoutine.id)
        let history = SwitchableHistory([session])
        let store = TestStore(routines: [firstRoutine, secondRoutine])
        try await store.save(AthleteProfile(declaredBlocks: [block]))
        let loader = TrainingRecordLoader(
            sources: [], activity: [], checkIns: nil, workouts: history, exercises: store,
            recordedStrength: nil, routines: store, progression: nil, cycle: nil
        )
        let fixedNow = now
        let model = RoutinesModel(
            routines: store, exercises: store, profiles: store, workouts: history,
            training: useLoader ? loader : nil, calendar: calendar, clock: { fixedNow }
        )
        await model.load()
        let baseline = model.sections
        let next = model.upNext
        #expect(next?.routine.id == secondRoutine.id)
        #expect(baseline.flatMap(\.rows).filter(\.isNext).map(\.id) == [secondRoutine.id])
        await history.fail(true)
        await model.load()
        #expect(model.historyMessage == "Strength history unavailable")
        #expect(model.upNext == nil)
        #expect(model.planChecks.isEmpty)
        #expect(model.returnAfterBreakDays == nil)
        #expect(model.sections.flatMap(\.rows).allSatisfy { !$0.isNext && $0.lastDone == nil })
        #expect(Set(model.sections.flatMap(\.rows).map(\.id)) == Set([firstRoutine.id, secondRoutine.id]))
        await history.fail(false)
        await model.load()
        #expect(model.historyMessage == nil)
        #expect(model.sections == baseline)
        #expect(model.upNext == next)
    }

    @Test(arguments: [false, true])
    func emptyHistoryOffersTheFirstRoutine(useLoader: Bool) async throws {
        let firstRoutine = Routine(name: "A")
        let secondRoutine = Routine(name: "B")
        let today = CalendarDay(now, calendar: calendar)
        let block = TrainingBlock(
            focus: .strength, start: today.adding(days: -2, calendar: calendar),
            plannedWeeks: 4, isDeclared: true, routineIDs: [firstRoutine.id, secondRoutine.id]
        )
        let store = TestStore(routines: [firstRoutine, secondRoutine])
        try await store.save(AthleteProfile(declaredBlocks: [block]))
        let loader = TrainingRecordLoader(
            sources: [], activity: [], checkIns: nil, workouts: store, exercises: store,
            recordedStrength: nil, routines: store, progression: nil, cycle: nil
        )
        let fixedNow = now
        let model = RoutinesModel(
            routines: store, exercises: store, profiles: store, workouts: store,
            training: useLoader ? loader : nil, calendar: calendar, clock: { fixedNow }
        )
        await model.load()
        #expect(model.historyMessage == nil)
        #expect(model.upNext?.routine.id == firstRoutine.id)
        #expect(model.sections.flatMap(\.rows).filter(\.isNext).map(\.id) == [firstRoutine.id])
        #expect(model.sections.flatMap(\.rows).allSatisfy { $0.lastDone == "Not done yet" })
    }

    @Test(arguments: [false, true])
    func failedReloadClearsAndRestoresReturnGuidance(useLoader: Bool) async throws {
        let routine = Routine(name: "Strength")
        let exercise = UUID()
        let date = CalendarDay(now, calendar: calendar).adding(days: -21, calendar: calendar).startDate(in: calendar)
        let session = StrengthSession(
            name: routine.name, startedAt: date, endedAt: date.addingTimeInterval(1_800),
            entries: [.init(exerciseID: exercise, sets: [.init(weightKg: 50, reps: 6)])], routineID: routine.id
        )
        let history = SwitchableHistory([session])
        let store = TestStore(routines: [routine])
        try await store.save(AthleteProfile())
        let loader = TrainingRecordLoader(
            sources: [], activity: [], checkIns: nil, workouts: history, exercises: store,
            recordedStrength: nil, routines: store, progression: nil, cycle: nil
        )
        let fixedNow = now
        let model = RoutinesModel(
            routines: store, exercises: store, profiles: store, workouts: history,
            training: useLoader ? loader : nil, calendar: calendar, clock: { fixedNow }
        )
        await model.load()
        #expect(model.returnAfterBreakDays == 21)
        await history.fail(true)
        await model.load()
        #expect(model.returnAfterBreakDays == nil)
        await history.fail(false)
        await model.load()
        #expect(model.returnAfterBreakDays == 21)
    }

    @Test(arguments: [false, true])
    func olderSuccessfulLoadCannotRestoreGuidanceAfterFailure(useLoader: Bool) async throws {
        let firstRoutine = Routine(name: "A")
        let secondRoutine = Routine(name: "B")
        let block = TrainingBlock(
            focus: .strength, start: CalendarDay(now, calendar: calendar).adding(days: -2, calendar: calendar),
            plannedWeeks: 4, isDeclared: true, routineIDs: [firstRoutine.id, secondRoutine.id]
        )
        let session = StrengthSession(name: "A", startedAt: now.addingTimeInterval(-86_400),
                                      endedAt: now.addingTimeInterval(-82_800), routineID: firstRoutine.id)
        let history = SwitchableHistory([session])
        let checkIns = PausedCheckIns()
        let store = TestStore(routines: [firstRoutine, secondRoutine])
        try await store.save(AthleteProfile(declaredBlocks: [block]))
        let loader = TrainingRecordLoader(
            sources: [], activity: [], checkIns: checkIns, workouts: history, exercises: store,
            recordedStrength: nil, routines: store, progression: nil, cycle: nil
        )
        let fixedNow = now
        let model = RoutinesModel(
            routines: store, exercises: store, profiles: store, workouts: history, checkIns: checkIns,
            training: useLoader ? loader : nil, calendar: calendar, clock: { fixedNow }
        )
        let olderLoad = Task { await model.load() }
        await checkIns.waitUntilPaused()
        // The loader reads history beside the check-ins: the older load must have read it before it starts failing.
        while await history.successfulReads == 0 { await Task.yield() }
        await history.fail(true)
        await model.load()
        await checkIns.resume()
        await olderLoad.value
        #expect(model.historyMessage == "Strength history unavailable")
        #expect(model.upNext == nil)
        #expect(model.planChecks.isEmpty)
        #expect(model.returnAfterBreakDays == nil)
        #expect(model.sections.flatMap(\.rows).allSatisfy { !$0.isNext && $0.lastDone == nil })
    }

    @Test func failedReloadClearsPreviouslyProposedPlanChanges() async throws {
        let routine = Routine(name: "Strength")
        let today = CalendarDay(now, calendar: calendar)
        let start = today.adding(days: -22, calendar: calendar)
        let block = TrainingBlock(
            focus: .strength, start: start, plannedWeeks: 6, isDeclared: true,
            name: "Strength", routineIDs: [routine.id], sessionsPerWeek: 3
        )
        let sessions = [1, 8, 15].map { day in
            let date = start.adding(days: day, calendar: calendar).startDate(in: calendar).addingTimeInterval(3_600)
            return StrengthSession(name: routine.name, startedAt: date, endedAt: date.addingTimeInterval(1_800),
                                   routineID: routine.id)
        }
        let history = SwitchableHistory(sessions)
        let store = TestStore(routines: [routine])
        try await store.save(AthleteProfile(declaredBlocks: [block]))
        let fixedNow = now
        let model = RoutinesModel(
            routines: store, exercises: store, profiles: store, workouts: history,
            calendar: calendar, clock: { fixedNow }
        )
        await model.load()
        let checks = model.planChecks
        #expect(!checks.isEmpty)
        await history.fail(true)
        await model.load()
        #expect(model.planChecks.isEmpty)
        #expect(model.returnAfterBreakDays == nil)
        #expect(model.upNext == nil)
        await history.fail(false)
        await model.load()
        #expect(model.planChecks == checks)
    }

    @Test(arguments: [false, true])
    func unconfiguredHistoryDoesNotClaimAReadFailureOrSuggestANextRoutine(useLoader: Bool) async throws {
        let routine = Routine(name: "A")
        let block = TrainingBlock(
            focus: .strength, start: CalendarDay(now, calendar: calendar),
            plannedWeeks: 4, isDeclared: true, routineIDs: [routine.id]
        )
        let store = TestStore(routines: [routine])
        try await store.save(AthleteProfile(declaredBlocks: [block]))
        let fixedNow = now
        let loader = TrainingRecordLoader(
            sources: [], activity: [], checkIns: nil, workouts: nil, exercises: store,
            recordedStrength: nil, routines: store, progression: nil, cycle: nil
        )
        let model = RoutinesModel(
            routines: store, exercises: store, profiles: store, training: useLoader ? loader : nil,
            calendar: calendar, clock: { fixedNow }
        )
        await model.load()
        #expect(model.historyMessage == nil)
        #expect(model.upNext == nil)
        #expect(model.calendarStrengthProgress == nil)
        #expect(model.sections.flatMap(\.rows).allSatisfy { !$0.isNext && $0.lastDone == nil })
        #expect(model.routines == [routine])
    }
}
