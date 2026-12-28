import Domain
import SettingsPresentation
import SwiftUI

public struct DiagnosticsView: View {
    @Bindable private var model: DiagnosticsModel
    @State private var confirmsClear = false

    public init(model: DiagnosticsModel) { self.model = model }

    public var body: some View {
        Form {
            Section {
                Picker("Operation", selection: $model.selectedOperation) {
                    Text("All operations").tag(nil as DiagnosticOperation?)
                    ForEach(DiagnosticOperation.allCases, id: \.self) { operation in
                        Text(verbatim: DiagnosticsModel.title(operation)).tag(Optional(operation))
                    }
                }
                if model.attempt != nil {
                    Button("Show all attempts") { model.resetFilter() }
                }
            }
            Section("Preview") {
                if model.visible.isEmpty {
                    Text("No diagnostics to show.")
                        .foregroundStyle(.secondary)
                }
                Text(verbatim: model.report)
                    .textSelection(.enabled)
                    .accessibilityLabel(Text(verbatim: model.report))
            }
            Section {
                ShareLink(item: model.report) {
                    Label("Share diagnostics", systemImage: "square.and.arrow.up")
                }
                .disabled(model.visible.isEmpty)
                Button("Clear diagnostics", role: .destructive) { confirmsClear = true }
                    .disabled(model.events.isEmpty)
                if model.clearFailed { Text("Could not clear diagnostics.") }
            } footer: {
                Text("Review the preview before sharing. Diagnostics stay on this device until you share them.")
            }
        }
        .navigationTitle("Diagnostics")
        .task { await model.load() }
        .confirmationDialog("Clear all diagnostics?", isPresented: $confirmsClear, titleVisibility: .visible) {
            Button("Clear diagnostics", role: .destructive) { Task { await model.clear() } }
            Button("Cancel", role: .cancel) {}
        }
    }
}
