import Analytics
import Domain
import Foundation
import Testing

struct LiftingReadinessComparisonTests {
    private let start = Date(timeIntervalSince1970: 1_700_000_000)
    private let lift = UUID()
    private let context = LiftingReadinessComparison.Context(equipment: "rack A", technique: "full", phase: "build")
    private let contract = LiftingReadinessComparison.Contract(
        signal: .sleepHours, source: "watch", exposed: 1...5.9, reference: 7...10
    )

    private func observation(
        day: Double, sleep: Double, reps: Int = 8, rpe: Double? = 7,
        targetReps: Int = 8, reduced: Bool = false, equipment: Bool = false,
        readingOffset: Double = -3600, changed: Bool = false
    ) -> LiftingReadinessComparison.Observation {
        let date = start.addingTimeInterval(day * 86400)
        let prescription = RecordedExerciseTarget.Set(weightKg: 60, reps: targetReps, targetRPE: 7)
        var target = RecordedExerciseTarget(
            sets: [prescription], unavailableSetIndices: [], differentEquipment: equipment
        )
        target.isReducedDay = reduced
        if changed { target.startingSets = [.init(weightKg: 50, reps: 8, targetRPE: 7)] }
        let entry = ExerciseEntry(exerciseID: lift, sets: [WorkoutSet(weightKg: 60, reps: reps, rpe: rpe)],
                                  recordedStrengthTarget: target)
        let session = StrengthSession(name: "Lift", startedAt: date, endedAt: date.addingTimeInterval(3600),
                                      entries: [entry])
        return .init(session: session, entryID: entry.id, context: context, contextEligible: true,
                     readings: [.init(signal: .sleepHours, value: sleep,
                                      availableAt: date.addingTimeInterval(readingOffset), source: "watch")])
    }

    private func evaluate(
        _ observations: [LiftingReadinessComparison.Observation]
    ) -> LiftingReadinessComparison.Evaluation {
        LiftingReadinessComparison.evaluate(
            observations, contract: contract, through: start.addingTimeInterval(30 * 86400),
            split: start.addingTimeInterval(20 * 86400), calendar: Calendar(identifier: .gregorian)
        )
    }

    @Test func shortSleepCanAccompanyStableOrReducedPerformance() {
        let stable = evaluate([observation(day: 0, sleep: 5), observation(day: 1, sleep: 8)])
        #expect(stable.discovery.pairs == 1)
        #expect(stable.discovery.repDifferences.median == 0)
        let shortfall = evaluate([observation(day: 0, sleep: 5, reps: 6, rpe: nil),
                                 observation(day: 1, sleep: 8, rpe: 9)])
        #expect(shortfall.discovery.repDifferences.median == -2)
        #expect(shortfall.discovery.effortDifferences.isEmpty)
        #expect(shortfall.discovery.effortDifferences.median == nil)
    }

    @Test func excludesChangedConditionsAndFutureReadings() {
        let result = evaluate([
            observation(day: 0, sleep: 5, reduced: true),
            observation(day: 1, sleep: 5, equipment: true),
            observation(day: 2, sleep: 5, changed: true),
            observation(day: 3, sleep: 5, readingOffset: 1),
            observation(day: 4, sleep: 5),
            observation(day: 5, sleep: 8, targetReps: 10)
        ]).discovery
        #expect(result.pairs == 0)
        #expect(result.exclusions[.reduced] == 1)
        #expect(result.exclusions[.equipment] == 1)
        #expect(result.exclusions[.target] == 1)
        #expect(result.exclusions[.reading] == 1)
        #expect(result.exclusions[.unmatched] == 2)
    }

    @Test func periodsAndMissingEffortStaySeparate() {
        let result = evaluate([observation(day: 0, sleep: 5, rpe: nil), observation(day: 1, sleep: 8),
                               observation(day: 21, sleep: 5, rpe: 8), observation(day: 22, sleep: 8, rpe: 7)])
        #expect(result.discovery.pairs == 1)
        #expect(result.discovery.effortDifferences.isEmpty)
        #expect(result.heldOut.effortDifferences.median == 1)
        #expect(!result.hasMinimumRepPairs)
    }

    @Test func aReadingCannotContributeTwiceAndDiscoveryCannotCrossSplit() {
        let result = evaluate([
            observation(day: 0, sleep: 5),
            observation(day: 0.5, sleep: 5, readingOffset: -46800),
            observation(day: 1, sleep: 8),
            observation(day: 1.5, sleep: 8),
            observation(day: 19.99, sleep: 5)
        ])
        #expect(result.discovery.pairs == 1)
        #expect(result.discovery.exclusions[.incomplete] == 1)
        #expect(!result.hasMinimumEffortPairs)
    }
}
