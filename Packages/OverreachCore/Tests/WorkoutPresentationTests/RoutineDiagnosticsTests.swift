import Domain
import Fixtures
import Foundation
import Testing
@testable import WorkoutPresentation

private actor RoutineJournal: DiagnosticJournal {
    private var entries: [DiagnosticEvent] = []
    func record(_ event: DiagnosticEvent) { entries.append(event) }
    func events() -> [DiagnosticEvent] { entries }
    func clear() { entries = [] }
}

private actor RoutineStore: RoutineRepository {
    enum Mode { case fail, cancel, succeed }
    private var mode = Mode.succeed
    private var routines: [Routine] = []
    func setMode(_ mode: Mode) { self.mode = mode }
    private func check() throws {
        switch mode {
        case .fail: throw CocoaError(.fileWriteUnknown)
        case .cancel: throw CancellationError()
        case .succeed: break
        }
    }
    func allRoutines() throws -> [Routine] { try check(); return routines }
    func save(_ routine: Routine) throws { try check(); routines.append(routine) }
    func deleteRoutine(id: UUID) throws { try check(); routines.removeAll { $0.id == id } }
}

@MainActor
struct RoutineDiagnosticsTests {
    @Test func routinePreflightDistinguishesReadFailureCancellationAndConflict() async {
        let routines = RoutineStore()
        let journal = RoutineJournal()
        let model = RoutinesModel(routines: routines, exercises: TestStore(), diagnostics: journal)
        let routine = Routine(name: "Private", exerciseIDs: [])
        await routines.setMode(.fail)
        #expect(await model.checkCurrent(routine) == .unavailable)
        await routines.setMode(.cancel)
        #expect(await model.checkCurrent(routine) == .cancelled)
        await routines.setMode(.succeed)
        #expect(await model.checkCurrent(routine) == .changed)
        try? await routines.save(routine)
        #expect(await model.checkCurrent(routine) == .current)
        let outcomes = await journal.events().map(\.outcome)
        #expect(outcomes == [.failed(reason: .persistence), .cancelled, .failed(reason: .conflict), .succeeded])
    }

    @Test func routineFailuresCancellationAndRetry() async {
        let exercise = Exercise(name: "Private", primaryMuscles: [.chest], equipment: .barbell)
        let exercises = TestStore(exercises: [exercise])
        let routines = RoutineStore()
        let journal = RoutineJournal()
        let model = RoutinesModel(routines: routines, exercises: exercises, diagnostics: journal)
        await routines.setMode(.fail)
        await model.load()
        await routines.setMode(.cancel)
        await model.load()
        await routines.setMode(.succeed)
        await model.load()
        let editor = model.newEditor()
        editor.name = "Private routine"
        editor.addExercise(id: exercise.id)
        await routines.setMode(.fail)
        #expect(!(await editor.save()))
        await routines.setMode(.cancel)
        #expect(!(await editor.save()))
        await routines.setMode(.succeed)
        #expect(await editor.save())
        guard let id = model.routines.first?.id else {
            Issue.record("Expected saved routine")
            return
        }
        await routines.setMode(.fail)
        await model.delete(id)
        await routines.setMode(.succeed)
        await model.delete(id)
        let entries = await journal.events()
        for operation in [DiagnosticOperation.routineLoad, .routineSave] {
            let outcomes = entries.filter { $0.operation == operation }.map(\.outcome)
            #expect(outcomes.contains(.failed(reason: .persistence)))
            #expect(outcomes.contains(.cancelled))
            #expect(outcomes.contains(.succeeded))
        }
        #expect(entries.contains { $0.operation == .routineDelete && $0.outcome == .failed(reason: .persistence) })
        #expect(entries.contains { $0.operation == .routineDelete && $0.outcome == .succeeded })
    }
}
