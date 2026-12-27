import Domain
import Fixtures
import Foundation
import PresentationKit
import Testing
import WorkoutPresentation

/// The reasons under a target say what to do today, with the numbers of the target.
@MainActor
@Suite("Target instructions")
struct TargetInstructionTests {
    private let now = Date(timeIntervalSince1970: 1_790_000_000)
    private let bench = Exercise(name: "Bench Press", primaryMuscles: [.chest], equipment: .barbell)
    private let format = Format(locale: Locale(identifier: "en_US"))

    private func session(daysAgo: Double, weight: Double, reps: [Int]) -> StrengthSession {
        StrengthSession(
            name: "Push",
            startedAt: now.addingTimeInterval(-daysAgo * 86_400),
            entries: [ExerciseEntry(
                exerciseID: bench.id, sets: reps.map { WorkoutSet(weightKg: weight, reps: $0, rpe: 8) }
            )]
        )
    }

    private func firstReason(history: [StrengthSession]) async throws -> String {
        let store = TestStore(exercises: [bench], sessions: history)
        let fixedNow = now
        let model = WorkoutModel(workouts: store, exercises: store, progression: store, clock: { fixedNow })
        await model.load()
        model.start()
        await model.add(exerciseID: bench.id)
        let exercise = try #require(model.exercises.first)
        return try #require(exercise.summary(format: format).reasons.first)
    }

    @Test func topOfTheRangeSaysToAddLoadAndRestartTheReps() async throws {
        let reason = try await firstReason(history: [
            session(daysAgo: 6, weight: 60, reps: [11, 11, 11]),
            session(daysAgo: 3, weight: 60, reps: [12, 12, 12]),
        ])
        #expect(reason.hasPrefix("Today: go up to 62.5 kg and start again at 8 reps. Last time every set reached 12."))
    }

    @Test func insideTheRangeSaysWhichRepsToTryAndWhenLoadGoesUp() async throws {
        let reason = try await firstReason(history: [
            session(daysAgo: 6, weight: 60, reps: [8, 8, 8]),
            session(daysAgo: 3, weight: 60, reps: [9, 9, 8]),
        ])
        #expect(reason.hasPrefix(
            "Today: try 10/10/9 reps with 60 kg. At 12 reps on every set, "
                + "increase the weight if the available step is manageable."
        ))
    }

    @Test func twiceBelowTheRangeSaysToDropTheWeight() async throws {
        let history = [
            session(daysAgo: 6, weight: 75, reps: [8, 7, 7]),
            session(daysAgo: 3, weight: 75, reps: [8, 7, 6]),
        ]
        let reason = try await firstReason(history: history)
        #expect(reason.hasPrefix(
            "Today: drop to 72.5 kg and aim for 8 reps. The last two times, some sets fell short of 8 with the "
                + "previous weight."
        ))
    }

    @Test func completedRepsWithHighEffortExplainTheHold() async throws {
        let history = StrengthSession(name: "Push", startedAt: now.addingTimeInterval(-3 * 86_400), entries: [
            ExerciseEntry(exerciseID: bench.id, sets: [9.5, 8, 8].map {
                WorkoutSet(weightKg: 100, reps: 6, rpe: $0)
            })
        ])
        let store = TestStore(exercises: [bench], sessions: [history])
        try await store.save(ProgressionSettings(
            scheme: .linearLoad(sets: 3, reps: 6, targetRPE: 8), incrementKg: 2.5
        ), for: bench.id)
        let fixedNow = now
        let model = WorkoutModel(workouts: store, exercises: store, progression: store, clock: { fixedNow })
        await model.load()
        model.start()
        await model.add(exerciseID: bench.id)
        let exercise = try #require(model.exercises.first)
        #expect(exercise.target.sets.allSatisfy { $0.weightKg == 100 && $0.reps == 6 })
        #expect(exercise.summary(format: format).reasons.first?.hasPrefix(
            "Effort was high. Do fewer reps or use less weight if you need more reps in reserve."
        ) == true)
    }

    /// Less assistance is harder, and an unloaded set has no weight to lower: only offer fewer reps.
    @Test(arguments: [("Pull Up (Assisted)", 20.0), ("Push Up", nil)])
    func highEffortWithoutALowerableWeightOffersFewerReps(name: String, weight: Double?) async throws {
        let exercise = Exercise(
            name: name, primaryMuscles: [.back], equipment: weight == nil ? .bodyweight : .machine,
            progressionProfile: weight == nil ? .bodyweightStrength : .assistedBodyweight
        )
        let history = [6.0, 3].map { daysAgo in
            StrengthSession(name: "Workout", startedAt: now.addingTimeInterval(-daysAgo * 86_400), entries: [
                ExerciseEntry(exerciseID: exercise.id, sets: (0..<3).map { _ in
                    WorkoutSet(weightKg: weight, reps: 7, rpe: 9.5)
                })
            ])
        }
        let store = TestStore(exercises: [exercise], sessions: history)
        let fixedNow = now
        let model = WorkoutModel(workouts: store, exercises: store, progression: store, clock: { fixedNow })
        await model.load()
        model.start()
        await model.add(exerciseID: exercise.id)
        let drafted = try #require(model.exercises.first)
        let reason = try #require(drafted.summary(format: format).reasons.first)
        #expect(reason.hasPrefix("Effort was high. Do fewer reps if you need more reps in reserve."))

        for index in model.exercises[0].sets.indices where !model.exercises[0].sets[index].isWarmUp {
            model.exercises[0].sets[index].weightKg = weight
            model.exercises[0].sets[index].reps = 7
            model.exercises[0].sets[index].rpe = 9.5
            model.exercises[0].sets[index].isDone = true
        }
        #expect(await model.finish())
        let row = try #require(model.summary?.rows.first)
        #expect(row.details.contains("Effort was high. Do fewer reps if you need more reps in reserve."))
    }

    @Test(arguments: [[9.5, 9.5, 9.5], [9.5, 9.5, 8]])
    func resetAfterHighEffortNamesEffort(sessionRPE: [Double]) async throws {
        let sessions = sessionRPE.enumerated().map { index, rpe in
            let reps = rpe > 8 ? 6 : 5
            return StrengthSession(
                name: "Push", startedAt: now.addingTimeInterval(Double(index - 3) * 3 * 86_400),
                entries: [ExerciseEntry(exerciseID: bench.id, sets: (0..<3).map { _ in
                    WorkoutSet(weightKg: 100, reps: reps, rpe: rpe)
                })]
            )
        }
        let store = TestStore(exercises: [bench], sessions: sessions)
        try await store.save(ProgressionSettings(
            scheme: .linearLoad(sets: 3, reps: 6, targetRPE: 8), incrementKg: 2.5
        ), for: bench.id)
        let fixedNow = now
        let model = WorkoutModel(workouts: store, exercises: store, progression: store, clock: { fixedNow })
        await model.load()
        model.start()
        await model.add(exerciseID: bench.id)
        let exercise = try #require(model.exercises.first)
        #expect(exercise.summary(format: format).reasons.first?
            .contains("after 3 sessions in a row with high effort or missing reps") == true)
    }

    @Test func withoutHistoryItExplainsHowToChooseTheWeight() async throws {
        let reason = try await firstReason(history: [])
        #expect(reason.hasPrefix("First time: choose a weight for 8 reps that leaves about"))
    }

    @Test func everyInstructionKeepsItsEvidenceLevel() async throws {
        let reason = try await firstReason(history: [session(daysAgo: 3, weight: 60, reps: [10, 10, 10])])
        #expect(reason.hasSuffix("evidence)") || reason.hasSuffix("heuristic)"))
    }
}
