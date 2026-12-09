import Analytics
import Domain
import Foundation
import Testing

struct PersonalRunHRVResponseTests {
    private let calendar = Calendar(identifier: .gregorian)
    private let today = CalendarDay(year: 2026, month: 8, day: 1)

    @Test func summarizesRepeatedPairedChangesInEitherDirection() throws {
        for percent in [-20.0, 25.0] {
            let result = try #require(assess(Array(repeating: percent, count: 12)))
            #expect(result.count == 12)
            #expect(result.medianPercentChange == percent)
            #expect(result.lowerQuartilePercentChange == percent)
            #expect(result.upperQuartilePercentChange == percent)
            #expect(result.evidence.level == .heuristic)
        }
    }

    @Test func suppressesSparseSmallAndInconsistentChanges() {
        #expect(assess(Array(repeating: -30, count: 11)) == nil)
        #expect(assess(Array(repeating: 10, count: 12)) == nil)
        #expect(assess(Array(repeating: -25, count: 6) + Array(repeating: 25, count: 6)) == nil)
    }

    @Test func anIncompleteOrConfoundedPairDoesNotCount() {
        let changes = Array(repeating: -20.0, count: 12)
        let confounded = today.adding(days: -5, calendar: calendar)
        #expect(assess(changes, omitting: confounded) == nil)
        #expect(assess(changes, blockedDays: [confounded]) == nil)
        #expect(assess(changes, checkIns: [CheckIn(day: confounded, isSick: true)]) == nil)
        #expect(assess(changes, checkIns: [CheckIn(day: confounded, deviationCause: .travel)]) == nil)
        #expect(assess(changes, extraRun: true) == nil)
        #expect(assess(changes, maximum: nil) == nil)
    }

    private func assess(
        _ changes: [Double], omitting missing: CalendarDay? = nil, blockedDays: Set<CalendarDay> = [],
        checkIns: [CheckIn] = [], extraRun: Bool = false, maximum: Double? = 190
    ) -> PersonalRunHRVResponse.Finding? {
        var runs: [RunActivity] = []
        var metrics: [DailyMetrics] = []
        for (index, change) in changes.enumerated() {
            let day = today.adding(days: -5 - 4 * index, calendar: calendar)
            let next = day.adding(days: 1, calendar: calendar)
            let run = RunActivity(
                id: String(index), source: .garmin, startedAt: day.startDate(in: calendar).addingTimeInterval(36_000),
                durationSeconds: 2_100, distanceMeters: 4_000, averageHeartRate: 120, kind: .training
            )
            runs.append(run)
            if extraRun && index == 0 { runs.append(run) }
            metrics.append(night(day, hrv: 100))
            metrics.append(night(next, hrv: 100 + change))
        }
        return PersonalRunHRVResponse.assess(
            before: today, history: .init(
                runs: runs, blockedDays: blockedDays, metrics: metrics.filter { $0.day != missing }, checkIns: checkIns
            ),
            maximumHeartRate: maximum, calendar: calendar
        )
    }

    private func night(_ day: CalendarDay, hrv: Double) -> DailyMetrics {
        var night = DailyMetrics(day: day, sources: [.garmin])
        night.hrvRMSSDMs = hrv
        night.restingHeartRate = 50
        night.sleepSeconds = 28_800
        night.sleepEnd = day.startDate(in: calendar).addingTimeInterval(25_200)
        night.sleepStart = night.sleepEnd?.addingTimeInterval(-28_800)
        return night
    }
}
