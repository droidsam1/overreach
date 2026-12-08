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

    private func loadedModel(goal: TrainingGoal, checkIn: CheckIn? = nil) async throws -> PlanModel {
        let store = TestStore()
        try await store.save(AthleteProfile(goal: goal))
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
