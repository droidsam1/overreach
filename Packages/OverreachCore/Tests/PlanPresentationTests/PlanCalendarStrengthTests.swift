import Domain
import Fixtures
import Foundation
import PlanPresentation
import Testing

private struct CalendarStrengthSource: RecordedStrengthSource {
    let activity: RecordedStrengthActivity
    func strengthActivities(from start: Date, to end: Date) async -> [RecordedStrengthActivity] {
        (start...end).contains(activity.startedAt) ? [activity] : []
    }
}

private struct CalendarCardioSource: MetricsSource {
    let kind = DataSourceKind.garmin
    let cardio: [CardioActivity]
    func isAvailable() async -> Bool { true }
    func dailyMetrics(in range: ClosedRange<CalendarDay>) async throws -> [DailyMetrics] { [] }
    func runs(from start: Date, to end: Date) async throws -> [RunActivity] { [] }
    func cardioActivities(from start: Date, to end: Date) async throws -> [CardioActivity] { cardio }
}

@MainActor
@Suite("Plan calendar: recorded strength")
struct PlanCalendarStrengthTests {
    @Test(arguments: [nil, CardioActivity.Kind.indoorCycling, CardioActivity.Kind.swimming])
    func unplannedRecordedLiftDoesNotReadAsRest(cardio: CardioActivity.Kind?) async throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0) ?? .current
        calendar.firstWeekday = 2
        let now = Date(timeIntervalSince1970: 1_790_172_800)
        let day = CalendarDay(now, calendar: calendar).adding(days: -1, calendar: calendar)
        let start = day.startDate(in: calendar).addingTimeInterval(10 * 3_600)
        let source = CalendarStrengthSource(activity: RecordedStrengthActivity(
            id: "lift", source: .garmin, startedAt: start, durationSeconds: 1_800
        ))
        let rides = cardio.map {
            CardioActivity(
                id: "cardio", source: .garmin, kind: $0, name: "Cardio", startedAt: start, durationSeconds: 1_200
            )
        }
        let store = TestStore()
        let model = PlanModel(
            profiles: store, workouts: store, exercises: store, progression: store, routines: store,
            clock: { now }, calendar: calendar,
            runSources: [CalendarCardioSource(cardio: rides.map { [$0] } ?? [])],
            recordedStrength: source
        )
        await model.load()

        let cell = try #require(model.calendarWeekDays(inWeekStarting: now).first { $0.id == day })
        #expect(cell.state == .strengthDone)
        #expect(cell.recordedSports.contains(.strength))
        #expect(cell.recordedSports.count == (cardio == nil ? 1 : 2))
        #expect(!cell.accessibilityLabel.contains("Rest, not logged"))
    }
}
