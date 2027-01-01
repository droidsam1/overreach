import Analytics
import Domain
import Testing

@Suite("Reviewed directional substitutions")
struct ReviewedSubstitutionTests {
    @Test func reviewedDirectionsRequirePurposeDoseAndNoPain() throws {
        let pairs = [
            ("Bench Press (Barbell)", "Push Up"),
            ("Squat (Barbell)", "Leg Press"),
            ("Romanian Deadlift (Barbell)", "Romanian Deadlift (Dumbbell)"),
            ("Seated Row (Cable)", "Incline Row (Dumbbell)"),
            ("Bicep Curl (Dumbbell)", "Incline Curl (Dumbbell)")
        ]
        for (first, second) in pairs {
            let original = try #require(ExerciseCatalog.builtIn.first { $0.name == first })
            let substitute = try #require(ExerciseCatalog.builtIn.first { $0.name == second })
            func assess(_ source: Exercise, _ destination: Exercise, focus: TrainingFocus? = .hypertrophy,
                        feasible: Bool = true, pain: Bool = false) -> ExerciseSubstitution.Assessment {
                ExerciseSubstitution.assess(original: source, substitute: destination, confirmedFocus: focus,
                                            feasibleDose: feasible, painRestricted: pain)
            }
            #expect(assess(original, substitute).tier == .keepsGoal)
            let expectedLevel: EvidenceLevel = first == "Bench Press (Barbell)" ? .moderate : .heuristic
            #expect(assess(original, substitute).evidence.level == expectedLevel)
            #expect(!assess(substitute, original).isReviewedPair)
            #expect(assess(substitute, original).tier == .variation)
            #expect(assess(original, substitute, focus: .strength).tier == .variation)
            #expect(assess(original, substitute, focus: nil).tier == .variation)
            #expect(assess(original, substitute, feasible: false).tier == .variation)
            #expect(assess(original, substitute, pain: true).tier != .keepsGoal)
            var custom = substitute
            custom.isCustom = true
            #expect(!assess(original, custom).isReviewedPair)
            let collision = Exercise(name: substitute.name, primaryMuscles: substitute.primaryMuscles,
                                     secondaryMuscles: substitute.secondaryMuscles, equipment: substitute.equipment,
                                     isCustom: true, movementPattern: substitute.movementPattern)
            #expect(!assess(original, collision).isReviewedPair)
        }
    }
}
