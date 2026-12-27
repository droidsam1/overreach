import Foundation

// Provider-independent chat contract (ADR-0074).

public enum LLMProviderKind: String, Codable, Sendable, CaseIterable {
    /// Default provider.
    case openAI
    case anthropic
    /// Any endpoint that speaks the OpenAI chat API (self-hosted or third-party).
    case openAICompatible
}

public enum LLMRole: String, Codable, Sendable {
    case system, user, assistant
}

public struct LLMMessage: Hashable, Codable, Sendable {
    public var role: LLMRole
    public var content: String

    public init(role: LLMRole, content: String) {
        self.role = role
        self.content = content
    }
}

public struct LLMRequest: Sendable {
    public var model: String
    public var messages: [LLMMessage]
    public var maxOutputTokens: Int?

    public init(model: String, messages: [LLMMessage], maxOutputTokens: Int? = nil) {
        self.model = model
        self.messages = messages
        self.maxOutputTokens = maxOutputTokens
    }
}

public struct LLMResponse: Sendable {
    public var text: String
    /// Token counts when reported, including prompt tokens for truncation checks.
    public var inputTokens: Int?
    public var outputTokens: Int?

    public init(text: String, inputTokens: Int? = nil, outputTokens: Int? = nil) {
        self.text = text
        self.inputTokens = inputTokens
        self.outputTokens = outputTokens
    }
}

public enum LLMError: Error, Equatable, Sendable {
    case invalidEndpoint
    case refusedRedirect
    case tooManyRedirects
    case httpStatus(Int)
    case invalidResponse
    case transport
    case tls
    case timedOut
}

/// One adapter per provider implements this. API keys come from the Keychain, never from code.
public protocol LLMProvider: Sendable {
    var kind: LLMProviderKind { get }
    func complete(_ request: LLMRequest) async throws -> LLMResponse
}

/// Device-local configuration. Never include this value in backups or reports.
public struct ModelServerConfiguration: Codable, Equatable, Sendable {
    public var address: String
    public var model: String
    public var token: String?

    public init(address: String, model: String, token: String? = nil) {
        self.address = address
        self.model = model
        self.token = token
    }

    public static func endpoint(_ address: String) -> URL? {
        guard let parts = URLComponents(string: address), parts.scheme?.lowercased() == "https",
              let host = parts.host, !host.isEmpty, parts.user == nil, parts.password == nil,
              parts.query == nil, parts.fragment == nil, let url = parts.url else { return nil }
        return url
    }
}

public protocol ModelServerStore: Sendable {
    func load() async throws -> ModelServerConfiguration?
    func save(_ configuration: ModelServerConfiguration) async throws
    func remove() async throws
}
