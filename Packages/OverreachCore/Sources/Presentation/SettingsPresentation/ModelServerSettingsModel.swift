import Domain
import Foundation
import Observation
import PresentationKit

@MainActor
@Observable
public final class ModelServerSettingsModel {
    public var address = ""
    public var model = ""
    public var token = ""
    public private(set) var models: [String] = []
    public private(set) var message: String?
    public private(set) var isChecking = false
    public private(set) var isConnected = false
    private let store: any ModelServerStore
    private let fetchModels: @Sendable (URL, String?) async throws -> [String]
    private var verified: ModelServerConfiguration?

    public init(store: any ModelServerStore, fetchModels: @escaping @Sendable (URL, String?) async throws -> [String]) {
        self.store = store
        self.fetchModels = fetchModels
    }

    private var draft: ModelServerConfiguration {
        let key = token.trimmingCharacters(in: .whitespacesAndNewlines)
        return ModelServerConfiguration(address: address.trimmingCharacters(in: .whitespacesAndNewlines),
                                        model: model.trimmingCharacters(in: .whitespacesAndNewlines),
                                        token: key.isEmpty ? nil : key)
    }

    public var canSave: Bool {
        guard let verified else { return false }
        let current = draft
        return !isChecking && current.address == verified.address && current.token == verified.token
            && models.contains(current.model)
    }

    public func load() async {
        do {
            guard let saved = try await store.load() else { return }
            address = saved.address
            model = saved.model
            token = saved.token ?? ""
            isConnected = true
        } catch {
            message = L10n.text("Could not read the model server settings.")
        }
    }

    public func check() async {
        guard !isChecking else { return }
        let current = draft
        verified = nil
        models = []
        message = nil
        guard let url = ModelServerConfiguration.endpoint(current.address) else {
            message = L10n.text("Enter a valid HTTPS server address.")
            return
        }
        isChecking = true
        defer { isChecking = false }
        do {
            let available = try await fetchModels(url, current.token)
            guard draft.address == current.address, draft.token == current.token else { return }
            guard !available.isEmpty else {
                message = L10n.text("The server has no models available. Load a model on the server first.")
                return
            }
            models = Array(Set(available)).sorted()
            verified = current
            if !models.contains(model) { model = models[0] }
            message = L10n.text("Connection successful.")
        } catch let error as LLMError {
            message = Self.failureMessage(error)
        } catch {
            message = L10n.text("Could not reach the model server. Check its address and connection.")
        }
    }

    private static func failureMessage(_ error: LLMError) -> String {
        switch error {
        case .tls: return L10n.text("TLS verification failed. Use a certificate trusted by this device.")
        case .httpStatus(401), .httpStatus(403):
            return L10n.text("The server rejected the token. Check its permissions.")
        case .invalidEndpoint: return L10n.text("Enter a valid HTTPS server address.")
        case .invalidResponse: return L10n.text("The server did not return a valid model list.")
        default: return L10n.text("Could not reach the model server. Check its address and connection.")
        }
    }

    public func save() async {
        guard canSave else { return }
        do {
            try await store.save(draft)
            isConnected = true
            message = L10n.text("Model server settings saved.")
        } catch {
            message = L10n.text("Could not save the model server settings.")
        }
    }

    public func disconnect() async {
        do {
            try await store.remove()
            address = ""
            model = ""
            token = ""
            models = []
            verified = nil
            isConnected = false
            message = nil
        } catch {
            message = L10n.text("Could not remove the model server settings.")
        }
    }
}
