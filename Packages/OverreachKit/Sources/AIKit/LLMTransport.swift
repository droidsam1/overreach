import Domain
import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

/// A single HTTP exchange. Redirects are handled by the adapter.
public protocol LLMTransport: Sendable {
    func send(_ request: URLRequest) async throws -> LLMHTTPResponse
}

public struct LLMHTTPResponse: Sendable {
    public var status: Int
    public var location: String?
    public var body: Data

    public init(status: Int, location: String? = nil, body: Data) {
        self.status = status
        self.location = location
        self.body = body
    }
}

private final class NoAutomaticRedirects: NSObject, URLSessionTaskDelegate {
    func urlSession(
        _ session: URLSession, task: URLSessionTask,
        willPerformHTTPRedirection response: HTTPURLResponse, newRequest request: URLRequest,
        completionHandler: @escaping @Sendable (URLRequest?) -> Void
    ) {
        completionHandler(nil)
    }
}

public struct URLSessionLLMTransport: LLMTransport {
    public init() {}

    public func send(_ request: URLRequest) async throws -> LLMHTTPResponse {
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 300
        config.timeoutIntervalForResource = 300
        let session = URLSession(configuration: config, delegate: NoAutomaticRedirects(), delegateQueue: nil)
        defer { session.invalidateAndCancel() }
        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse else { throw LLMError.invalidResponse }
        return LLMHTTPResponse(status: http.statusCode,
                               location: http.value(forHTTPHeaderField: "Location"), body: data)
    }
}
