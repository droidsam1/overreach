import Domain
import Fixtures
import Foundation
import PlanPresentation
import Testing

private actor PlanJournal: DiagnosticJournal {
    private var entries: [DiagnosticEvent] = []
    func record(_ event: DiagnosticEvent) { entries.append(event) }
    func events() -> [DiagnosticEvent] { entries }
    func clear() { entries = [] }
}

private actor DiagnosticProfiles: ProfileRepository {
    enum Mode { case fail, cancel, succeed }
    private var mode = Mode.succeed
    private var value = AthleteProfile(goal: TrainingGoal(kind: .hybrid, running: RunningGoal(distanceMeters: 5_000)))
    func setMode(_ mode: Mode) { self.mode = mode }
    private func check() throws {
        switch mode {
        case .fail: throw CocoaError(.fileWriteUnknown)
        case .cancel: throw CancellationError()
        case .succeed: break
        }
    }
    func profile() throws -> AthleteProfile { try check(); return value }
    func save(_ profile: AthleteProfile) throws { try check(); value = profile }
}

@MainActor
struct PlanDiagnosticsTests {
    @Test func loadSaveAndScheduleReportTypedOutcomes() async {
        let store = TestStore()
        let profiles = DiagnosticProfiles()
        let journal = PlanJournal()
        let model = PlanModel(profiles: profiles, workouts: store, exercises: store, progression: store,
                              diagnostics: journal)
        await profiles.setMode(.fail)
        await model.load()
        await profiles.setMode(.cancel)
        await model.load()
        await profiles.setMode(.succeed)
        await model.load()
        await profiles.setMode(.fail)
        await model.setTargetDate(Date())
        await profiles.setMode(.cancel)
        await model.setTargetDate(Date())
        await profiles.setMode(.succeed)
        await model.setTargetDate(Date())
        await profiles.setMode(.fail)
        _ = await model.removeRunningEntry(UUID())
        await profiles.setMode(.succeed)
        let entries = await journal.events()
        for operation in [DiagnosticOperation.planLoad, .planSave] {
            let outcomes = entries.filter { $0.operation == operation }.map(\.outcome)
            #expect(outcomes.contains(.failed(reason: .persistence)))
            #expect(outcomes.contains(.cancelled))
            #expect(outcomes.contains(.succeeded))
        }
        #expect(entries.contains { $0.operation == .planSchedule && $0.outcome == .failed(reason: .persistence) })
    }
}
