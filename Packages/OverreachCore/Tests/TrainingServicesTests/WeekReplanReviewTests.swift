import Analytics
import Domain
import Foundation
import Testing
@testable import TrainingServices

@Suite("Week re-plan review and confirmation")
struct WeekReplanReviewTests {
    private let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0) ?? .current
        return calendar
    }()
    private let today = CalendarDay(year: 2026, month: 12, day: 9)

    private func day(_ offset: Int) -> CalendarDay { today.adding(days: offset, calendar: calendar) }

    private func goal() -> TrainingGoal {
        let intervals = PlannedRun(day: day(-1), purpose: .intervals, durationMinutes: 45)
        let easy = PlannedRun(day: day(1), purpose: .easy, durationMinutes: 30)
        let completed = PlannedRun(day: day(-3), purpose: .tempo, durationMinutes: 35)
            .updatingCompletion(PlannedRunCompletion(recordedRun(-3)))
        var goal = TrainingGoal(kind: .hybrid)
        goal.setRunningSchedule([intervals, easy, completed])
        goal.setStrengthSchedule([PlannedStrength(day: day(4), routineID: UUID())])
        return goal
    }

    private func recordedRun(_ offset: Int) -> RunActivity {
        RunActivity(
            id: "run-\(offset)", source: .garmin, startedAt: day(offset).startDate(in: calendar),
            durationSeconds: 2_100, distanceMeters: 5_000
        )
    }

    private func review(
        _ profile: AthleteProfile, runs: [RunActivity] = [], checkIns: [CheckIn] = [], failed: Bool = false
    ) -> WeekReplanReview? {
        TrainingRecord(
            sessions: [], exercises: [], settings: [:], runs: runs, runReadFailed: failed, checkIns: checkIns
        ).weekReplan(
            profile: profile, now: today.startDate(in: calendar), settings: .init(),
            unavailableDays: [], calendar: calendar
        )
    }

    @Test func applyingTwiceKeepsTheOriginalUndoAndRoundTripsInBackup() async throws {
        let original = goal()
        let profile = AthleteProfile(goal: original)
        let request = try #require(review(profile))
        let store = ProfileStore(profile)
        let actions = WeekReplanActions(profiles: store)
        try await actions.apply(request)
        let applied = await store.profile()
        try await actions.apply(request)
        #expect(await store.profile() == applied)
        #expect(await store.saves == 1)
        #expect(review(applied) == nil)

        let data = try BackupCodec.encode(BackupDocument(createdAt: today.startDate(in: calendar), profile: applied))
        let restored = try BackupCodec.decode(data).profile
        #expect(restored == applied)
        #expect(restored.goal?.scheduledRuns.last?.completion == original.scheduledRuns.last?.completion)
        #expect(restored.goal?.scheduledRuns.first?.originalDay == day(-1))
        #expect(restored.goal?.scheduledStrength == original.scheduledStrength)

        let restoredStore = ProfileStore(restored)
        try await WeekReplanActions(profiles: restoredStore).undo()
        #expect(await restoredStore.profile() == profile)
    }

    @Test func decliningIsIdempotentAndSuppressesTheSameProposal() async throws {
        let profile = AthleteProfile(goal: goal())
        let request = try #require(review(profile))
        let store = ProfileStore(profile)
        let actions = WeekReplanActions(profiles: store)
        try await actions.decline(request)
        try await actions.decline(request)
        let declined = await store.profile()
        #expect(declined.goal == profile.goal)
        #expect(declined.declinedWeekReplanKeys == [request.proposal.key])
        #expect(review(declined) == nil)
        #expect(await store.saves == 1)
        await #expect(throws: WeekReplanActions.Failure.proposalDeclined) {
            try await actions.apply(request)
        }
    }

    @Test func applyingOrUndoingCannotOverwriteAnotherScheduleEdit() async throws {
        let profile = AthleteProfile(goal: goal())
        let request = try #require(review(profile))
        let store = ProfileStore(profile)
        let actions = WeekReplanActions(profiles: store)
        var edited = profile
        edited.goal?.setRunningSchedule([])
        await store.save(edited)
        await #expect(throws: WeekReplanActions.Failure.planChanged) {
            try await actions.apply(request)
        }

        await store.save(profile)
        try await actions.apply(request)
        var newer = await store.profile()
        newer.goal?.setRunningSchedule([])
        await store.save(newer)
        await #expect(throws: WeekReplanActions.Failure.planChanged) {
            try await actions.undo()
        }
        #expect(await store.profile() == newer)
    }

    @Test func knownRunsAndIncompleteSourceReadsDoNotAppearAsMissedTraining() {
        let profile = AthleteProfile(goal: goal())
        #expect(review(profile, runs: [recordedRun(-1)]) == nil)
        #expect(review(profile, failed: true) == nil)
        #expect(review(profile, checkIns: [CheckIn(day: today, isSick: true)]) == nil)
        #expect(review(profile, checkIns: [CheckIn(day: today, exerciseWarningSigns: true)]) == nil)
        #expect(review(profile, checkIns: [CheckIn(day: today, stress: 5)]) == nil)
    }

    @Test func consecutiveReadinessUsesTheDailyCheckInRules() throws {
        var goal = TrainingGoal(kind: .hybrid, priority: .strength)
        goal.setRunningSchedule([PlannedRun(day: day(1), purpose: .tempo, durationMinutes: 45)])
        let profile = AthleteProfile(goal: goal)
        let checkIns = (-2...0).map { CheckIn(day: day($0), energy: 1) }
        let request = try #require(review(profile, checkIns: checkIns))
        #expect(request.proposal.triggers.contains(.lowReadiness(days: 3)))
        #expect(request.proposal.runs.first?.purpose == .easy)
        #expect(review(profile, checkIns: [checkIns[0], checkIns[2]]) == nil)
    }
}

private actor ProfileStore: ProfileRepository {
    private var stored: AthleteProfile
    private(set) var saves = 0

    init(_ profile: AthleteProfile) { stored = profile }

    func profile() -> AthleteProfile { stored }

    func save(_ profile: AthleteProfile) {
        stored = profile
        saves += 1
    }
}
