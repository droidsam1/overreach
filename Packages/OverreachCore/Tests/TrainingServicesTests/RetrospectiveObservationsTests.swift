import Analytics
import Domain
import Foundation
import Testing
import TrainingServices

/// Lifting and recovery only compare when a caller supplies verified context.
struct RetrospectiveObservationsTests {
    private let now = Date(timeIntervalSince1970: 1_790_000_000)
    private let calendar = Calendar(identifier: .gregorian)
    /// The last day of the compared quarter.
    private var end: CalendarDay { RetrospectiveObservations.Window(now: now, calendar: calendar).last }

    private struct Nights: MetricsSource {
        let kind = DataSourceKind.appleHealth
        let metrics: [DailyMetrics]
        let runList: [RunActivity]

        func isAvailable() async -> Bool { true }
        func dailyMetrics(in range: ClosedRange<CalendarDay>) async throws -> [DailyMetrics] { metrics }
        func runs(from start: Date, to end: Date) async throws -> [RunActivity] { runList }
    }

    private func observations(
        _ verified: VerifiedComparisonContext, cancelled: Bool = false
    ) async -> RetrospectiveObservations? {
        let morning = end.adding(days: -1, calendar: calendar).startDate(in: calendar)
        var night = DailyMetrics(day: end.adding(days: -1, calendar: calendar), sources: [.appleHealth])
        night.sleepSeconds = 8 * 3_600
        night.sleepEnd = morning.addingTimeInterval(7 * 3_600)
        let run = RunActivity(
            id: "run", source: .appleHealth, startedAt: morning.addingTimeInterval(12 * 3_600),
            durationSeconds: 1_800, distanceMeters: 5_000
        )
        let loader = TrainingRecordLoader(
            sources: [Nights(metrics: [night], runList: [run])], activity: [], checkIns: nil,
            workouts: Workouts(sessions: verified.lifting.map(\.session)), exercises: nil, recordedStrength: nil,
            routines: nil, progression: nil, cycle: nil
        )
        let snapshot = await loader.load(now: now, profile: AthleteProfile(), calendar: calendar)
        let task = Task {
            if cancelled { withUnsafeCurrentTask { $0?.cancel() } }
            return await snapshot.retrospectiveObservations(
                profile: AthleteProfile(),
                runResolution: RunDeduplication.resolve(snapshot.runOriginals, choices: [:]),
                now: now, calendar: calendar, verified: verified
            )
        }
        return await task.value
    }

    /// Short sleep on a day is followed by two reps fewer on the first set.
    private func liftingPairs() -> [LiftingReadinessComparison.Observation] {
        let lift = UUID()
        let offsets = (0..<12).map { -80 + 4 * $0 } + (0..<6).map { -26 + 4 * $0 }
        return offsets.flatMap { offset in
            [(offset, 5.0, 6), (offset + 1, 8.0, 8)].map { day, sleep, reps in
                let start = end.adding(days: day, calendar: calendar).startDate(in: calendar)
                    .addingTimeInterval(12 * 3_600)
                let target = RecordedExerciseTarget(
                    sets: [.init(weightKg: 60, reps: 8, targetRPE: 7)], unavailableSetIndices: []
                )
                let entry = ExerciseEntry(
                    exerciseID: lift, sets: [WorkoutSet(weightKg: 60, reps: reps, rpe: 7)],
                    recordedStrengthTarget: target
                )
                let session = StrengthSession(
                    name: "Lift", startedAt: start, endedAt: start.addingTimeInterval(3_600), entries: [entry]
                )
                return LiftingReadinessComparison.Observation(
                    session: session, entryID: entry.id,
                    context: .init(equipment: "rack", technique: "full", phase: "build"), contextEligible: true,
                    readings: [.init(
                        signal: .sleepHours, value: sleep, availableAt: start.addingTimeInterval(-3_600),
                        source: DataSourceKind.appleHealth.rawValue
                    )]
                )
            }
        }
    }

    private func recoveryDays(afterTraining: Double = 45) -> [PersonalRecoveryResponse.Day] {
        let key = PersonalRecoveryResponse.Key(
            source: "garmin", protocolID: "overnight", trainingPhase: "build", cycleContext: "none",
            fitnessBand: "usual", sleepOpportunity: "usual"
        )
        let events = Set((0..<12).map { -85 + 4 * $0 } + (0..<6).map { -24 + 4 * $0 })
        return (-90 ..< 0).map { offset in
            .init(
                day: end.adding(days: offset, calendar: calendar), key: key,
                exposure: events.contains(offset) ? .familiarRun : nil, confirmedRest: !events.contains(offset),
                rmssd: events.contains(offset - 1) ? afterTraining : 50, pulse: 60
            )
        }
    }

    @Test func withoutVerifiedContextLiftingAndRecoveryStayAbsent() async {
        guard let result = await observations(.init()) else {
            Issue.record("Expected a result")
            return
        }
        #expect(result.entries.map(\.series) == RetrospectiveObservations.Series.allCases)
        #expect(result.entries[0].outcome == .absent(.noHistory))
        #expect(result.entries[2].outcome == .absent(.contextNotRecorded))
    }

    @Test(arguments: [
        ("2026-01-01T00:00:00Z", "2025-12-31", "2025-10-03", "2026-04-01"),
        ("2026-03-31T23:59:59Z", "2025-12-31", "2025-10-03", "2026-04-01"),
        ("2026-04-01T00:00:00Z", "2026-03-31", "2026-01-01", "2026-07-01"),
        ("2026-12-31T12:00:00Z", "2026-09-30", "2026-07-03", "2027-01-01")
    ])
    func theWindowIsTheLastCompletedQuarter(read: String, last: String, first: String, next: String) throws {
        var utc = Calendar(identifier: .gregorian)
        utc.timeZone = try #require(TimeZone(identifier: "UTC"))
        let date = try #require(ISO8601DateFormatter().date(from: read))
        let window = RetrospectiveObservations.Window(now: date, calendar: utc)
        func text(_ day: CalendarDay) -> String {
            String(format: "%04d-%02d-%02d", day.year, day.month, day.day)
        }
        #expect([text(window.last), text(window.first), text(window.nextUpdate)] == [last, first, next])
    }

    /// Four looks a year, each on its own quarter.
    @Test func underNoEffectAYearRarelyShowsAFinding() {
        func perYear(_ perLook: Double) -> Double { 1 - (1 - perLook) * (1 - perLook) * (1 - perLook) * (1 - perLook) }
        let atFloors = 2 * RetrospectiveObservations.chance(atLeast: 9, of: 12)
            * RetrospectiveObservations.chance(atLeast: 5, of: 6)
        #expect(perYear(atFloors) < 0.063)
        #expect(perYear(2 * 0.11 * 0.11) < 0.094)
    }

    /// Reading further back for the comparisons must not change what Today, the export or the charts read.
    @Test func comparisonReadsLeaveTheOtherWindowsAlone() async {
        let recent = end.adding(days: 80, calendar: calendar)
        let old = end.adding(days: -80, calendar: calendar)
        let history = History(days: [old, recent])
        let loader = TrainingRecordLoader(
            sources: [history], activity: [], checkIns: history, workouts: nil, exercises: nil,
            recordedStrength: nil, routines: nil, progression: nil, cycle: nil
        )
        let plain = await loader.load(now: now, profile: nil, calendar: calendar)
        let wide = await loader.load(now: now, profile: nil, calendar: calendar, comparisonFrom: old)
        #expect(wide.metrics.value == plain.metrics.value)
        #expect(wide.metricsBySource == plain.metricsBySource)
        #expect(wide.allCheckIns == plain.allCheckIns)
        #expect(wide.record.metrics == plain.record.metrics)
        #expect(plain.comparisonMetrics.map(\.day) == [recent])
        #expect(wide.comparisonMetrics.map(\.day) == [old, recent])
        #expect(wide.comparisonCheckIns.map(\.day) == [old, recent])
    }

    @Test(arguments: [false, true])
    func oneFailingRecordingSourceKeepsTheOthers(preserveOriginals: Bool) async {
        let recording = RecordedStrengthActivity(
            id: "kept", source: .garmin, startedAt: now.addingTimeInterval(-86_400), durationSeconds: 3_600
        )
        let loader = TrainingRecordLoader(
            sources: [], activity: [], checkIns: nil, workouts: nil, exercises: nil,
            recordedStrength: CombinedRecordedStrengthSource(
                [Recordings(stored: [], failed: true), Recordings(stored: [recording], failed: false)],
                preserveOriginals: preserveOriginals
            ),
            routines: nil, progression: nil, cycle: nil
        )
        let snapshot = await loader.load(now: now, profile: nil, calendar: calendar)
        #expect(snapshot.record.recordings == [recording])
        #expect(snapshot.strengthOriginals == [recording])
        #expect(snapshot.otherTrainingReadFailed)
    }

    @Test func aDifferenceThatReadsAsZeroIsNotAFinding() async throws {
        let context = VerifiedComparisonContext(recovery: recoveryDays(afterTraining: 49.99))
        let result = try #require(await observations(context))
        #expect(result.entries[2].outcome == .absent(.inconsistent))
    }

    @Test func aCancelledReadGivesNoResult() async {
        #expect(await observations(.init(), cancelled: true) == nil)
    }

    @Test func theSignGateNeedsMostPairsOnOneSide() {
        #expect(RetrospectiveObservations.chance(atLeast: 5, of: 6) == 7.0 / 64)
        #expect(RetrospectiveObservations.chance(atLeast: 9, of: 12) == 299.0 / 4_096)
        #expect(RetrospectiveObservations.chance(atLeast: 0, of: 12) == 1)
    }

    /// Under no effect each untied pair falls either way. Enumerates every outcome of both periods exactly.
    @Test func underNoEffectBothPeriodsRarelyAgree() {
        func shown(_ successes: Int, _ pairs: Int) -> Bool {
            RetrospectiveObservations.chance(atLeast: successes, of: pairs) <= 0.11
        }
        func rate(of pairs: Int) -> Double {
            (0...pairs).filter { shown($0, pairs) }.min()
                .map { RetrospectiveObservations.chance(atLeast: $0, of: pairs) } ?? 0
        }
        // Both directions, at the floors and above them.
        #expect(2 * rate(of: 12) * rate(of: 6) < 0.017)
        for earlier in 12...60 {
            for recent in 6...30 {
                let perFinding = 2 * rate(of: earlier) * rate(of: recent)
                #expect(perFinding <= 0.0242)
                // Lifting, running and the two recovery findings together.
                #expect(4 * perFinding < 0.1)
            }
        }
    }

    @Test func verifiedContextGivesDatedPairsAndVariation() async throws {
        let context = VerifiedComparisonContext(lifting: liftingPairs(), recovery: recoveryDays())
        let result = try #require(await observations(context))
        guard case let .observed(lifting) = result.entries[0].outcome,
              case let .observed(recovery) = result.entries[2].outcome
        else {
            Issue.record("Expected lifting and recovery findings: \(result.entries)")
            return
        }
        let reps = try #require(lifting.first)
        #expect(reps.measure == .liftingReps)
        #expect(reps.earlier.pairs == 12 && reps.recent.pairs == 6)
        #expect(reps.earlier.median == -2 && reps.recent.spread == -2 ... -2)
        #expect(reps.earlier.dates.upperBound < reps.recent.dates.lowerBound)
        let hrv = try #require(recovery.first)
        #expect(hrv.measure == .hrvAfterRuns)
        #expect(hrv.earlier.median == -10 && hrv.recent.median == -10)
        #expect(hrv.earlier.dates.upperBound < hrv.recent.dates.lowerBound)
    }
}

private struct Recordings: RecordedStrengthSource {
    let stored: [RecordedStrengthActivity]
    let failed: Bool

    func strengthActivities(from start: Date, to end: Date) async -> [RecordedStrengthActivity] { stored }
    func readStrengthActivities(from start: Date, to end: Date) async -> RecordedStrengthReading {
        RecordedStrengthReading(stored, failed: failed)
    }
}

/// Honors the requested ranges, so a wider read is visible.
private struct History: MetricsSource, CheckInRepository {
    let kind = DataSourceKind.appleHealth
    let days: [CalendarDay]

    func isAvailable() async -> Bool { true }
    func dailyMetrics(in range: ClosedRange<CalendarDay>) async throws -> [DailyMetrics] {
        days.filter { range.contains($0) }.map { DailyMetrics(day: $0, sources: [.appleHealth]) }
    }
    func runs(from start: Date, to end: Date) async throws -> [RunActivity] { [] }
    func checkIn(for day: CalendarDay) async throws -> CheckIn? { nil }
    func checkIns(in range: ClosedRange<CalendarDay>) async throws -> [CheckIn] {
        days.filter { range.contains($0) }.map { CheckIn(day: $0) }
    }
    func save(_ checkIn: CheckIn) async throws {}
}

private struct Workouts: WorkoutRepository {
    let stored: [StrengthSession]

    init(sessions: [StrengthSession]) { stored = sessions }
    func sessions(from start: Date, to end: Date) async throws -> [StrengthSession] { stored }
    func save(_ session: StrengthSession) async throws {}
    func save(_ sessions: [StrengthSession]) async throws {}
    func deleteSession(id: UUID) async throws {}
    func containsSession(id: UUID) async throws -> Bool { false }
    func readableSessions() async throws -> [StrengthSession] { stored }
}
