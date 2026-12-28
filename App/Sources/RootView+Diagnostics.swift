import SettingsPresentation

extension RootView {
    /// Notices can use this route to open the matching journal entry in Settings.
    func showDiagnostics(_ route: DiagnosticRoute) {
        diagnosticsModel.select(route)
        selectedTab = .today
        showsSettings = true
    }
}
