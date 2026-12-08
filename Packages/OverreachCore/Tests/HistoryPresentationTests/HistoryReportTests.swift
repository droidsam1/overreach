import Domain
import Fixtures
import Foundation
import HistoryPresentation
import Testing

@MainActor
@Suite("Session report from History")
struct HistoryReportTests {
    private let now = Date(timeIntervalSince1970: 1_790_000_000)
    private let bench = Exercise(name: "Bench Press", primaryMuscles: [.chest], equipment: .barbell)

    private func session(daysAgo: Double, reps: [Int]) -> StrengthSession {
        StrengthSession(
            name: "Push", startedAt: now.addingTimeInterval(-daysAgo * 86_400),
            endedAt: now.addingTimeInterval(-daysAgo * 86_400 + 3_600),
            entries: [ExerciseEntry(exerciseID: bench.id, sets: reps.map { WorkoutSet(weightKg: 60, reps: $0, rpe: 8) })]
        )
    }

    @Test func aPastSessionIsComparedWithTheTargetItHadThen() async throws {
        let first = session(daysAgo: 6, reps: [9, 9, 9])
        let second = session(daysAgo: 3, reps: [10, 10, 9])
        let store = TestStore(exercises: [bench], sessions: [first, second])
        let fixedNow = now
        let model = HistoryModel(workouts: store, exercises: store, routines: store, progression: store,
                                 clock: { fixedNow })
        await model.load()

        await model.showReport(for: second.id)

        let report = try #require(model.report)
        #expect(report.title == "Push")
        #expect(report.headline.hasPrefix("60 min · 3 working sets"))
        let row = try #require(report.rows.first)
        #expect(row.outcome == .above)
        #expect(row.outcomeText == "Above target: 60 kg × 10/10/9 vs 60 kg × 9/9/9")
        #expect(report.comparison?.hasPrefix("Volume +7 % compared with the last “Push”") == true)

        model.report = nil
        #expect(model.report == nil)
    }

    @Test func theFirstSessionHasNoTarget() async throws {
        let only = session(daysAgo: 3, reps: [9, 9, 9])
        let store = TestStore(exercises: [bench], sessions: [only])
        let fixedNow = now
        let model = HistoryModel(workouts: store, exercises: store, routines: store, clock: { fixedNow })
        await model.load()

        await model.showReport(for: only.id)

        #expect(model.report?.rows.first?.outcome == .noTarget)
        #expect(model.report?.adherence == nil)
    }
    @Test func applyingAnEditedVolumeProposalOnlyUpdatesTheRoutineOnce() async throws {
        let press = Exercise(name: "Press", primaryMuscles: [.chest])
        let fly = Exercise(name: "Fly", primaryMuscles: [.chest])
        let prescription = RoutinePrescription(
            exerciseID: fly.id, scheme: .linearLoad(sets: 3, reps: 8, targetRPE: 8), restSeconds: 120
        )
        let routine = Routine(name: "Upper", exerciseIDs: [press.id, fly.id], prescriptions: [prescription])
        let entries = [press, fly].map { exercise in
            let sets = [10.0, 10.0, 8.0].map { WorkoutSet(weightKg: 20, reps: 8, rpe: $0) }
            let target = RecordedExerciseTarget.Set(weightKg: 20, reps: 8, targetRPE: 8)
            var recorded = RecordedExerciseTarget(sets: Array(repeating: target, count: 3), unavailableSetIndices: [])
            recorded.performedSetIDs = Dictionary(uniqueKeysWithValues: sets.enumerated().map {
                ($0.offset, $0.element.id)
            })
            recorded.isReducedDay = false
            return ExerciseEntry(exerciseID: exercise.id, sets: sets, recordedStrengthTarget: recorded)
        }
        let date = Date(timeIntervalSince1970: 1_790_000_000)
        let earlier = StrengthSession(
            name: routine.name, startedAt: date.addingTimeInterval(-7 * 86_400), entries: entries, routineID: routine.id
        )
        let current = StrengthSession(name: routine.name, startedAt: date, entries: entries, routineID: routine.id)
        let store = TestStore(exercises: [press, fly], sessions: [earlier, current], routines: [routine])
        let model = HistoryModel(
            workouts: store, exercises: store, routines: store, progression: store,
            clock: { date.addingTimeInterval(60) }
        )
        await model.load()
        await model.showReport(for: current.id)
        let change = try #require(model.report?.routineVolumeChange)
        #expect(await store.allRoutines() == [routine])

        #expect(await model.applyVolumeChange(change, sets: 1))
        let updated = try #require(await store.allRoutines().first)
        #expect(updated.prescription(for: fly.id) == .linearLoad(sets: 1, reps: 8, targetRPE: 8))
        #expect(updated.prescriptionDetails(for: fly.id)?.restSeconds == 120)
        #expect(updated.prescription(for: press.id) == nil)
        let history = await store.sessions(from: earlier.startedAt, to: date.addingTimeInterval(60))
        #expect(history.contains(current))

        #expect(await !model.applyVolumeChange(change, sets: 2))
        #expect(await store.allRoutines() == [updated])
    }
}
