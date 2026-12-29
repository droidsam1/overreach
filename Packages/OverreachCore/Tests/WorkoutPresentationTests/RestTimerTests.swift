import Domain
import Fixtures
import Foundation
import Testing
@testable import WorkoutPresentation

actor RecordingAlerts: RestAlertScheduler {
    enum Event: Equatable {
        case scheduled(Date, String, String)
        case cancelled
    }

    private(set) var events: [Event] = []

    func scheduleRestEnd(at date: Date, title: String, body: String) -> DiagnosticOutcome {
        events.append(.scheduled(date, title, body))
        return .succeeded
    }

    func cancelRestEnd() { events.append(.cancelled) }
}

@MainActor
@Suite("Rest timer")
struct RestTimerTests {
    private let now = Date(timeIntervalSince1970: 1_790_000_000)
    private let bench = Exercise(name: "Bench Press", primaryMuscles: [.chest], equipment: .barbell)

    private func makeModel(focus: TrainingFocus? = .strength) async -> (WorkoutModel, RecordingAlerts) {
        let store = TestStore(exercises: [bench])
        let alerts = RecordingAlerts()
        let fixedNow = now
        let model = WorkoutModel(
            workouts: store, exercises: store, progression: store, restAlerts: alerts, clock: { fixedNow }
        )
        model.start()
        await model.setSessionFocus(focus)
        await model.add(bench)
        return (model, alerts)
    }

    private func completeFirstSet(_ model: WorkoutModel) {
        model.setDone(true, set: model.exercises[0].sets[0].id, in: model.exercises[0].id)
    }

    @Test func aCompletedSetStartsTheSuggestedRest() async throws {
        let (model, alerts) = await makeModel()
        #expect(!model.rest.isActive)

        completeFirstSet(model)

        #expect(model.exercises[0].sets[0].isDone)
        let start = try #require(model.rest.state(at: now))
        #expect(start.remaining == "3:00")
        #expect(start.progress == 0)
        #expect(start.title == "Rest" && start.dismissTitle == "Skip")
        #expect(start.exerciseName == "Bench Press")
        #expect(start.suggestion ==
            "Default rest 3:00 · coaching heuristic (exercise-rest-defaults). Adjust to maintain performance.")

        await model.rest.alertsSettled()
        #expect(await alerts.events == [
            .scheduled(now.addingTimeInterval(180), "Rest over", "Next set: Bench Press"),
        ])
    }

    @Test func hypertrophyIsTheFallbackWithoutAFocus() async throws {
        let (model, _) = await makeModel(focus: nil)
        completeFirstSet(model)
        let state = try #require(model.rest.state(at: now))
        #expect(state.remaining == "1:30")
        #expect(state.suggestion.contains("(exercise-rest-defaults)"))
    }

    @Test func timerPreviewAndRestoreRespectExerciseDemandAndOverrides() async throws {
        for profile in [nil, .compound, .isolation, .unilateral] as [ExerciseProgressionProfile?] {
            let exercise = Exercise(name: "Custom", primaryMuscles: [.chest], equipment: .machine,
                                    progressionProfile: profile)
            for explicit in [nil, 45] as [Int?] {
                let store = TestStore(exercises: [exercise])
                let fixedNow = now
                let model = WorkoutModel(workouts: store, exercises: store, progression: store, clock: { fixedNow })
                let prescription = RoutinePrescription(
                    exerciseID: exercise.id,
                    scheme: .doubleProgression(sets: 3, minReps: 8, maxReps: 12, targetRPE: 8), restSeconds: explicit
                )
                await model.start(Routine(name: "Test", focus: .hypertrophy, exerciseIDs: [exercise.id],
                                          prescriptions: [prescription]))
                let draft = try #require(model.exercises.first)
                let seconds = explicit ?? (profile == .compound || profile == .unilateral ? 120 : 90)
                #expect(draft.restPrescription.seconds == seconds)
                #expect(draft.summary.focusLine.contains(explicit == nil ? "default rest" : "rest"))
                model.setDone(true, set: draft.workingSets[0].id, in: draft.id)
                #expect(model.rest.draft?.durationSeconds == seconds)
                model.rest.addTime()
                let saved = try #require(model.rest.draft)
                model.rest.skip()
                model.rest.restore(saved, for: draft)
                #expect(model.rest.draft?.endsAt == saved.endsAt)
                #expect(model.rest.draft?.setID == saved.setID)
                #expect(model.rest.draft?.durationSeconds == seconds + 15)
            }
        }
    }

    @Test func countsDownFromTheEndTime() async throws {
        let (model, _) = await makeModel()
        completeFirstSet(model)

        let running = try #require(model.rest.state(at: now.addingTimeInterval(59.5)))
        #expect(running.remaining == "2:01")
        let finished = try #require(model.rest.state(at: now.addingTimeInterval(200)))
        #expect(finished.remaining == "0:00")
        #expect(finished.isFinished && finished.progress == 1)
        #expect(finished.title == "Rest over" && finished.dismissTitle == "Dismiss")
    }

    @Test func adjustingMovesTheEndAndTheAlert() async throws {
        let (model, alerts) = await makeModel()
        completeFirstSet(model)

        model.rest.addTime()
        #expect(model.rest.state(at: now)?.remaining == "3:15")
        #expect(model.rest.state(at: now)?.progress == 0)
        model.rest.removeTime()
        model.rest.removeTime()
        #expect(model.rest.state(at: now)?.remaining == "2:45")

        await model.rest.alertsSettled()
        let last = await alerts.events.last
        #expect(last == .scheduled(now.addingTimeInterval(165), "Rest over", "Next set: Bench Press"))
    }

    @Test func removingAllTheTimeEndsTheRest() async {
        let (model, alerts) = await makeModel(focus: .endurance)
        completeFirstSet(model)  // 30 s
        model.rest.removeTime()
        #expect(model.rest.isActive)
        model.rest.removeTime()
        #expect(!model.rest.isActive)
        await model.rest.alertsSettled()
        #expect(await alerts.events.last == .cancelled)
    }

    @Test func skippingCancelsTheAlert() async {
        let (model, alerts) = await makeModel()
        completeFirstSet(model)
        model.rest.skip()
        #expect(model.rest.state(at: now) == nil)
        await model.rest.alertsSettled()
        #expect(await alerts.events.last == .cancelled)
    }

    @Test func undoingTheSetStopsItsRest() async {
        let (model, _) = await makeModel()
        let exercise = model.exercises[0]
        completeFirstSet(model)
        model.setDone(false, set: exercise.sets[1].id, in: exercise.id)  // already pending: nothing changes
        #expect(model.rest.isActive)
        model.setDone(false, set: exercise.sets[0].id, in: exercise.id)
        #expect(!model.rest.isActive)
        #expect(!model.exercises[0].sets[0].isDone)
    }

    @Test func removingTheExerciseOrClosingTheSessionStopsTheRest() async {
        let (model, _) = await makeModel()
        completeFirstSet(model)
        model.removeExercise(model.exercises[0].id)
        #expect(!model.rest.isActive)

        await model.add(bench)
        completeFirstSet(model)
        model.discard()
        #expect(!model.rest.isActive)
    }
}
