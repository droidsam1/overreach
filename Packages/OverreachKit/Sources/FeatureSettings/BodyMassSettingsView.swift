import DesignSystem
import PresentationKit
import SettingsPresentation
import SwiftUI

public struct BodyMassSettingsView: View {
    @State private var model: BodyMassSettingsModel

    public init(model: BodyMassSettingsModel) {
        _model = State(initialValue: model)
    }

    public var body: some View {
        Form {
            Section {
                Toggle("Use body-mass trend", isOn: Binding(
                    get: { model.isEnabled },
                    set: { enabled in Task { await model.setEnabled(enabled) } }
                ))
                .disabled(!model.canEdit)
            } footer: {
                Text("Reads body mass from Apple Health only when enabled. No food, calorie or water data is read.")
                Text("Readings stay on this device and are excluded from backups, reports and AI context.")
            }
            if model.isEnabled {
                Section {
                    Toggle("I am changing weight on purpose", isOn: Binding(
                        get: { model.isIntentionalChange },
                        set: { intentional in Task { await model.setIntentionalChange(intentional) } }
                    ))
                    .disabled(!model.canEdit)
                    if let status = model.status { Text(status).foregroundStyle(.secondary) }
                } footer: {
                    Text("Pauses the body-mass signal for eight weeks. You can turn it back on sooner.")
                    Text(
                        """
                        Compares two 14-day medians. A decline of at least two percent is a heuristic, not a diagnosis.
                        """
                    )
                    Text(HealthAdviceText.disclaimer)
                }
            }
            if let error = model.errorMessage {
                Section {
                    InlineNotice(Text(error), tone: .critical) { Task { await model.load() } }
                }
            }
        }
        .navigationTitle("Body-mass context")
        .task { await model.load() }
    }
}
