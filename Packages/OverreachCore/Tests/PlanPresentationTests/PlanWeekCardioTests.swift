import Domain
import Fixtures
import Foundation
import PlanPresentation
import PresentationKit
import Testing

private struct SportSource: MetricsSource {
    let kind = DataSourceKind.appleHealth
    let activity: CardioActivity
    func isAvailable() async -> Bool { true }
    func dailyMetrics(in range: ClosedRange<CalendarDay>) async throws -> [DailyMetrics] { [] }
    func runs(from start: Date, to end: Date) async throws -> [RunActivity] { [] }
    func cardioActivities(from start: Date, to end: Date) async throws -> [CardioActivity] {
        (start...end).contains(activity.startedAt) ? [activity] : []
    }
}

/// Plan's week strip shows cycling and swimming like Today's.
@MainActor
@Suite("Plan week: cycling and swimming")
struct PlanWeekCardioTests {
    private let now = Date(timeIntervalSince1970: 1_790_000_000)

    @Test(arguments: [CardioActivity.Kind.cycling, .swimming])
    func aRecordedSportShowsOnItsDay(kind: CardioActivity.Kind) async throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0) ?? .current
        let activity = CardioActivity(
            id: "a", source: .appleHealth, kind: kind, startedAt: now.addingTimeInterval(-3_600),
            durationSeconds: 1_800
        )
        let store = TestStore()
        let fixedNow = now
        let model = PlanModel(
            profiles: store, workouts: store, exercises: store, progression: store, routines: store,
            clock: { fixedNow }, calendar: calendar, runSources: [SportSource(activity: activity)]
        )

        await model.load()

        let days = model.weekDays
        let today = try #require(days.first { $0.isToday })
        #expect(today.state == .cardioDone)
        let calendarDays = model.calendarWeekDays(inWeekStarting: now)
        let calendarToday = try #require(calendarDays.first { $0.isToday })
        #expect(calendarToday.state == .cardioDone)
        let detail = try #require(model.weekDayDetails(inWeekStarting: now).first { $0.id == today.id })
        #expect(detail.activities.count == 1)
        #expect(detail.activities.first?.title == kind.recordedSport.displayName)
        #expect(detail.activities.first?.state == "Completed")
    }

    @Test func olderUnplannedCardioIsVisibleWhenWeekIsLoaded() async throws {
        let calendar = Calendar(identifier: .gregorian)
        let old = now.addingTimeInterval(-150 * 86_400)
        let activity = CardioActivity(id: "old", source: .appleHealth, kind: .cycling,
                                      startedAt: old, durationSeconds: 1_800)
        let store = TestStore()
        let fixedNow = now
        let model = PlanModel(profiles: store, workouts: store, exercises: store, progression: store,
                              routines: store, clock: { fixedNow }, calendar: calendar,
                              runSources: [SportSource(activity: activity)])
        await model.load()
        await model.loadCalendarWeek(starting: old)
        let day = CalendarDay(old, calendar: calendar)
        let detail = model.weekDayDetails(inWeekStarting: old).first { $0.id == day }
        #expect(detail?.activities.first?.title == CardioActivity.Kind.cycling.recordedSport.displayName)
        let cell = model.calendarWeekDays(inWeekStarting: old).first { $0.id == day }
        #expect(cell?.state == .cardioDone)
    }
}
