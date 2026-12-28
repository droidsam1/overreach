import AppIntents
import AssistantPresentation
import Foundation

struct ImportPlanFromClipboardIntent: AppIntent {
    nonisolated(unsafe) static var title: LocalizedStringResource = "Import plan from clipboard"
    nonisolated(unsafe) static var description = IntentDescription("Review an Overreach plan copied from an AI reply.")
    nonisolated(unsafe) static var openAppWhenRun = true

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        PlanShortcutQueue().enqueueClipboard()
        return .result(dialog: "Opening the plan preview.")
    }
}

struct ImportPlanFromFileIntent: AppIntent {
    nonisolated(unsafe) static var title: LocalizedStringResource = "Import plan from file"
    nonisolated(unsafe) static var description = IntentDescription("Open an Overreach plan file for review.")
    @Parameter(title: "Overreach plan file", supportedTypeIdentifiers: ["com.droidsam.overreach.plan"])
    var file: IntentFile?

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        guard let file, let data = try? file.data, data.count <= PlanImportModel.maximumFileBytes,
              let text = String(data: data, encoding: .utf8), PlanImportModel.isPlanText(text) else {
            return .result(dialog: "The selected file is not a readable Overreach plan.")
        }
        try PlanShortcutQueue().enqueueFile(data)
        return .result(dialog: "Opening the plan preview.")
    }
}

struct OverreachPlanShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: ImportPlanFromClipboardIntent(),
            phrases: ["Import plan from clipboard in \(.applicationName)"],
            shortTitle: "Import plan",
            systemImageName: "doc.on.clipboard"
        )
        AppShortcut(
            intent: ImportPlanFromFileIntent(),
            phrases: ["Import plan file in \(.applicationName)"],
            shortTitle: "Import plan file",
            systemImageName: "doc.text"
        )
    }
}
