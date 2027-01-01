import Analytics
import Domain
import Foundation
import Testing

struct ExecutionStandardCorrectionTests {
    @Test func correctingAChangedSetUpdatesTheNextTargetWithoutChangingTheRawLoad() {
        let lift = Exercise(name: "Bench", primaryMuscles: [.chest], equipment: .barbell)
        let settings = ProgressionSettings(
            scheme: .doubleProgression(sets: 1, minReps: 6, maxReps: 8, targetRPE: 8), incrementKg: 2.5
        )
        let date = Date(timeIntervalSince1970: 1_700_000_000)
        let baseline = StrengthSession(name: "Push", startedAt: date, endedAt: date.addingTimeInterval(60),
                                       entries: [ExerciseEntry(exerciseID: lift.id, sets: [
                                        WorkoutSet(weightKg: 100, reps: 8, rpe: 8)
                                       ])])
        let changed = WorkoutSet(weightKg: 120, reps: 8, rpe: 8, differentExecutionStandard: true)
        var later = StrengthSession(name: "Push", startedAt: date.addingTimeInterval(86_400),
                                   endedAt: date.addingTimeInterval(86_460),
                                   entries: [ExerciseEntry(exerciseID: lift.id, sets: [changed])])
        func next() -> Double? {
            let history = ExerciseExposure.history(of: lift.id, in: [baseline, later])
            return ProgressionTargets.next(history: history, settings: settings).sets.first?.weightKg
        }
        #expect(next() == 102.5)
        #expect(later.entries[0].sets[0].weightKg == 120)
        later.entries[0].sets[0].differentExecutionStandard = false
        #expect(next() == 122.5)
        #expect(later.entries[0].sets[0].id == changed.id)
        #expect(later.entries[0].sets[0].weightKg == 120)
    }
}
