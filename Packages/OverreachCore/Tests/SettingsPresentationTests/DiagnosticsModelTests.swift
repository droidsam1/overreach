import Domain
import Foundation
import SettingsPresentation
import Testing

private actor JournalFixture: DiagnosticJournal {
    var entries: [DiagnosticEvent] = []
    var refusesClear = false

    func record(_ event: DiagnosticEvent) async { entries.append(event) }
    func events() async -> [DiagnosticEvent] { entries }
    func clear() async throws {
        if refusesClear { throw CocoaError(.fileWriteNoPermission) }
        entries = []
    }
    func denyClear() { refusesClear = true }
}

@MainActor
struct DiagnosticsModelTests {
    @Test func previewFiltersAndSharesTheSameRetainedEventsAfterReload() async {
        let journal = JournalFixture()
        let date = Date(timeIntervalSince1970: 0)
        let id = UUID()
        await journal.record(DiagnosticEvent(attemptID: id, operation: .weatherForecast, outcome: .empty, date: date))
        await journal.record(DiagnosticEvent(
            attemptID: UUID(), operation: .garminSync, outcome: .failed(reason: .transport), date: date
        ))
        let model = DiagnosticsModel(journal: journal, build: "42", system: "18", zone: { _ in 19_800 })
        #expect(model.visible.isEmpty)
        await model.load()
        #expect(model.visible.count == 2)
        model.select(.attempt(id))
        #expect(model.visible.count == 1)
        #expect(model.report.contains("1970-01-01T00:00:00Z (UTC+05:30)"))
        #expect(model.report.contains("App build: 42"))
        #expect(!model.report.contains(id.uuidString))
        model.resetFilter()
        #expect(model.attempt == nil)
        #expect(model.visible.count == 2)
        model.filter(.garminSync)
        #expect(model.attempt == nil)
        #expect(model.visible.first?.operation == .garminSync)
        let relaunched = DiagnosticsModel(journal: journal, build: "42", system: "18", zone: { _ in 19_800 })
        await relaunched.load()
        model.resetFilter()
        #expect(relaunched.report == model.report)
        await relaunched.clear()
        #expect(relaunched.visible.isEmpty)
        #expect(!relaunched.clearFailed)
    }

    @Test func planFailuresHaveSpecificFilterableLabels() async {
        let journal = JournalFixture()
        await DiagnosticAttempt(.planPreview, sink: journal).finish(.failed(reason: .missingRoutine))
        await DiagnosticAttempt(.planImport, sink: journal).finish(.failed(reason: .persistence))
        let model = DiagnosticsModel(journal: journal, build: "1", system: "18")
        await model.load()
        model.filter(.planPreview)
        #expect(model.report.contains("Plan preview · Failed: Missing routine"))
        #expect(!model.report.contains("Plan import"))
        model.filter(.planImport)
        #expect(model.report.contains("Plan import · Failed: Storage error"))
        #expect(!model.report.contains("Plan preview"))
    }

    @Test func failedClearKeepsThePreview() async {
        let journal = JournalFixture()
        await journal.record(DiagnosticEvent(
            attemptID: UUID(), operation: .healthRead, outcome: .partial, date: Date()
        ))
        await journal.denyClear()
        let model = DiagnosticsModel(journal: journal, build: "1", system: "18")
        await model.load()
        await model.clear()
        #expect(model.clearFailed)
        #expect(model.visible.count == 1)
    }
}
