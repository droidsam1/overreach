import AIKit
import AssistantPresentation
import SettingsPresentation

extension AppContainer {
    func makeTrainingChatModel() -> TrainingChatModel {
        let importer = PlanImportModel(
            exercises: exercises, routines: routines, progression: progression, profiles: profiles,
            runSources: metricsSources, backup: backup, diagnostics: diagnostics
        )
        let planner = ChatPlanner(importer: importer, workouts: workouts)
        return TrainingChatModel(store: ModelServerKeychain(), planner: planner) { url, token in
            OpenAICompatibleProvider(baseURL: url, token: token)
        }
    }

    func makeModelServerSettingsModel() -> ModelServerSettingsModel {
        ModelServerSettingsModel(store: ModelServerKeychain()) { url, token in
            try await OpenAICompatibleProvider(baseURL: url, token: token).models()
        }
    }
}
