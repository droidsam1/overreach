import Domain
import Fixtures
import Foundation
import HistoryPresentation
import PresentationKit
import Testing
import TodayPresentation

private actor AmbiguousRecordedRunSource: MetricsSource {
    nonisolated let kind = DataSourceKind.garmin
    let activity: RunActivity
    let today: CalendarDay

    init(activity: RunActivity, today: CalendarDay) {
        self.activity = activity
        self.today = today
    }

    func isAvailable() async -> Bool { true }

    func dailyMetrics(in range: ClosedRange<CalendarDay>) async throws -> [DailyMetrics] {
        guard range.contains(today) else { return [] }
        var metrics = DailyMetrics(day: today, sources: [.garmin])
        metrics.sleepSeconds = 8 * 3_600
        return [metrics]
    }

    func runs(from start: Date, to end: Date) async throws -> [RunActivity] {
        start <= activity.startedAt && activity.startedAt < end ? [activity] : []
    }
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

    @Test func bothModelsKeepOneRecordingVisibleWithoutResolvingEitherPlanEntry() async throws {
        let startedAt = today.startDate(in: calendar).addingTimeInterval(8 * 3_600)
        let activity = RunActivity(
            id: "ambiguous-today-run", source: .garmin, name: "Garmin run", startedAt: startedAt,
            durationSeconds: 1_800, distanceMeters: 5_000
        )
        let source = AmbiguousRecordedRunSource(activity: activity, today: today)
        let fixedNow = today.startDate(in: calendar).addingTimeInterval(20 * 3_600)
        var goal = TrainingGoal(kind: .hybrid, running: RunningGoal(distanceMeters: 5_000))
        goal.setRunningSchedule([
            PlannedRun(day: today, purpose: .easy, durationMinutes: 30, isOptional: true),
            PlannedRun(day: today, purpose: .easy, durationMinutes: 30, isOptional: true),
        ])
        let store = TestStore()
        try await store.save(AthleteProfile(goal: goal))
        let history = HistoryModel(
            workouts: store, exercises: store, routines: store, profiles: store, runSources: [source],
            calendar: calendar, format: format, clock: { fixedNow }
        )
        let todayModel = TodayModel(
            sources: [source], profiles: store, workouts: store, calendar: calendar, format: format
        )

        await history.load()
        await history.calendar.load()
        await todayModel.load(now: fixedNow)

        let historyRuns = history.rows.compactMap { row -> HistoryRunActivity? in
            if case let .run(run) = row { return run }
            return nil
        }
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

        await history.load()
        await history.calendar.load()
        await todayModel.load(now: fixedNow)
        #expect(history.rows.filter { if case .run = $0 { true } else { false } }.count == 1)
        #expect(todayModel.doneToday?.sessions.count == 1)
        #expect(todayModel.scheduledRunsToday.count == 2)
        #expect(try await store.profile().goal?.scheduledRuns.allSatisfy { $0.completion == nil } == true)
    }
}
