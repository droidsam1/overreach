import Analytics
import Domain
import Foundation
import Testing
import TrainingServices

@Suite("Weekly load from the training record")
struct WeeklyLoadComparisonTests {
    private let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0) ?? .current
        return calendar
    }()
    private let today = CalendarDay(year: 2026, month: 12, day: 7)
    private let offsets = [0, -3, -7, -10, -14, -17, -21, -24]

    private func run(_ offset: Int, heartRate: Double? = 140, maximum: Double? = nil) -> RunActivity {
        RunActivity(
            id: "run-\(offset)", source: .garmin,
            startedAt: today.adding(days: offset, calendar: calendar).startDate(in: calendar)
                .addingTimeInterval(7 * 3_600),
            durationSeconds: 2_400, distanceMeters: 7_000, averageHeartRate: heartRate, maxHeartRate: maximum
        )
    }

    private func lift(_ offset: Int) -> StrengthSession {
        let start = today.adding(days: offset, calendar: calendar).startDate(in: calendar).addingTimeInterval(64_800)
        return StrengthSession(name: "Lift", startedAt: start, endedAt: start.addingTimeInterval(3_600), sessionRPE: 7)
    }

    @Test func runsCountWithAReserveFromAgeAndRecentRestingHeartRate() throws {
        let metrics = (0..<14).map { offset in
            var day = DailyMetrics(day: today.adding(days: -offset, calendar: calendar))
            day.restingHeartRate = 52
            return day
        }
        let record = TrainingRecord(
            sessions: offsets.map(lift), exercises: [], settings: [:], runs: offsets.map { run($0) }, metrics: metrics
        )
        let profile = AthleteProfile(birthYear: 1986)
        let change = try #require(record.weeklyLoad(profile: profile, today: today, calendar: calendar))
        #expect(change.parts[.running] != nil)
        #expect(change.parts[.strength] != nil)
        #expect(!change.isPartlyEstimated)
    }

    @Test func profileValuesWinOverEstimates() throws {
        let record = TrainingRecord(
            sessions: [], exercises: [], settings: [:], runs: offsets.map { run($0, maximum: 199) }
        )
        let profile = AthleteProfile(maxHeartRate: 190, restingHeartRate: 50)
        let change = try #require(record.weeklyLoad(profile: profile, today: today, calendar: calendar))
        // 140 bpm uses 64.3 % of a 50–190 reserve: 40 min × 6.43 per run, 2 runs in the last week.
        #expect(abs(change.lastWeek - 2 * 40 * 90.0 / 14) < 0.001)
    }

    @Test func aFailedRunReadIsNotALightWeek() {
        let record = TrainingRecord(
            sessions: offsets.map(lift), exercises: [], settings: [:], runReadFailed: true
        )
        let result = record.weeklyLoadComparison(
            profile: AthleteProfile(maxHeartRate: 190, restingHeartRate: 50), today: today, calendar: calendar
        )
        #expect(result == .unavailable(.runsUnavailable))
    }

    @Test func runsWithoutAnyHeartRateDataExplainTheGap() {
        let record = TrainingRecord(
            sessions: offsets.map(lift), exercises: [], settings: [:], runs: offsets.map { run($0, heartRate: nil) }
        )
        let result = record.weeklyLoadComparison(profile: AthleteProfile(), today: today, calendar: calendar)
        #expect(result == .unavailable(.unestimated(.running)))
    }
}
