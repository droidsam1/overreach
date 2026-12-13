import Analytics
import Domain
import Foundation
import Testing

@Suite("skill goal progression")
struct SkillProgressionTests {
    private let hold = Exercise(name: "Hang", primaryMuscles: [.back])
    private let pullup = Exercise(name: "Pull-up", primaryMuscles: [.back])
    private let bandPullup = Exercise(name: "Band pull-up", primaryMuscles: [.back])

    private func session(
        _ exercise: Exercise, at day: Int, reps: Int? = nil, seconds: Double? = nil
    ) -> StrengthSession {
        StrengthSession(name: "Skill", startedAt: Date(timeIntervalSince1970: Double(day * 86_400)), entries: [
            ExerciseEntry(exerciseID: exercise.id, sets: [WorkoutSet(reps: reps, durationSeconds: seconds)])
        ])
    }

    @Test func missingDataIsUnknownAndASkippedOptionalSessionAddsNoNegativeObservation() {
        let goal = SkillGoal(measure: .holdSeconds, exerciseID: hold.id, target: 30)
        let result = SkillProgression.assess(goal, in: [])
        #expect(result.status == .unknown)
        #expect(result.latest == nil)
    }

    @Test func holdAndRepetitionTargetsCompareTheLatestCompletedSets() {
        let holdGoal = SkillGoal(measure: .holdSeconds, exerciseID: hold.id, target: 30)
        let holdResult = SkillProgression.assess(holdGoal, in: [session(hold, at: 2, seconds: 35),
                                                                 session(hold, at: 1, seconds: 25)])
        #expect(holdResult.status == .progressing)
        #expect(holdResult.latest == 35)

        let repsGoal = SkillGoal(measure: .reps, exerciseID: bandPullup.id, target: 8)
        let repsResult = SkillProgression.assess(repsGoal, in: [session(bandPullup, at: 2, reps: 4),
                                                                 session(bandPullup, at: 1, reps: 8)])
        #expect(repsResult.status == .regressing)
    }

    @Test func orderedVariationsShowTheLatestLevel() {
        let goal = SkillGoal(measure: .level, levels: [bandPullup.id, pullup.id], target: 2)
        let result = SkillProgression.assess(goal, in: [session(pullup, at: 2, reps: 1),
                                                        session(bandPullup, at: 1, reps: 5)])
        #expect(result.status == .progressing)
        #expect(result.latest == 2)
    }
}
