import Analytics
import Domain
import Foundation
import Testing

struct ExecutionStandardTests {
    private let lift = Exercise(name: "Bench", primaryMuscles: [.chest], equipment: .barbell)
    private let date = Date(timeIntervalSince1970: 1_700_000_000)

    private func session(_ sets: [WorkoutSet], day: Int) -> StrengthSession {
        let start = date.addingTimeInterval(Double(day) * 86_400)
        return StrengthSession(name: "Push", startedAt: start, endedAt: start.addingTimeInterval(60),
                               entries: [ExerciseEntry(exerciseID: lift.id, sets: sets)])
    }

    @Test func changedExecutionCannotAdvanceOrCountAsAMiss() {
        let settings = ProgressionSettings(scheme: .doubleProgression(sets: 1, minReps: 6, maxReps: 8, targetRPE: 8),
                                           incrementKg: 2.5)
        let baseline = (0..<5).map { session([WorkoutSet(weightKg: 100, reps: 8, rpe: 8)], day: $0) }
        let changed = WorkoutSet(weightKg: 120, reps: 8, rpe: 8, differentExecutionStandard: true)
        let final = session([changed], day: 5)
        let before = ExerciseExposure.history(of: lift.id, in: baseline)
        let history = ExerciseExposure.history(of: lift.id, in: baseline + [final])
        #expect(history == before)
        #expect(ExposureIndex(sessions: baseline + [final]).progressionExposures(of: lift.id) == before)
        #expect(ProgressionTargets.next(history: history, settings: settings).sets.first?.weightKg == 102.5)
        #expect(StallDetection.facts(history: history, settings: settings)?.misses
            == StallDetection.facts(history: before, settings: settings)?.misses)
        #expect(ExerciseExposure.excludedSessions(of: lift.id, in: [final])[.differentExecutionStandard] == 1)
        #expect(final.entries[0].sets == [changed])
        #expect(StrengthMetrics.tonnage(of: final.entries[0].sets) == 960)
        let raw = StrengthPerformance.recordedSets(in: [final], through: final.startedAt.addingTimeInterval(60))
        #expect(raw.map(\.setID) == [changed.id])
        #expect(StrengthPerformance.records(in: raw, matching: .heaviestLoad).isEmpty)
    }

    @Test func comparableSiblingAndUnspecifiedLegacySetsRemainEligible() {
        let settings = ProgressionSettings(scheme: .doubleProgression(sets: 1, minReps: 6, maxReps: 8, targetRPE: 8),
                                           incrementKg: 2.5)
        let standard = WorkoutSet(weightKg: 100, reps: 8, rpe: 8)
        let changed = WorkoutSet(weightKg: 120, reps: 8, rpe: 8, differentExecutionStandard: true)
        let final = session([changed, standard], day: 0)
        let history = ExerciseExposure.history(of: lift.id, in: [final])
        #expect(history.first?.sets == [standard])
        #expect(ProgressionTargets.next(history: history, settings: settings).sets.first?.weightKg == 102.5)
        let raw = StrengthPerformance.recordedSets(in: [final], through: final.startedAt.addingTimeInterval(60))
        #expect(raw.count == 2)
        #expect(StrengthPerformance.record(in: raw, matching: .heaviestLoad)?.setID == standard.id)
        #expect(StrengthMetrics.tonnage(of: final.entries[0].sets) == 1760)
        let indexed = ExposureIndex(sessions: [final])
        #expect(indexed.exposures(of: lift.id).first?.sets == [changed, standard])
        #expect(indexed.exposures(of: lift.id).first?.bestEstimatedOneRepMax
            == history.first?.bestEstimatedOneRepMax)
        let target = ExerciseTarget(sets: [PlannedSet(weightKg: 100, reps: 8, targetRPE: 8)], reasons: [])
        let review = SessionReviewer.review(final, targets: [lift.id: target], history: [], exercises: [lift],
                                            settings: [lift.id: settings])
        #expect(review.exercises.first?.outcome == .met)
        #expect(review.exercises.first?.done.sets == [changed, standard])
        #expect(review.tonnageKg == 1760)
        #expect(review.exercises.first?.nextTarget.sets.first?.weightKg == 102.5)
    }
}
