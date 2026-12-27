import AIKit
import Domain
import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
import Testing

private actor MockTransport: LLMTransport {
    var responses: [LLMHTTPResponse]
    var requests: [URLRequest] = []

    init(_ responses: [LLMHTTPResponse]) { self.responses = responses }

    func send(_ request: URLRequest) async throws -> LLMHTTPResponse {
        requests.append(request)
        guard !responses.isEmpty else { throw URLError(.notConnectedToInternet) }
        return responses.removeFirst()
    }
}

private func reply(_ status: Int = 200, _ body: String = "", location: String? = nil) -> LLMHTTPResponse {
    LLMHTTPResponse(status: status, location: location, body: Data(body.utf8))
}

private func provider(_ transport: MockTransport, url: String = "https://example.com", token: String? = nil)
    -> OpenAICompatibleProvider {
    let endpoint = URL(string: url) ?? URL(fileURLWithPath: "/invalid")
    return OpenAICompatibleProvider(baseURL: endpoint, token: token, transport: transport)
}

@Test func listsModelsAndEncodesChat() async throws {
    let transport = MockTransport([
        reply(200, #"{"data":[{"id":"local","extra":1}]}"#),
        reply(200, #"""
        {"choices":[{"message":{"content":"Hello","reasoning":"ignored"}}],
         "usage":{"prompt_tokens":12,"completion_tokens":2}}
        """#),
    ])
    let client = provider(transport, url: "https://example.com/prefix/v1/", token: "secret")
    #expect(try await client.models() == ["local"])
    let request = LLMRequest(model: "local", messages: [.init(role: .user, content: "Hi")], maxOutputTokens: 42)
    let result = try await client.complete(request)
    #expect(result.text == "Hello")
    #expect(result.inputTokens == 12)
    #expect(result.outputTokens == 2)
    let requests = await transport.requests
    #expect(requests[0].url?.path == "/prefix/v1/models")
    #expect(requests[1].url?.path == "/prefix/v1/chat/completions")
    #expect(requests[1].value(forHTTPHeaderField: "Authorization") == "Bearer secret")
    #expect(requests[1].timeoutInterval == 300)
    let body = try #require(requests[1].httpBody)
    let json = try #require(JSONSerialization.jsonObject(with: body) as? [String: Any])
    #expect(json["stream"] as? Bool == false)
    #expect(json["max_tokens"] as? Int == 42)
    #expect((json["messages"] as? [[String: String]]) == [["role": "user", "content": "Hi"]])
}

@Test(arguments: ["http://example.com", "https://user@example.com", "https://example.com?x=1"])
func rejectsInvalidEndpoints(_ url: String) async {
    let transport = MockTransport([])
    await #expect(throws: LLMError.invalidEndpoint) { try await provider(transport, url: url).models() }
    #expect(await transport.requests.isEmpty)
}

@Test(arguments: ["http://example.com/v1/models", "https://other.example/v1/models",
                  "https://example.com:444/v1/models", "//evil.example/v1/models"])
func refusesOriginChanges(_ location: String) async {
    let transport = MockTransport([reply(302, location: location)])
    await #expect(throws: LLMError.refusedRedirect) { try await provider(transport, token: "secret").models() }
    #expect(await transport.requests.count == 1)
}

@Test func followsSameOriginAndLimitsRedirects() async throws {
    let transport = MockTransport([reply(302, location: "/next"), reply(200, #"{"data":[]}"#)])
    #expect(try await provider(transport).models() == [])
    #expect(await transport.requests.last?.url?.path == "/next")
    let loop = MockTransport(Array(repeating: reply(307, location: "/again"), count: 6))
    await #expect(throws: LLMError.tooManyRedirects) { try await provider(loop).models() }
}

@Test func reportsFailures() async {
    let transport = MockTransport([reply(401), reply(200, "bad"), reply(200, #"{"choices":[]}"#)])
    let client = provider(transport)
    await #expect(throws: LLMError.httpStatus(401)) { try await client.models() }
    await #expect(throws: LLMError.invalidResponse) { try await client.models() }
    let request = LLMRequest(model: "m", messages: [])
    await #expect(throws: LLMError.invalidResponse) { try await client.complete(request) }
    await #expect(throws: LLMError.transport) { try await client.models() }
}

@Test func refusesPostMethodChangingRedirect() async {
    let transport = MockTransport([reply(302, location: "/next")])
    await #expect(throws: LLMError.refusedRedirect) {
        try await provider(transport).complete(LLMRequest(model: "m", messages: []))
    }
}

private struct CancelledTransport: LLMTransport {
    func send(_ request: URLRequest) async throws -> LLMHTTPResponse {
        throw URLError(.cancelled)
    }
}

@Test func propagatesCancellation() async {
    let client = OpenAICompatibleProvider(baseURL: URL(string: "https://example.com") ?? URL(fileURLWithPath: "/"),
                                          transport: CancelledTransport())
    await #expect(throws: CancellationError.self) { try await client.models() }
}
