import Analytics
import Domain
import Foundation
import Testing

@Suite("Per-cycle outcome contrasts")
struct CycleContrastsTests {
    private let calendar = CycleFixture.calendar
    private let exercise = UUID()

    private func date(_ offset: Int) -> Date {
        CycleFixture.day(offset).startDate(in: calendar).addingTimeInterval(10 * 3_600)
    }

    /// Two complete cycles of 28 days: starts at -61, -33 and -5.
    private var history: CycleHistory { CycleFixture.history([28, 28]) }

    private func lift(
        _ offset: Int, rpe: Double = 7, reps: Int = 5, kg: Double = 60, counts: Bool = true
    ) -> StrengthSession {
        StrengthSession(
            name: "Lift", startedAt: date(offset), endedAt: date(offset).addingTimeInterval(3_600),
            entries: [ExerciseEntry(
                exerciseID: exercise, sets: [WorkoutSet(weightKg: kg, reps: reps, rpe: rpe)],
                countsForProgression: counts
            )]
        )
    }

    private func run(
        _ offset: Int, heartRate: Double = 150, pace: Double = 360, minutes: Double = 30,
        source: DataSourceKind = .garmin, kind: RunActivity.Kind = .training
    ) -> RunActivity {
        RunActivity(
            id: "\(source.rawValue)\(offset)", source: source, startedAt: date(offset),
            durationSeconds: minutes * 60, distanceMeters: minutes * 60 / pace * 1_000,
            averageHeartRate: heartRate, kind: kind
        )
    }

    private func observations(
        _ record: CycleContrasts.Record, _ outcome: CycleContrasts.Outcome
    ) -> [CycleContrasts.Observation] {
        CycleContrasts.observations(record, calendar: calendar)[outcome] ?? []
    }

    private func observation(_ offset: Int, _ value: Double) -> CycleContrasts.Observation {
        .init(id: "\(offset)", startedAt: date(offset), day: CycleFixture.day(offset), value: value)
    }

    private func contrasts(
        _ observations: [CycleContrasts.Observation], history: CycleHistory? = nil,
        mode: CycleTrackingMode = .naturalCycle, paused: Bool = false
    ) -> [CycleContrasts.Contrast] {
        CycleContrasts.contrasts(
            of: observations, history: history ?? self.history, mode: mode,
            pregnancyOrBreastfeeding: paused, calendar: calendar
        )
    }

    @Test("one contrast per complete cycle: the 5 days before the next period minus the rest")
    func windowAgainstOtherDays() {
        // First cycle: days -61 to -34, window from -38. Second: -33 to -6, window from -10.
        let result = contrasts([
            observation(-39, 2), observation(-38, 8), observation(-34, 6), observation(-50, 4),
            observation(-11, 1), observation(-10, 5), observation(-4, 100)
        ])
        #expect(result.map(\.value) == [4, 4])
        #expect(result.map(\.insideCount) == [2, 1])
        #expect(result.map(\.outsideCount) == [2, 1])
        #expect(result.first?.cycleStart == CycleFixture.day(-61))
        #expect(result.first?.nextStart == CycleFixture.day(-33))
    }

    @Test("a cycle without both sides is skipped")
    func incompleteSides() {
        #expect(contrasts([observation(-37, 5), observation(-20, 3)]).isEmpty)
    }

    @Test("bleeding days are on neither side")
    func bleedingDays() {
        #expect(contrasts([observation(-33, 9), observation(-8, 5)]).isEmpty)
    }

    @Test("no contrast outside a natural cycle, when paused or after a failed read")
    func gates() {
        let values = [observation(-20, 1), observation(-8, 2)]
        #expect(contrasts(values).count == 1)
        #expect(contrasts(values, mode: .hormonalContraception).isEmpty)
        #expect(contrasts(values, paused: true).isEmpty)
        #expect(contrasts(values, history: CycleFixture.history([28, 28], isComplete: false)).isEmpty)
    }

    @Test("a probably missed period leaves that cycle out")
    func missedLog() {
        let long = CycleFixture.history([28, 56])
        #expect(contrasts([observation(-30, 1), observation(-8, 2)], history: long).isEmpty)
    }

    @Test("a missed period stays out however old the cycle is", arguments: [5, 6, 12])
    func oldMissedLog(later: Int) {
        let lengths = [28, 56] + Array(repeating: 28, count: later)
        let old = CycleFixture.history(lengths)
        let start = CycleFixture.starts(lengths, lastStart: -5)[1]
        let values = [observation(start + 10, 1), observation(start + 54, 2)]
        #expect(contrasts(values, history: old).isEmpty)
        #expect(old.lengths.filter(\.isProbablyMissedLog).count == (later < CycleHistory.recentCycles ? 1 : 0))
    }

    @Test("an old long cycle answered as real counts, one answered as a missed log does not")
    func oldAnswers() {
        let lengths = [28, 56] + Array(repeating: 28, count: 6)
        let starts = CycleFixture.starts(lengths, lastStart: -5)
        let values = [observation(starts[1] + 10, 1), observation(starts[1] + 54, 2)]
        let answered = { (answer: LongCycleAnswer) in
            let log = CycleDayLog(day: CycleFixture.day(starts[2]), longCycle: answer)
            return CycleFixture.history(lengths, logs: [log])
        }
        #expect(contrasts(values, history: answered(.realCycle)).map(\.value) == [1])
        #expect(contrasts(values, history: answered(.missedLog)).isEmpty)
    }

    @Test("a heart rate filled from another device's copy is not pooled")
    func filledHeartRate() {
        var bare = run(-20)
        bare.averageHeartRate = nil
        let record = CycleContrasts.Record(runs: [
            bare, run(-20, heartRate: 170, source: .appleHealth), run(-18), run(-16)
        ])
        #expect(observations(record, .runHeartRate).map(\.id) == ["garmin-18", "garmin-16"])
    }

    @Test("effort and reps are compared at identical loads with 3 sessions, against their mean")
    func liftingValues() {
        let record = CycleContrasts.Record(sessions: [
            lift(-20, rpe: 6, reps: 4), lift(-18, rpe: 7, reps: 5), lift(-16, rpe: 8, reps: 6),
            lift(-14, kg: 62.5), lift(-12, kg: 62.5)
        ])
        #expect(observations(record, .liftingRPE).map(\.value) == [-1, 0, 1])
        #expect(observations(record, .reps).map(\.value) == [-1, 0, 1])
    }

    @Test("sets marked as not counting give no value")
    func notCounting() {
        let record = CycleContrasts.Record(sessions: [lift(-20), lift(-18), lift(-16, counts: false)])
        #expect(observations(record, .liftingRPE).isEmpty)
    }

    @Test("sick days, symptoms, pain, travel, stress and competition days are excluded")
    func exclusions() {
        let day = CycleFixture.day(-14)
        let kept = [lift(-20), lift(-18), lift(-16)]
        var base = CycleContrasts.Record(sessions: kept + [lift(-14)], runs: [run(-14)])
        #expect(observations(base, .liftingRPE).count == 4)
        let checkIns = [
            CheckIn(day: day, isSick: true),
            CheckIn(day: day, exerciseWarningSigns: true),
            CheckIn(day: day, localizedPain: LocalizedPain(zone: .knee)),
            CheckIn(day: day, stress: 4),
            CheckIn(day: day, deviationCause: .travel),
            CheckIn(day: day, context: .init(question: .runningPain, answer: .yes))
        ]
        for checkIn in checkIns {
            base.checkIns = [checkIn]
            #expect(observations(base, .liftingRPE).count == 3)
            #expect(observations(base, .runHeartRate).isEmpty)
        }
        base.checkIns = [CheckIn(day: day, sleepQuality: 1, deviationCause: .alcohol)]
        #expect(observations(base, .liftingRPE).count == 4)
        base.checkIns = []
        base.competitionDays = [day]
        #expect(observations(base, .liftingRPE).count == 3)
        base.competitionDays = []
        var report = RunPainReport(run(-14))
        report.answer(during: 2, after: 0, settledByMorning: true)
        base.painReports = [report]
        #expect(observations(base, .liftingRPE).count == 3)
        base.painReports = []
        base.runs = [run(-14, kind: .race)]
        #expect(observations(base, .liftingRPE).count == 3)
    }

    @Test("a deload excludes reps only")
    func deload() {
        let record = CycleContrasts.Record(
            sessions: [lift(-20), lift(-18), lift(-16), lift(-14)],
            deloads: [CycleFixture.day(-15)...CycleFixture.day(-13)]
        )
        #expect(observations(record, .reps).count == 3)
        #expect(observations(record, .liftingRPE).count == 4)
    }

    @Test("cramps and headache in the cycle log exclude nothing")
    func cycleSymptoms() {
        let symptoms = CycleSymptoms(cramps: 3, headache: 3)
        let logged = CycleFixture.history(
            [28, 28], logs: [CycleDayLog(day: CycleFixture.day(-8), symptoms: symptoms)]
        )
        #expect(contrasts([observation(-20, 1), observation(-8, 2)], history: logged).map(\.value) == [1])
    }

    @Test("run heart rate takes long enough runs near the median pace")
    func runFilters() {
        let record = CycleContrasts.Record(runs: [
            run(-20), run(-18, heartRate: 152), run(-16, pace: 390), run(-14, pace: 420),
            run(-12, minutes: 19)
        ])
        let found = observations(record, .runHeartRate)
        #expect(found.map(\.value) == [150, 152, 150])
        #expect(found.map(\.pace) == [360, 360, 390])
    }

    @Test("sources and treadmill runs are never pooled")
    func runSeries() {
        let record = CycleContrasts.Record(runs: [
            run(-20), run(-18), run(-16, source: .appleHealth), run(-14, kind: .treadmill)
        ])
        #expect(observations(record, .runHeartRate).map(\.id) == ["garmin-20", "garmin-18"])
    }
}
