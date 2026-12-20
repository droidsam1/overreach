import Domain
import Fixtures
import Foundation
import HistoryPresentation
import PresentationKit
import Testing
import TodayPresentation

private actor GarminRideSource: MetricsSource {
    nonisolated let kind = DataSourceKind.garmin
    let ride: CardioActivity

    init(ride: CardioActivity) { self.ride = ride }

    func isAvailable() async -> Bool { true }
    func dailyMetrics(in range: ClosedRange<CalendarDay>) async throws -> [DailyMetrics] { [] }
    func runs(from start: Date, to end: Date) async throws -> [RunActivity] { [] }
    func cardioActivities(from start: Date, to end: Date) async throws -> [CardioActivity] {
        ride.startedAt >= start && ride.startedAt <= end ? [ride] : []
    }
}

@MainActor
@Suite("Recorded activity across History and Today")
struct GarminIndoorRideTests {
    private let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0) ?? .current
        calendar.firstWeekday = 2
        return calendar
    }()
    private let format = Format(locale: Locale(identifier: "en_US"))

    @Test func oneIndoorRideKeepsItsIdentityAndMarksTheSameTrainedDayAfterReload() async throws {
        let day = CalendarDay(year: 2026, month: 12, day: 16)
        let now = day.startDate(in: calendar).addingTimeInterval(20 * 3_600)
        let ride = CardioActivity(
            id: "garmin-indoor-ride-42", source: .garmin, kind: .indoorCycling,
            name: "Indoor cycling", startedAt: day.startDate(in: calendar).addingTimeInterval(18 * 3_600),
            durationSeconds: 2_400
        )
        let source = GarminRideSource(ride: ride)
        let store = TestStore()
        let history = HistoryModel(
            workouts: store, exercises: store, routines: store, runSources: [source],
            calendar: calendar, format: format, clock: { now }
        )
        let today = TodayModel(
            sources: [source], profiles: store, workouts: store, routines: store,
            calendar: calendar, format: format
        )

        for _ in 0..<2 {
            await history.load()
            await history.calendar.load()
            await today.load(now: now)

            let listed = try #require(history.rows.compactMap { row -> CardioActivitySummary? in
                guard case let .cardio(activity) = row else { return nil }
                return activity
            }.first)
            #expect(listed.id.activityID == ride.id)

            history.calendar.select(nil)
            history.calendar.select(day)
            let detail = try #require(history.calendar.selectedDetail)
            #expect(detail.cardio.map { $0.id.activityID } == [ride.id])
            let calendarCell = try #require(history.calendar.cells.first { $0.day == day })
            #expect(calendarCell.recordedSports == [.cycling])

            #expect(today.recordedCardioThisWeek.map { $0.id.activityID } == [ride.id])
            let week = try #require(today.yourWeek)
            let weekDay = try #require(week.days.first { $0.id == day })
            #expect(weekDay.recordedSports == [.cycling])
            #expect(weekDay.state == .cardioDone)
            #expect(week.summary == "Days trained this week: 1")
        }
    }
}
