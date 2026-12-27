import AIKit
import SettingsPresentation

extension AppContainer {
    func makeModelServerSettingsModel() -> ModelServerSettingsModel {
        ModelServerSettingsModel(store: ModelServerKeychain()) { url, token in
            try await OpenAICompatibleProvider(baseURL: url, token: token).models()
        }
    }
}
