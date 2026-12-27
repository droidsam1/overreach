import SettingsPresentation
import SwiftUI

public struct ModelServerSettingsView: View {
    @State private var model: ModelServerSettingsModel

    public init(model: ModelServerSettingsModel) {
        _model = State(initialValue: model)
    }

    public var body: some View {
        @Bindable var model = model
        Form {
            Section {
                TextField("HTTPS server address", text: $model.address)
                    .textContentType(.URL)
                    .autocorrectionDisabled()
                    #if os(iOS)
                    .textInputAutocapitalization(.never)
                    #endif
                SecureField("Bearer token (optional)", text: $model.token)
                    .autocorrectionDisabled()
                    #if os(iOS)
                    .textInputAutocapitalization(.never)
                    #endif
                Button("Check connection") { Task { await model.check() } }
                    .disabled(model.isChecking)
                if model.isChecking { ProgressView() }
                if !model.models.isEmpty {
                    Picker("Model", selection: $model.model) {
                        ForEach(model.models, id: \.self) { Text(verbatim: $0).tag($0) }
                    }
                }
                Button("Save") { Task { await model.save() } }
                    .disabled(!model.canSave)
                if let message = model.message { Text(message) }
            } footer: {
                Text("Use a trusted HTTPS proxy.")
            }
            if model.isConnected {
                Section {
                    Button("Remove server settings", role: .destructive) {
                        Task { await model.disconnect() }
                    }
                }
            }
        }
        .navigationTitle("Model server (Beta)")
        .task { await model.load() }
    }
}

public struct ModelServerSettingsLink: View {
    private let model: ModelServerSettingsModel

    public init(model: ModelServerSettingsModel) {
        self.model = model
    }

    public var body: some View {
        NavigationLink {
            ModelServerSettingsView(model: model)
        } label: {
            Label("Model server (Beta)", systemImage: "server.rack")
        }
    }
}
