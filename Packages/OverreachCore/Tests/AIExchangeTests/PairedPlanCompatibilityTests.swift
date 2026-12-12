@testable import AIExchange
import Domain
import Foundation
import Testing

@Suite("Paired plan compatibility")
struct PairedPlanCompatibilityTests {
    @Test func serialPlansRemainReadableButPairFieldsNeverFlatten() throws {
        for version in 1...2 {
            let serial = """
                {"format":"overreach.plan","version":\(version),
                "routines":[{"name":"Arms","exercises":["Curl","Extension"]}]}
                """
            #expect(try PlanMessageReader.read(serial).get().routines?.count == 1)
            for key in ["pairs", "groups", "supersets", "pairID"] {
                let paired = serial.replacingOccurrences(
                    of: "\"name\":\"Arms\"", with: "\"\(key)\":[],\"name\":\"Arms\"")
                guard case .failure(.invalid) = PlanMessageReader.read(paired) else {
                    Issue.record("Unsupported \(key) must block import")
                    continue
                }
            }
        }
    }

    @Test func updatingAPairedRoutineRequiresExplicitUnpairingInTheApp() throws {
        let firstExercise = Exercise(name: "Curl", primaryMuscles: [.biceps])
        let secondExercise = Exercise(name: "Extension", primaryMuscles: [.triceps])
        let pair = ExercisePair(
            first: firstExercise.id, second: secondExercise.id, roundSeconds: 120,
            firstRecoverySeconds: 120, secondRecoverySeconds: 120)
        let routine = Routine(name: "Arms", exerciseIDs: [firstExercise.id, secondExercise.id], pairs: [pair])
        let text = #"""
            {"format":"overreach.plan","version":1,
            "routines":[{"name":"Arms","exercises":["Curl","Extension"]}]}
            """#
        let message = try PlanMessageReader.read(text).get()
        let imported = PlanImporter.plan(
            message, exercises: [firstExercise, secondExercise], routines: [routine], settings: [:])
        #expect(!imported.canImport)
        #expect(!imported.issues.isEmpty)
    }

    @Test func workloadUsesTheSamePairScheduleWithEditedRecovery() {
        let firstExercise = Exercise(name: "Curl", primaryMuscles: [.biceps])
        let secondExercise = Exercise(name: "Extension", primaryMuscles: [.triceps])
        let pair = ExercisePair(
            first: firstExercise.id, second: secondExercise.id, roundSeconds: 120,
            firstRecoverySeconds: 120, secondRecoverySeconds: 90)
        let routine = Routine(
            name: "Arms", exerciseIDs: [firstExercise.id, secondExercise.id],
            prescriptions: [
                .init(
                    exerciseID: firstExercise.id, scheme: .linearLoad(sets: 3, reps: 10, targetRPE: 8), restSeconds: 120
                ),
                .init(
                    exerciseID: secondExercise.id, scheme: .linearLoad(sets: 2, reps: 10, targetRPE: 8), restSeconds: 90
                ),
            ], pairs: [pair])
        #expect(
            PlanWorkload.workload(
                routine, catalog: [firstExercise.id: firstExercise, secondExercise.id: secondExercise], settings: [:]
            ).seconds == 450)
    }
}
