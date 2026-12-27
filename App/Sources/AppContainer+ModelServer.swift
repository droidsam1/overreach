import AIKit
import AssistantPresentation
import SettingsPresentation

extension AppContainer {
    func makeTrainingChatModel() -> TrainingChatModel {
        TrainingChatModel(store: ModelServerKeychain()) { url, token in
            OpenAICompatibleProvider(baseURL: url, token: token)
        }
    }

    func makeModelServerSettingsModel() -> ModelServerSettingsModel {
        ModelServerSettingsModel(store: ModelServerKeychain()) { url, token in
            try await OpenAICompatibleProvider(baseURL: url, token: token).models()
        }
    }
}
