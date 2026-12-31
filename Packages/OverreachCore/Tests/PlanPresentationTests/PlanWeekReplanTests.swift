@testable import Analytics
import Domain
import Fixtures
import Foundation
import PlanPresentation
import PresentationKit
import Testing
import TrainingServices

@MainActor
@Suite("Plan week re-planning")
struct PlanWeekReplanTests {
    private let now = Date(timeIntervalSince1970: 1_790_000_000)
    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC") ?? .current
        return calendar
    }

    private func loadedModel(
        goal: TrainingGoal, checkIn: CheckIn? = nil, restDays: [CalendarDay] = []
    ) async throws -> PlanModel {
        let store = TestStore()
        try await store.save(AthleteProfile(goal: goal, restDays: restDays))
        let fixedNow = now
        let loader = TrainingRecordLoader(
            sources: [], activity: [], checkIns: checkIn.map(FixedCheckIn.init), workouts: nil,
            exercises: nil, recordedStrength: nil, routines: nil, progression: nil, cycle: nil
        )
        let model = PlanModel(
            profiles: store, workouts: store, exercises: store, progression: store,
            clock: { fixedNow }, calendar: calendar, weekReplanLoader: loader
        )
        await model.load()
        return model
    }

    @Test func constrainedRaceWeekExplainsMissesWithoutOfferingAnEdit() async throws {
        let today = CalendarDay(now, calendar: calendar)
        func day(_ offset: Int) -> CalendarDay { today.adding(days: offset, calendar: calendar) }
        let intervals = PlannedRun(day: day(-5), purpose: .intervals)
        let easy = PlannedRun(day: day(-4), purpose: .easy)
        let long = PlannedRun(day: day(-3), purpose: .long)
        let race = PlannedRun(day: day(4), purpose: .race, distanceMeters: 10_000, racePriority: .primary)
        var goal = TrainingGoal(kind: .hybrid, running: RunningGoal(distanceMeters: 10_000))
        goal.setRunningSchedule([intervals, easy, long, race])
        let blocked = (0...3).map(day)
        let model = try await loadedModel(goal: goal, restDays: blocked)
        let details = try #require(model.weekReplanDetails)
        #expect(details.isReadOnly)
        #expect(details.changes.isEmpty)
        #expect(details.missed.count == 3)
        #expect(details.leadingReason.contains("no suitable day"))
        await model.applyWeekReplan(details)
        await model.declineWeekReplan(details)
        #expect(model.profile.goal == goal)
        #expect(!model.canUndoWeekReplan)

        let reopened = try await loadedModel(goal: goal, restDays: Array(blocked.dropFirst()))
        let editable = try #require(reopened.weekReplanDetails)
        #expect(!editable.isReadOnly)
        #expect(editable.changes.contains { $0.id == .run(intervals.id) })
        #expect(reopened.profile.goal == goal)
    }

    @Test func raceWeekShowsUnknownEffortAndRequiresAnExplicitEasierChoice() async throws {
        let today = CalendarDay(now, calendar: calendar)
        func day(_ offset: Int) -> CalendarDay { today.adding(days: offset, calendar: calendar) }
        let intervals = PlannedRun(day: day(-5), purpose: .intervals, durationMinutes: 45)
        let easy = PlannedRun(day: today, purpose: .easy, durationMinutes: 30)
        let race = PlannedRun(day: day(4), purpose: .race, distanceMeters: 10_000, racePriority: .primary)
        var goal = TrainingGoal(kind: .hybrid, running: RunningGoal(distanceMeters: 10_000))
        goal.setRunningSchedule([intervals, easy, race])
        let model = try await loadedModel(goal: goal)
        let details = try #require(model.weekReplanDetails)
        #expect(details.requiresEasierChoice)
        #expect(details.disclaimer == HealthAdviceText.disclaimer)
        #expect(details.effortNotes.contains { $0.contains("unknown") })
        #expect(!details.effortNotes.contains { $0.contains("15 min") })
        #expect(details.preview.schedule.contains { $0.contains("Easy run") })
        #expect(details.preview.protectedSessions.contains { $0.contains("Race") })
        #expect(details.preview.history.isEmpty)
        await model.applyEasierWeekReplan(details)
        #expect(model.profile.goal?.scheduledRuns.first { $0.id == intervals.id }?.purpose == .easy)
        #expect(model.profile.goal?.scheduledRuns.first { $0.id == intervals.id }?.day == day(1))
        #expect(model.profile.goal?.scheduledRuns.first { $0.id == race.id } == race)
    }

    @Test func easierRaceMoveDescribesTheDurationThatWillBeSaved() async throws {
        let today = CalendarDay(now, calendar: calendar)
        func day(_ offset: Int) -> CalendarDay { today.adding(days: offset, calendar: calendar) }
        let intervals = PlannedRun(day: day(-5), purpose: .intervals, durationMinutes: 45)
        let easy = PlannedRun(day: today, purpose: .easy, durationMinutes: 20)
        let race = PlannedRun(day: day(4), purpose: .race, distanceMeters: 10_000, racePriority: .primary)
        var goal = TrainingGoal(kind: .hybrid, running: RunningGoal(distanceMeters: 10_000))
        goal.setRunningSchedule([intervals, easy, race])
        let model = try await loadedModel(goal: goal, restDays: [day(1), day(2), day(3)])
        let details = try #require(model.weekReplanDetails)
        #expect(details.effortNotes.contains("Replacing 20 min with 30 min (10 min difference)."))
        await model.applyEasierWeekReplan(details)
        #expect(model.profile.goal?.scheduledRuns.first { $0.id == intervals.id }?.durationMinutes == 30)
    }

    @Test func strengthFirstPreviewKeepsTheKeyLiftAndMatchesTheSavedMove() async throws {
        let today = CalendarDay(now, calendar: calendar)
        func day(_ offset: Int) -> CalendarDay { today.adding(days: offset, calendar: calendar) }
        let routineID = UUID()
        let missed = PlannedStrength(day: day(-1), routineID: routineID)
        let key = PlannedStrength(day: day(2), routineID: UUID())
        var goal = TrainingGoal(kind: .hybrid, priority: .strength)
        goal.setStrengthSchedule([missed, key])
        goal.setRunningSchedule([PlannedRun(day: day(1), purpose: .tempo)])
        let model = try await loadedModel(goal: goal)
        let details = try #require(model.weekReplanDetails)
        let row = try #require(details.changes.first { $0.id == .strength(missed.id) })
        #expect(details.preview.schedule.count == details.changes.count)
        #expect(!row.before.isEmpty)
        await model.applyWeekReplan(details)
        let saved = try #require(model.profile.goal?.scheduledStrength.first { $0.id == missed.id })
        #expect(saved.day >= today)
        #expect(model.profile.goal?.scheduledStrength.first { $0.id == key.id } == key)
        #expect(details.preview.schedule.contains {
            $0.contains(saved.day.startDate(in: calendar).formatted(
                Date.FormatStyle(calendar: calendar, timeZone: calendar.timeZone).weekday().month().day()
            ))
        })
    }

    @Test func matchedHistoryAddsOnlyItsSentenceToTheSamePreview() throws {
        let today = CalendarDay(now, calendar: calendar)
        func day(_ offset: Int) -> CalendarDay { today.adding(days: offset, calendar: calendar) }
        let exercise = Exercise(name: "Press", primaryMuscles: [.chest])
        let routine = Routine(name: "Upper", exerciseIDs: [exercise.id])
        let run = PlannedRun(day: day(-1), purpose: .tempo, durationMinutes: 45)
        var goal = TrainingGoal(kind: .hybrid, priority: .running)
        goal.setRunningSchedule([run])
        goal.setStrengthSchedule([PlannedStrength(day: day(1), routineID: routine.id),
                                  PlannedStrength(day: day(2), routineID: routine.id)])
        let group = RunLiftPairingComparison.Group(
            kind: .init(order: .runThenLift, legDemand: .none, runType: .hard, outcome: .lift(exercise: exercise.id)),
            interval: .underThreeHours, sameDay: true
        )
        let spread = LiftingReadinessComparison.Spread(count: 0, median: nil, range: nil)
        let result = RunLiftPairingComparison.GroupResult(
            group: group, pairs: 3, unmatched: 0, differences: spread, effortDifferences: spread,
            symptomatic: [], excluded: [:], shortOfPrescription: 0, isContradicted: false, pattern: .insufficient
        )
        var inputs = WeekReplanner.Inputs(
            goal: goal, unavailableDays: Set((3...6).map(day)), routines: [routine], exercises: [exercise],
            pairingHistory: [result]
        )
        let matched = try #require(WeekReplanner.assessment(inputs, today: today, calendar: calendar))
        inputs.pairingHistory = []
        let missing = try #require(WeekReplanner.assessment(inputs, today: today, calendar: calendar))
        let withHistory = WeekReplanPreview(proposal: matched, original: goal, routines: [routine], calendar: calendar)
        let withoutHistory = WeekReplanPreview(
            proposal: missing, original: goal, routines: [routine], calendar: calendar
        )
        #expect(withHistory.history.count == 1)
        #expect(withoutHistory.history.isEmpty)
        #expect(withHistory.schedule == withoutHistory.schedule)
        #expect(withHistory.tradeoffs == withoutHistory.tradeoffs)
        #expect(withHistory.protectedSessions == withoutHistory.protectedSessions)
    }

    @Test func editedGoalInvalidatesAnOpenPreview() async throws {
        let today = CalendarDay(now, calendar: calendar)
        let run = PlannedRun(day: today.adding(days: -2, calendar: calendar), purpose: .tempo)
        let goal = TrainingGoal(kind: .hybrid, running: RunningGoal(distanceMeters: 10_000), nextRun: run)
        let store = TestStore()
        try await store.save(AthleteProfile(goal: goal))
        let loader = TrainingRecordLoader(
            sources: [], activity: [], checkIns: nil, workouts: nil, exercises: nil,
            recordedStrength: nil, routines: nil, progression: nil, cycle: nil
        )
        let fixedNow = now
        let model = PlanModel(profiles: store, workouts: store, exercises: store, progression: store,
                              clock: { fixedNow }, calendar: calendar, weekReplanLoader: loader)
        await model.load()
        let details = try #require(model.weekReplanDetails)
        var edited = goal
        edited.setRunningSchedule([])
        try await store.save(AthleteProfile(goal: edited))
        await model.applyWeekReplan(details)
        #expect(model.profile.goal == edited)
        #expect(model.errorMessage != nil)
    }

    @Test func changedSymptomsInvalidateAnOpenPreview() async throws {
        let today = CalendarDay(now, calendar: calendar)
        let missed = PlannedRun(day: today.adding(days: -2, calendar: calendar), purpose: .tempo)
        let goal = TrainingGoal(kind: .hybrid, running: RunningGoal(distanceMeters: 10_000), nextRun: missed)
        let store = TestStore()
        try await store.save(AthleteProfile(goal: goal))
        let checkIns = MutableWeekCheckIns()
        let loader = TrainingRecordLoader(
            sources: [], activity: [], checkIns: checkIns, workouts: nil, exercises: nil,
            recordedStrength: nil, routines: nil, progression: nil, cycle: nil
        )
        let fixedNow = now
        let model = PlanModel(profiles: store, workouts: store, exercises: store, progression: store,
                              clock: { fixedNow }, calendar: calendar, weekReplanLoader: loader)
        await model.load()
        let details = try #require(model.weekReplanDetails)
        await checkIns.save(CheckIn(day: today, exerciseWarningSigns: true))
        await model.applyWeekReplan(details)
        #expect(model.profile.goal == goal)
        #expect(model.errorMessage != nil)
        #expect(!model.canUndoWeekReplan)
    }

    @Test func ordinaryWeekAndOptionalMissHaveNoReview() async throws {
        let today = CalendarDay(now, calendar: calendar)
        let optional = PlannedRun(
            day: today.adding(days: -1, calendar: calendar), purpose: .easy, isOptional: true
        )
        var goal = TrainingGoal(kind: .hybrid, running: RunningGoal(distanceMeters: 10_000))
        goal.setRunningSchedule([optional, PlannedRun(day: today, purpose: .easy)])
        let model = try await loadedModel(goal: goal)
        #expect(model.weekReplanDetails == nil)
    }

    @Test func returningFromIllnessShowsTheOriginalAndEasedRunPlusMissedSessions() async throws {
        let today = CalendarDay(now, calendar: calendar)
        let yesterday = today.adding(days: -1, calendar: calendar)
        let quality = PlannedRun(day: today, purpose: .tempo, durationMinutes: 45)
        let missed = PlannedRun(day: yesterday, purpose: .easy, durationMinutes: 30)
        var goal = TrainingGoal(kind: .hybrid, running: RunningGoal(distanceMeters: 10_000))
        goal.setRunningSchedule([quality, missed])
        let model = try await loadedModel(goal: goal, checkIn: CheckIn(day: yesterday, isSick: true))
        let details = try #require(model.weekReplanDetails)
        let change = try #require(details.changes.first)
        #expect(details.changes.count == 1)
        #expect(change.id == .run(quality.id))
        #expect(change.before.contains("Tempo run"))
        #expect(change.before.contains("45 min"))
        #expect(change.after.contains("Easy run"))
        #expect(change.after.contains("30 min"))
        #expect(change.reason.text == "Ease back into training after illness.")
        #expect(change.reason.evidence == EvidenceLevel.heuristic.displayName)
        #expect(details.disclaimer == HealthAdviceText.disclaimer)
        let skipped = try #require(details.missed.first)
        #expect(skipped.id == .run(missed.id))
        #expect(skipped.reason.text == "Return gradually after illness.")
        #expect(skipped.reason.evidence == EvidenceLevel.limited.displayName)
    }

    @Test func movingAMissedRunShowsBothDatesAndAllowsApplyUndoAndDecline() async throws {
        let today = CalendarDay(now, calendar: calendar)
        let missed = PlannedRun(day: today.adding(days: -2, calendar: calendar), purpose: .tempo)
        let goal = TrainingGoal(kind: .hybrid, running: RunningGoal(distanceMeters: 10_000), nextRun: missed)
        let model = try await loadedModel(goal: goal)
        let details = try #require(model.weekReplanDetails)
        let change = try #require(details.changes.first)
        #expect(change.before != change.after)
        #expect(change.reason.text == "A key session was missed.")
        #expect(details.disclaimer == nil)

        await model.applyWeekReplan(details)
        #expect(model.canUndoWeekReplan)
        #expect(model.weekReplanDetails == nil)

        await model.undoWeekReplan()
        #expect(model.profile.goal == goal)
        #expect(!model.canUndoWeekReplan)
        let restored = try #require(model.weekReplanDetails)
        await model.declineWeekReplan(restored)
        #expect(model.profile.goal == goal)
        #expect(model.weekReplanDetails == nil)
    }
}

private struct FixedCheckIn: CheckInRepository {
    let entry: CheckIn

    func checkIn(for day: CalendarDay) async throws -> CheckIn? {
        day == entry.day ? entry : nil
    }

    func checkIns(in range: ClosedRange<CalendarDay>) async throws -> [CheckIn] {
        range.contains(entry.day) ? [entry] : []
    }

    func save(_ checkIn: CheckIn) async throws {}
}

private actor MutableWeekCheckIns: CheckInRepository {
    private var entry: CheckIn?
    func checkIn(for day: CalendarDay) -> CheckIn? { entry?.day == day ? entry : nil }
    func checkIns(in range: ClosedRange<CalendarDay>) -> [CheckIn] {
        entry.map { range.contains($0.day) ? [$0] : [] } ?? []
    }
    func save(_ checkIn: CheckIn) { entry = checkIn }
}
