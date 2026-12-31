import Domain
import Foundation
import Testing

struct ReviewedMovementTests {
    @Test func sixStableDefinitionsResolve() throws {
        let names = ["Squat (Barbell)", "Romanian Deadlift (Barbell)", "Bench Press (Barbell)",
                     "Seated Row (Cable)", "Bicep Curl (Dumbbell)", "Triceps Pushdown (Cable - Straight Bar)"]
        for name in names {
            let id = UUID.stable("builtin-exercise|" + name)
            let matches = ExerciseCatalog.builtIn.filter { $0.id == id }
            #expect(matches.count == 1)
            let exercise = try #require(matches.first)
            let detail = try #require(ExerciseCatalog.reviewedMovement(for: exercise))
            #expect(!detail.actions.isEmpty)
            #expect(detail.region == nil)
        }
    }

    @Test func rowHasNoAssumedTorsoSupport() throws {
        let row = try #require(ExerciseCatalog.builtIn.first { $0.name == "Seated Row (Cable)" })
        let detail = try #require(ExerciseCatalog.reviewedMovement(for: row))
        #expect(detail.stability == .seatedFeetBraced)
        #expect(detail.loading == .cableDirectionDependent)
    }

    @Test func unsupportedAndEditedDefinitionsDoNotInheritDetails() throws {
        let bench = try #require(ExerciseCatalog.builtIn.first { $0.name == "Bench Press (Barbell)" })
        var edited = bench
        edited.name = "My press"
        #expect(ExerciseCatalog.reviewedMovement(for: edited) == nil)
        edited = bench
        edited.primaryMuscles = [.triceps]
        #expect(ExerciseCatalog.reviewedMovement(for: edited) == nil)
        edited = bench
        edited.isCustom = true
        #expect(ExerciseCatalog.reviewedMovement(for: edited) == nil)
        let custom = Exercise(name: bench.name, primaryMuscles: bench.primaryMuscles, isCustom: true)
        #expect(ExerciseCatalog.reviewedMovement(for: custom) == nil)
        let unsupported = try #require(ExerciseCatalog.builtIn.first { $0.name == "Air Squat" })
        #expect(ExerciseCatalog.reviewedMovement(for: unsupported) == nil)
    }
}
