import Domain
import Fixtures
import Foundation
import HistoryPresentation
import Testing

private struct PartialHistory: WorkoutRepository, UnreadableRecordReporting {
    let session: StrengthSession
    func unreadableRecords() -> UnreadableRecords { UnreadableRecords(sessions: 1) }
    func sessions(from start: Date, to end: Date) -> [StrengthSession] { [session] }
    func save(_ session: StrengthSession) {}
    func deleteSession(id: UUID) {}
}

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

    @Test func partialHistoryDoesNotProduceProgressionReport() async {
        let session = session(daysAgo: 3, reps: [10])
        let store = TestStore(exercises: [bench])
        let fixedNow = now
        let model = HistoryModel(workouts: PartialHistory(session: session), exercises: store, routines: store,
                                 clock: { fixedNow })
        await model.load()
        await model.showReport(for: session.id)
        #expect(model.report == nil)
        #expect(model.errorMessage == "Could not load your history.")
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

    @Test(arguments: [false, true])
    func savedAdaptedSessionSeparatesAdherenceEffortAndProgression(capped: Bool) async throws {
        var saved = session(daysAgo: 3, reps: [8, 8])
        var target = RecordedExerciseTarget(
            sets: Array(repeating: .init(weightKg: 60, reps: 8, targetRPE: 6), count: 2),
            unavailableSetIndices: []
        )
        target.isReducedDay = !capped
        target.performedSetIDs = Dictionary(uniqueKeysWithValues: saved.entries[0].sets.enumerated().map {
            ($0.offset, $0.element.id)
        })
        saved.entries[0].recordedStrengthTarget = target
        saved.entries[0].countsForProgression = false
        if capped { saved.rotationCap = .init(action: .capped, maximumRPE: 6) }
        // Exercise the same Codable data used by backups, without changing its format.
        let restored = try JSONDecoder().decode(StrengthSession.self, from: JSONEncoder().encode(saved))
        let store = TestStore(exercises: [bench], sessions: [restored])
        let model = HistoryModel(workouts: store, exercises: store, routines: store)
        await model.load()
        await model.showReport(for: saved.id)
        let report = try #require(model.report)
        let row = try #require(report.rows.first)
        #expect(row.outcome == .onTarget)
        #expect(report.adherence == "On target or better in 1 of 1 exercises.")
        let explanation = capped
            ? "Effort-capped session: not used for regular progression."
            : "Reduced session: not used for regular progression."
        #expect(row.details.contains(explanation))
        #expect(row.details.contains("Harder than planned: RPE 8 vs RPE 6."))
        #expect(!row.details.contains { $0.hasPrefix("Next time:") })
        #expect(report.shareText.contains(explanation))
        #expect(!report.shareText.contains("Unfinished"))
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
