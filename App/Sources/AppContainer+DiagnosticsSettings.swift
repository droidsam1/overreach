import SettingsPresentation
import UIKit

extension AppContainer {
    func makeDiagnosticsModel() -> DiagnosticsModel {
        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "Unknown"
        return DiagnosticsModel(journal: diagnostics, build: version, system: UIDevice.current.systemVersion)
    }
}
