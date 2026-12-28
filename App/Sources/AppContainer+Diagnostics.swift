import DiagnosticsStore
import Domain

extension AppContainer {
    /// The one journal of the app (ADR-0076). Reading it at launch applies the age limit to the stored file.
    static func liveDiagnostics() -> any DiagnosticJournal {
        let journal = FileDiagnosticJournal()
        Task { _ = await journal.events() }
        return journal
    }
}
