import Foundation

/// Main-actor handoff between foreground App Intents and the scene. Only random file tokens enter defaults.
@MainActor
public struct PlanShortcutQueue {
    public enum Request: Equatable {
        case clipboard, unreadable, invalidSize
        case file(URL)
    }

    private let defaults: UserDefaults
    private let directory: URL
    private let queueKey = "pendingPlanShortcuts"

    public init(defaults: UserDefaults = .standard, directory: URL = FileManager.default.temporaryDirectory) {
        self.defaults = defaults
        self.directory = directory
    }

    public func enqueueClipboard() {
        append(PlanImportModel.clipboardIntentKind)
    }

    /// Forward rejected files to the same visible error and diagnostic path as Files.
    public func stage(_ data: Data?) -> Bool {
        guard let data else {
            append("unreadable")
            return false
        }
        guard !data.isEmpty, data.count <= PlanImportModel.maximumFileBytes else {
            append("invalidSize")
            return false
        }
        do {
            try enqueueFile(data)
            return true
        } catch {
            append("unreadable")
            return false
        }
    }

    private func enqueueFile(_ data: Data) throws {
        let token = UUID()
        try data.write(to: url(for: token), options: .atomic)
        append(token.uuidString)
    }

    public func takeNext() -> Request? {
        var queue = pendingRequests()
        guard !queue.isEmpty else { return nil }
        let token = queue.removeFirst()
        defaults.set(queue, forKey: queueKey)
        if queue.isEmpty { defaults.removeObject(forKey: PlanImportModel.pendingIntentKindKey) }
        if let id = UUID(uuidString: token) { return .file(url(for: id)) }
        switch token {
        case PlanImportModel.clipboardIntentKind: return .clipboard
        case PlanImportModel.fileIntentKind:
            defaults.removeObject(forKey: PlanImportModel.pendingIntentFilePathKey)
            return .file(directory.appendingPathComponent(PlanImportModel.pendingIntentFilename))
        case "invalidSize": return .invalidSize
        default: return .unreadable
        }
    }

    /// The first action after an upgrade may be another Shortcut, before the scene reads the old request.
    private func pendingRequests() -> [String] {
        let queue = defaults.stringArray(forKey: queueKey) ?? []
        guard queue.isEmpty, let kind = defaults.string(forKey: PlanImportModel.pendingIntentKindKey),
              kind == PlanImportModel.clipboardIntentKind || kind == PlanImportModel.fileIntentKind else {
            return queue
        }
        return [kind]
    }

    private func append(_ token: String) {
        var queue = pendingRequests()
        queue.append(token)
        defaults.set(queue, forKey: queueKey)
        // Wake an already active scene, including when two successive requests have the same kind.
        defaults.set(UUID().uuidString, forKey: PlanImportModel.pendingIntentKindKey)
    }

    private func url(for id: UUID) -> URL {
        directory.appendingPathComponent("overreach-shortcut-" + id.uuidString + ".json")
    }
}
