import Domain
import Fixtures
import Foundation
import HistoryPresentation
import PresentationKit
import Testing
import TodayPresentation

private actor AmbiguousRecordedRunSource: MetricsSource {
    nonisolated let kind = DataSourceKind.garmin
    let activities: [RunActivity]
    let today: CalendarDay?

    init(activities: [RunActivity], today: CalendarDay?) {
        self.activities = activities
        self.today = today
    }

    func isAvailable() async -> Bool { true }

    func dailyMetrics(in range: ClosedRange<CalendarDay>) async throws -> [DailyMetrics] {
        guard let today, range.contains(today) else { return [] }
        var metrics = DailyMetrics(day: today, sources: [.garmin])
        metrics.sleepSeconds = 8 * 3_600
        return [metrics]
    }

    func runs(from start: Date, to end: Date) async throws -> [RunActivity] {
        activities.filter { start <= $0.startedAt && $0.startedAt < end }
    }
}

private struct FailedRecordedRunSource: MetricsSource {
    private enum ReadError: Error { case unavailable }

    let kind = DataSourceKind.appleHealth
    func isAvailable() async -> Bool { true }
    func dailyMetrics(in range: ClosedRange<CalendarDay>) async throws -> [DailyMetrics] {
        throw ReadError.unavailable
    }
    func runs(from start: Date, to end: Date) async throws -> [RunActivity] { throw ReadError.unavailable }
}

@MainActor
@Suite("Today and History during ambiguous run review")
struct TodayRunReviewParityTests {
    private let calendar: Calendar = {
        var value = Calendar(identifier: .gregorian)
        value.timeZone = TimeZone(secondsFromGMT: 0) ?? .current
        value.firstWeekday = 2
        return value
    }()
    private let format = Format(locale: Locale(identifier: "en_US"))
    private let today = CalendarDay(year: 2026, month: 12, day: 16)

    private func fixture(
        runs: [RunActivity], now: Date, hasMetrics: Bool = true
    ) async throws -> (HistoryModel, TodayModel) {
        let source = AmbiguousRecordedRunSource(activities: runs, today: hasMetrics ? today : nil)
        let failedSource = FailedRecordedRunSource()
        var goal = TrainingGoal(kind: .hybrid, running: RunningGoal(distanceMeters: 5_000))
        goal.setRunningSchedule([
            PlannedRun(day: today.adding(days: 1, calendar: calendar), purpose: .easy,
                       durationMinutes: 30, isOptional: true),
            PlannedRun(day: today, purpose: .easy, durationMinutes: 30, isOptional: true),
            PlannedRun(day: today, purpose: .long, durationMinutes: 45),
        ])
        let store = TestStore()
        try await store.save(AthleteProfile(goal: goal))
        let history = HistoryModel(
            workouts: store, exercises: store, routines: store, profiles: store, runSources: [source, failedSource],
            calendar: calendar, format: format, clock: { now }
        )
        let todayModel = TodayModel(
            sources: [source, failedSource], profiles: store, workouts: store, calendar: calendar, format: format
        )
        return (history, todayModel)
    }

    private func load(_ history: HistoryModel, _ todayModel: TodayModel, now: Date) async {
        await history.load()
        await history.calendar.load()
        await todayModel.load(now: now)
    }

    private func recordedRuns(in history: HistoryModel) -> [HistoryRunActivity] {
        history.rows.compactMap { row in
            if case let .run(run) = row { return run }
            return nil
        }
    }

    @Test(arguments: [true, false])
    func bothModelsKeepOneRecordingVisibleWithoutResolvingEitherPlanEntry(hasMetrics: Bool) async throws {
        let fixedNow = today.startDate(in: calendar).addingTimeInterval(20 * 3_600)
        let startedAt = today.startDate(in: calendar).addingTimeInterval(8 * 3_600)
        let activity = RunActivity(
            id: "ambiguous-today-run", source: .garmin, name: "Garmin run", startedAt: startedAt,
            durationSeconds: 1_800, distanceMeters: 5_000
        )
        let (history, todayModel) = try await fixture(runs: [activity], now: fixedNow, hasMetrics: hasMetrics)
        await load(history, todayModel, now: fixedNow)

        history.calendar.select(today)
        #expect(history.calendar.selectedDetail?.runs.map(\.id) == ["garmin:ambiguous-today-run"])
        if !hasMetrics { #expect(todayModel.readinessLevel == .unknown) }
        let historyRuns = recordedRuns(in: history)
        #expect(historyRuns.count == 1)
        #expect(historyRuns.first?.id == "garmin:ambiguous-today-run")
        #expect(historyRuns.first?.distance == "5 km")
        #expect(todayModel.nextAction == .reviewRun)
        #expect(todayModel.primaryActionTitle() == "Review today's run")
        #expect(todayModel.doneToday?.title == "Garmin run completed")
        #expect(todayModel.doneToday?.sessions.map(\.distance) == ["5 km"])
        #expect(todayModel.scheduledRunsToday.count == 2)
        #expect(todayModel.scheduledRunsToday.allSatisfy { $0.status == nil })
        #expect(todayModel.runLinkSuggestions.count == 2)

        let link = try #require(todayModel.runLinkSuggestions.last)
        #expect(await todayModel.confirmRunLink(link, now: fixedNow))
        #expect(todayModel.doneToday?.sessions.count == 1)
        #expect(todayModel.scheduledRunsToday.count == 2)
        #expect(todayModel.scheduledRunsToday.filter { $0.status == "Completed" }.count == 1)
        await load(history, todayModel, now: fixedNow)
        #expect(recordedRuns(in: history).count == 1)
        #expect(todayModel.doneToday?.sessions.count == 1)
        #expect(todayModel.scheduledRunsToday.count == 2)
    }

    @Test func noRecordingLeavesNoCompletedSummaryInEitherModel() async throws {
        let fixedNow = today.startDate(in: calendar).addingTimeInterval(20 * 3_600)
        let (history, todayModel) = try await fixture(runs: [], now: fixedNow)
        await load(history, todayModel, now: fixedNow)

        #expect(recordedRuns(in: history).isEmpty)
        #expect(todayModel.nextAction == .reviewRun)
        #expect(todayModel.doneToday == nil)
        #expect(todayModel.completedTrainingToday == nil)
    }
}
