import Analytics
import Domain
import Foundation

/// One hybrid athlete over four 18-day cycles. Each cycle holds a squat alone, a hard run then squats 6 h later,
/// an easy run then squats 6 h later, squats then an easy run 6 h later, and an easy run alone.
struct PairingFixture {
    static let squat = UUID(uuidString: "00000000-0000-0000-0000-000000000001") ?? UUID()

    let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0) ?? .gmt
        return calendar
    }()
    let origin = Date(timeIntervalSince1970: 1_790_000_000 - 1_790_000_000.truncatingRemainder(dividingBy: 86_400))

    var lifts: [RunLiftPairingComparison.Lift] = []
    var measuredRuns: [RunLiftPairingComparison.Run] = []
    var runs: [RunActivity] = []
    var strength: [StrengthSession] = []
    var purposes: [String: PlannedRun.Purpose] = [:]
    var checkIns: [CheckIn] = []
    var painReports: [RunPainReport] = []

    func date(_ day: Int, _ hour: Double) -> Date {
        origin.addingTimeInterval(Double(day) * 86_400 + hour * 3_600)
    }

    /// Cycle day offsets.
    static let squatAlone = 0, hardThenSquat = 3, easyThenSquat = 9, squatThenEasy = 12, runAlone = 15

    static func standard(
        afterHardReps: Int = 6, afterEasyReps: Int = 8, runAfterSquatMeters: Double = 6_000
    ) -> PairingFixture {
        var fixture = PairingFixture()
        fixture.addRun("warm-a", day: -6, hour: 7)
        fixture.addRun("warm-b", day: -3, hour: 7)
        for cycle in 0..<4 {
            let base = cycle * 18
            fixture.addLift(day: base + squatAlone, hour: 15)
            fixture.addHardRun("hard-\(cycle)", day: base + hardThenSquat, hour: 8)
            fixture.addLift(day: base + hardThenSquat, hour: 15, reps: afterHardReps)
            fixture.addLift(day: base + 6, hour: 15)
            fixture.addRun("before-\(cycle)", day: base + easyThenSquat, hour: 8, measured: false)
            fixture.addLift(day: base + easyThenSquat, hour: 15, reps: afterEasyReps)
            fixture.addLift(day: base + squatThenEasy, hour: 8)
            fixture.addRun("after-\(cycle)", day: base + squatThenEasy, hour: 15, meters: runAfterSquatMeters)
            fixture.addRun("alone-\(cycle)", day: base + runAlone, hour: 15)
        }
        return fixture
    }

    @discardableResult
    mutating func addLift(
        day: Int, hour: Double, reps: Int = 8, rpe: Double? = 7, goal: String? = "strength",
        ended: Bool = true, eligible: Bool = true, prescribedSets: Int = 3, performedSets: Int = 3,
        load: Double = 100, performedLoad: Double? = nil, laterReps: Int? = nil, adjustedLoad: Double? = nil
    ) -> UUID {
        let start = date(day, hour)
        let prescription = RecordedExerciseTarget.Set(weightKg: load, reps: 8, targetRPE: 7)
        var target = RecordedExerciseTarget(
            sets: Array(repeating: prescription, count: prescribedSets), unavailableSetIndices: []
        )
        // The workout lowers the sets after the first and keeps the plan it started from.
        if let adjustedLoad {
            target.startingSets = target.sets
            for index in target.sets.indices.dropFirst() { target.sets[index].weightKg = adjustedLoad }
        }
        let entry = ExerciseEntry(
            exerciseID: Self.squat,
            sets: (0..<performedSets).map { set in
                WorkoutSet(weightKg: performedLoad ?? load, reps: set > 0 ? laterReps ?? reps : reps, rpe: rpe)
            },
            recordedStrengthTarget: target
        )
        let session = StrengthSession(
            name: "Squat", startedAt: start, endedAt: ended ? start.addingTimeInterval(3_600) : nil,
            entries: [entry], source: ended ? .app : .strongImport
        )
        strength.append(session)
        lifts.append(.init(
            session: session, entryID: entry.id, goal: goal,
            context: .init(equipment: "rack", technique: "full", phase: "build"), contextEligible: eligible
        ))
        return session.id
    }

    mutating func addHardRun(_ id: String, day: Int, hour: Double) {
        runs.append(activity(id, day: day, hour: hour, meters: 8_000))
        purposes[id] = .intervals
    }

    mutating func addRun(
        _ id: String, day: Int, hour: Double, meters: Double = 6_000, goal: String? = "base", measured: Bool = true,
        aerobicEffect: Double? = nil, duration: Double? = nil
    ) {
        var run = activity(id, day: day, hour: hour, meters: meters)
        run.aerobicTrainingEffect = aerobicEffect
        if let duration {
            run.durationSeconds = duration
            run.elapsedSeconds = duration
        }
        runs.append(run)
        purposes[id] = .easy
        guard measured else { return }
        let report = RunEffortReport(
            run, sessionRPE: 4, easyRunProtocol: "easy 30", conditionsComparable: true, progressionComparable: true
        )
        measuredRuns.append(.init(goal: goal, observation: .init(
            run: run, report: report, context: .init(route: "park", sensorID: "strap", phase: "build"),
            contextEligible: true, temperatureCelsius: 12, readings: []
        )))
    }

    /// Apple Health's copy of a recorded run, starting two minutes earlier.
    func healthCopy(of id: String) -> RunActivity? {
        runs.first { $0.id == id }.map { run in
            RunActivity(
                id: "health-" + id, source: .appleHealth, startedAt: run.startedAt.addingTimeInterval(-120),
                durationSeconds: run.durationSeconds, distanceMeters: run.distanceMeters,
                elapsedSeconds: run.elapsedSeconds, kind: run.kind
            )
        }
    }

    private func activity(_ id: String, day: Int, hour: Double, meters: Double) -> RunActivity {
        RunActivity(
            id: id, source: .garmin, startedAt: date(day, hour), durationSeconds: 1_800, distanceMeters: meters,
            elapsedSeconds: 1_800, kind: .training
        )
    }

    func evaluate(coveredSinceDay: Int? = -30, throughDay: Int = 74) -> RunLiftPairingComparison.Result {
        RunLiftPairingComparison.evaluate(
            lifts: lifts, runs: measuredRuns,
            history: .init(
                runs: runs, strength: strength, lowerBody: [Self.squat], purposes: purposes, checkIns: checkIns,
                painReports: painReports, coveredSince: coveredSinceDay.map { date($0, 0) }
            ),
            through: date(throughDay, 23), calendar: calendar
        )
    }
}
