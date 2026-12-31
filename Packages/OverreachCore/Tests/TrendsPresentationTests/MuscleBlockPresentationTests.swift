import Analytics
import Domain
import Foundation
import PresentationKit
import Testing
@testable import TrendsPresentation

struct MuscleBlockPresentationTests {
    private var calendar: Calendar {
        var calendar = Calendar(identifier: .iso8601)
        calendar.timeZone = .gmt
        return calendar
    }

    private func week(_ offset: Int) -> Date {
        Date(timeIntervalSince1970: 1_767_571_200).addingTimeInterval(Double(offset) * 604_800)
    }

    private let press = Exercise(name: "Press", primaryMuscles: [.chest])
    private let fly = Exercise(name: "Fly", primaryMuscles: [.triceps], secondaryMuscles: [.chest])

    private func session(_ weekOffset: Int, extra: Int = 0) -> StrengthSession {
        let start = week(weekOffset).addingTimeInterval(3600)
        return StrengthSession(
            name: "Fixture", startedAt: start, endedAt: start.addingTimeInterval(60),
            entries: [
                .init(exerciseID: press.id, sets: [.init(weightKg: 80, reps: 9, rpe: 8)]),
                .init(exerciseID: fly.id, sets: Array(repeating: .init(weightKg: 20, reps: 10), count: extra))
            ], source: .app
        )
    }

    private func request() -> MuscleBlockRequest {
        .init(anchor: press.id, muscle: .chest,
              reference: .init(loadKg: 80, effort: 8, title: "80 kg"),
              first: week(0), second: week(2), confirmsCoverage: true, confirmsContext: true,
              firstRunningKm: 10, secondRunningKm: 30)
    }

    private func read(_ request: MuscleBlockRequest, exercises: [Exercise]? = nil,
                      runs: [RunActivity] = []) -> MuscleBlockReading {
        MuscleBlockPresentation.read(
            request, records: .init(sessions: [session(0), session(1), session(2, extra: 4), session(3, extra: 4)],
                                exercises: exercises ?? [press, fly], runs: runs), now: week(4), calendar: calendar,
            format: Format(locale: Locale(identifier: "en_US"))
        )
    }

    @Test func equalPerformanceWithMoreCreditAndRunningIsDescriptive() throws {
        guard case let .compared(first, second, observation) = read(request()) else {
            Issue.record("Expected matched blocks")
            return
        }
        #expect(first.dose.contains("1"))
        #expect(second.dose.contains("2"))
        #expect(first.performance == second.performance)
        #expect(first.running.contains("10"))
        #expect(second.running.contains("30"))
        #expect(observation.contains("9 → 9"))
    }

    @Test func missingPartialAndChangedMappingDoNotProduceAComparison() {
        var input = request()
        input.confirmsCoverage = false
        if case .unavailable(.incompleteCoverage) = read(input) {} else { Issue.record("Expected missing coverage") }
        input = request()
        input.second = week(3)
        if case .unavailable(.invalidPeriod) = read(input) {} else { Issue.record("Expected incomplete block") }
        input = request()
        input.confirmsContext = false
        if case .unavailable(.changedContext) = read(input) {} else { Issue.record("Expected changed mapping") }
        if case .unavailable(.ambiguousMapping) = read(request(), exercises: [press]) {
        } else { Issue.record("Expected missing exercise mapping") }
    }

    @Test func unfinishedSessionsAndDatesOutsideLoadedHistoryAreUnavailable() {
        var unfinished = session(0)
        unfinished.endedAt = nil
        let records = MuscleBlockPresentation.Records(
            sessions: [session(0), session(1), session(2), session(3), unfinished],
            exercises: [press, fly], runs: []
        )
        let format = Format(locale: Locale(identifier: "en_US"))
        let reading = MuscleBlockPresentation.read(request(), records: records, now: week(4),
                                                   calendar: calendar, format: format)
        if case .unavailable(.incompleteCoverage) = reading {} else { Issue.record("Expected unfinished session") }
        var old = request()
        old.first = week(-60)
        let outside = MuscleBlockPresentation.read(old, records: records, now: week(4),
                                                   calendar: calendar, format: format)
        if case .unavailable(.incompleteCoverage) = outside {} else { Issue.record("Expected unavailable history") }
    }

    @Test func recordedRunningIsUsedOnlyWhenAvailableAndCanBeOverridden() {
        var input = request()
        input.firstRunningKm = nil
        input.secondRunningKm = 30
        let run = RunActivity(id: "run", source: .garmin, startedAt: week(0), durationSeconds: 1200,
                              distanceMeters: 5000)
        guard case let .compared(first, second, _) = read(input, runs: [run]) else {
            Issue.record("Expected matched blocks")
            return
        }
        #expect(first.running.contains("5"))
        #expect(second.running.contains("30"))
        guard case let .compared(missing, _, _) = read(input) else {
            Issue.record("Expected matched blocks without runs")
            return
        }
        #expect(missing.running.contains("not supplied"))
    }

    @Test func referencesExcludeUnratedAndImportedSets() {
        let sets = StrengthPerformance.recordedSets(in: [session(0)], through: week(4))
        let references = MuscleBlockPresentation.references(sets, format: Format(locale: Locale(identifier: "en_US")))
        #expect(references.count == 1)
        #expect(references.first?.loadKg == 80)
    }
}
