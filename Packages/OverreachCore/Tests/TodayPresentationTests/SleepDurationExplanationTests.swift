import Domain
import Foundation
import Testing
import TodayPresentation
import TrainingServices

@MainActor
@Suite("Shorter sleep week explanations")
struct SleepDurationExplanationTests {
    private let calendar: Calendar = {
        var value = Calendar(identifier: .gregorian)
        value.timeZone = TimeZone(secondsFromGMT: 0) ?? .current
        return value
    }()
    private let now = Date(timeIntervalSince1970: 1_797_000_000)

    private func nights(recentHours: Double) -> [DailyMetrics] {
        let today = CalendarDay(now, calendar: calendar)
        return (0..<35).map { offset in
            let day = today.adding(days: -offset, calendar: calendar)
            let end = day.startDate(in: calendar).addingTimeInterval(3_600)
            var value = DailyMetrics(day: day, sources: [.garmin])
            value.sleepSeconds = (offset < 7 ? recentHours : 8) * 3_600
            value.sleepEnd = end
            value.sleepStart = end.addingTimeInterval(-(value.sleepSeconds ?? 0))
            return value
        }
    }

    @Test func shorterWeekExplainsWithoutChangingReadiness() async throws {
        let source = SleepWeekSource(values: nights(recentHours: 7))
        let model = TodayModel(sources: [source], calendar: calendar)
        await model.load(now: now)
        #expect(model.sleepDurationExplanation?.contains("7 h") == true)
        #expect(model.sleepDurationExplanation?.contains("28/28") == true)
        #expect(!model.readiness.reasons.contains(.shortSleep(hours: 7)))
        let stable = TodayModel(sources: [SleepWeekSource(values: nights(recentHours: 8))], calendar: calendar)
        await stable.load(now: now)
        #expect(model.readinessLevel == stable.readinessLevel)
        #expect(stable.sleepDurationExplanation == nil)
    }

    @Test func sharedAnswerUsesSameReadAndSuppressesFailure() async {
        let source = SleepWeekSource(values: nights(recentHours: 7))
        let loader = TrainingRecordLoader(
            sources: [source], activity: [], checkIns: nil, workouts: nil, exercises: nil,
            recordedStrength: nil, routines: nil, progression: nil, cycle: nil
        )
        let snapshot = await loader.load(now: now, profile: nil, calendar: calendar)
        #expect(snapshot.sleepDurationChange(now: now, calendar: calendar)?.recentWindow.nightsWithData == 7)
        #expect(snapshot.sleepDurationChange(now: now, calendar: calendar)?.baselineWindow.nightsWithData == 28)
        let failedLoader = TrainingRecordLoader(
            sources: [SleepWeekSource(values: [], fails: true)], activity: [], checkIns: nil, workouts: nil,
            exercises: nil, recordedStrength: nil, routines: nil, progression: nil, cycle: nil
        )
        let failed = await failedLoader.load(now: now, profile: nil, calendar: calendar)
        #expect(failed.sleepDurationChange(now: now, calendar: calendar) == nil)
    }

    @Test func acuteSleepAdviceDoesNotRepeatTheRelativeWeekExplanation() async {
        var values = nights(recentHours: 7)
        values[0].sleepSeconds = 5 * 3_600
        let model = TodayModel(sources: [SleepWeekSource(values: values)], calendar: calendar)
        await model.load(now: now)
        #expect(model.sleepDurationExplanation == nil)
        #expect(model.readiness.reasons.contains(.shortSleep(hours: 5)))
    }

    @Test func mergingCannotHideConflictingGarminNights() async {
        var values = nights(recentHours: 7)
        var conflict = values[0]
        conflict.sleepSeconds = 6 * 3_600
        values.append(conflict)
        let loader = TrainingRecordLoader(
            sources: [SleepWeekSource(values: values)], activity: [], checkIns: nil, workouts: nil,
            exercises: nil, recordedStrength: nil, routines: nil, progression: nil, cycle: nil
        )
        let snapshot = await loader.load(now: now, profile: nil, calendar: calendar)
        #expect(snapshot.sleepDurationChange(now: now, calendar: calendar) == nil)
    }
}

private struct SleepWeekSource: MetricsSource {
    let kind = DataSourceKind.garmin
    let values: [DailyMetrics]
    var fails = false
    func isAvailable() async -> Bool { true }
    func dailyMetrics(in range: ClosedRange<CalendarDay>) async throws -> [DailyMetrics] {
        if fails { throw CocoaError(.fileReadUnknown) }
        return values.filter { range.contains($0.day) }
    }
    func runs(from start: Date, to end: Date) async throws -> [RunActivity] { [] }
}
