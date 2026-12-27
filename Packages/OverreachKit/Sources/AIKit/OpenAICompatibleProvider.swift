import Domain
import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

/// OpenAI-compatible text chat for the server selected by the user.
public struct OpenAICompatibleProvider: LLMProvider {
    public let kind = LLMProviderKind.openAICompatible
    private let baseURL: URL
    private let token: String?
    private let transport: any LLMTransport

    public init(baseURL: URL, token: String? = nil, transport: any LLMTransport = URLSessionLLMTransport()) {
        self.baseURL = baseURL
        self.token = token
        self.transport = transport
    }

    public func models() async throws -> [String] {
        let data = try await send(path: ["models"])
        guard let response = try? JSONDecoder().decode(ModelList.self, from: data) else {
            throw LLMError.invalidResponse
        }
        return response.data.map(\.id)
    }

    public func complete(_ request: LLMRequest) async throws -> LLMResponse {
        let body = ChatBody(model: request.model, messages: request.messages, maxTokens: request.maxOutputTokens)
        let data = try await send(path: ["chat", "completions"], body: JSONEncoder().encode(body))
        guard let response = try? JSONDecoder().decode(ChatResult.self, from: data),
              let text = response.choices.first?.message.content else { throw LLMError.invalidResponse }
        return LLMResponse(text: text, inputTokens: response.usage?.promptTokens,
                           outputTokens: response.usage?.completionTokens)
    }

    private func send(path: [String], body: Data? = nil) async throws -> Data {
        try await withThrowingTaskGroup(of: Data.self) { group in
            group.addTask { try await perform(path: path, body: body) }
            group.addTask {
                try await Task.sleep(nanoseconds: 300_000_000_000)
                throw LLMError.timedOut
            }
            defer { group.cancelAll() }
            guard let data = try await group.next() else { throw LLMError.transport }
            return data
        }
    }

    private func perform(path: [String], body: Data?) async throws -> Data {
        var url = try endpoint(path: path)
        for attempt in 0...5 {
            try Task.checkCancellation()
            var request = URLRequest(url: url, timeoutInterval: 300)
            request.httpMethod = body == nil ? "GET" : "POST"
            request.httpBody = body
            if body != nil { request.setValue("application/json", forHTTPHeaderField: "Content-Type") }
            if let token, !token.isEmpty { request.setValue("Bearer " + token, forHTTPHeaderField: "Authorization") }
            let response: LLMHTTPResponse
            do {
                response = try await transport.send(request)
            } catch {
                if Task.isCancelled || error is CancellationError || (error as? URLError)?.code == .cancelled {
                    throw CancellationError()
                }
                if let error = error as? URLError,
                   [.secureConnectionFailed, .serverCertificateHasBadDate, .serverCertificateUntrusted,
                    .serverCertificateHasUnknownRoot, .serverCertificateNotYetValid,
                    .clientCertificateRejected, .clientCertificateRequired].contains(error.code) {
                    throw LLMError.tls
                }
                if let error = error as? LLMError { throw error }
                throw LLMError.transport
            }
            if (300..<400).contains(response.status) {
                guard let location = response.location, let next = URL(string: location, relativeTo: url)?.absoluteURL,
                      Self.sameOrigin(baseURL, next), next.user == nil, next.password == nil,
                      [301, 302, 307, 308].contains(response.status),
                      body == nil || [307, 308].contains(response.status) else { throw LLMError.refusedRedirect }
                guard attempt < 5 else { throw LLMError.tooManyRedirects }
                url = next
                continue
            }
            guard (200..<300).contains(response.status) else { throw LLMError.httpStatus(response.status) }
            return response.body
        }
        throw LLMError.tooManyRedirects
    }

    private func endpoint(path: [String]) throws -> URL {
        guard var parts = URLComponents(url: baseURL, resolvingAgainstBaseURL: true),
              parts.scheme?.lowercased() == "https", parts.host?.isEmpty == false,
              parts.user == nil, parts.password == nil, parts.query == nil, parts.fragment == nil else {
            throw LLMError.invalidEndpoint
        }
        var segments = parts.path.split(separator: "/").map(String.init)
        if segments.last != "v1" { segments.append("v1") }
        parts.path = "/" + (segments + path).joined(separator: "/")
        guard let url = parts.url else { throw LLMError.invalidEndpoint }
        return url
    }

    private static func sameOrigin(_ first: URL, _ second: URL) -> Bool {
        first.scheme?.lowercased() == second.scheme?.lowercased()
            && first.host?.lowercased() == second.host?.lowercased()
            && (first.port ?? 443) == (second.port ?? 443)
    }
}

private struct ModelList: Decodable {
    struct Model: Decodable { let id: String }
    let data: [Model]
}

private struct ChatBody: Encodable {
    let model: String
    let messages: [LLMMessage]
    let maxTokens: Int?
    let stream = false

    enum CodingKeys: String, CodingKey {
        case model, messages, stream
        case maxTokens = "max_tokens"
    }
}

private struct ChatResult: Decodable {
    struct Choice: Decodable {
        let message: ChatMessage
    }
    let choices: [Choice]
    let usage: ChatUsage?
}

private struct ChatMessage: Decodable { let content: String? }

private struct ChatUsage: Decodable {
    let promptTokens: Int?
    let completionTokens: Int?

    enum CodingKeys: String, CodingKey {
        case promptTokens = "prompt_tokens"
        case completionTokens = "completion_tokens"
    }
}
