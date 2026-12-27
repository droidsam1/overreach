import AIExchange
import Domain
import Foundation
import Observation
import PresentationKit

public struct ChatContext: Equatable, Sendable {
    public let report: String
    public let analysis: String

    public let groups: Set<ContextMetricGroup>
    public let includesCycle: Bool
    public let includesBodyMass: Bool
    public let periodWeeks: Int?

    public init(
        report: String, analysis: String, groups: Set<ContextMetricGroup> = [],
        includesCycle: Bool = false, includesBodyMass: Bool = false, periodWeeks: Int? = nil
    ) {
        self.report = report
        self.analysis = analysis
        self.groups = groups
        self.includesCycle = includesCycle
        self.includesBodyMass = includesBodyMass
        self.periodWeeks = periodWeeks
    }

    public var preview: String {
        Self.instructions + "\n\n" + report + "\n\n" + analysis
    }

    public static let instructions = "Use the supplied context and deterministic analysis to answer questions. "
        + "Use computed facts without recalculating them. State uncertainty and do not diagnose. "
        + "Training advice in prose has not been validated by Overreach."
}

@MainActor
@Observable
public final class TrainingChatModel {
    public struct Reply: Identifiable {
        public let id = UUID()
        public let message: LLMMessage
        public let possiblyTruncated: Bool
        /// The question as typed, without the reply format sent with a plan request.
        public let text: String
        /// The check of a plan in the model's reply.
        public let plan: ChatPlan?

        init(message: LLMMessage, possiblyTruncated: Bool, text: String? = nil, plan: ChatPlan? = nil) {
            self.message = message
            self.possiblyTruncated = possiblyTruncated
            self.text = text ?? message.content
            self.plan = plan
        }
    }

    public static var replyNotice: String {
        L10n.text(
            "The model on your server wrote these replies. Overreach did not check them. "
                + "They are not a diagnosis or medical advice."
        )
    }

    public static var truncationNotice: String {
        L10n.text(
            "The server may have received only part of the context. "
                + "Increase the server's context size and try again."
        )
    }

    public private(set) var host: String?
    public private(set) var preview: String?
    public private(set) var replies: [Reply] = []
    public private(set) var isSending = false
    public private(set) var isApproved = false
    public private(set) var isConfigured = false
    public private(set) var errorMessage: String?
    private var approvedContext: ChatContext?
    private var configuration: ModelServerConfiguration?
    private var pending: Task<Void, Never>?
    private var generation = UUID()
    private let store: any ModelServerStore
    private let provider: @Sendable (URL, String?) -> any LLMProvider

    /// Checks and imports plans from replies. Without it, replies are only text.
    public let planner: ChatPlanner?

    public init(
        store: any ModelServerStore, planner: ChatPlanner? = nil,
        provider: @escaping @Sendable (URL, String?) -> any LLMProvider
    ) {
        self.planner = planner
        self.store = store
        self.provider = provider
    }

    public func refreshConfiguration() async {
        let saved = try? await store.load()
        isConfigured = saved.flatMap { ModelServerConfiguration.endpoint($0.address) } != nil
    }

    /// Prepare a fresh consent screen for this exact server and selection.
    public func prepare(_ context: ChatContext?) async {
        cancel()
        let id = generation
        let saved = try? await store.load()
        guard generation == id else { return }
        guard let context, let saved, let url = ModelServerConfiguration.endpoint(saved.address) else {
            reset()
            return
        }
        if approvedContext != context || configuration != saved {
            reset()
        }
        configuration = saved
        host = url.absoluteString
        preview = context.preview
        isApproved = approvedContext == context
    }

    public func approve(_ context: ChatContext) {
        guard preview == context.preview, configuration != nil else { return }
        approvedContext = context
        isApproved = true
    }

    public func decline() { reset() }

    public func cancel() {
        generation = UUID()
        pending?.cancel()
        pending = nil
        isSending = false
    }

    public func reset() {
        cancel()
        planner?.clear()
        approvedContext = nil
        configuration = nil
        host = nil
        preview = nil
        replies = []
        isApproved = false
        errorMessage = nil
    }

    /// - Parameter asksForPlan: sends the importable reply format with the question.
    public func send(_ question: String, context: ChatContext?, asksForPlan: Bool = false) async {
        let question = question.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !isSending, !question.isEmpty, let context, approvedContext == context,
              let config = configuration, let url = ModelServerConfiguration.endpoint(config.address) else { return }
        isSending = true
        let id = generation
        let saved = try? await store.load()
        guard generation == id else { return }
        guard saved == config else {
            reset()
            await prepare(context)
            return
        }
        let history = replies.map(\.message)
        let sent = asksForPlan ? question + "\n\n" + PlanMessage.formatGuide : question
        let messages = [LLMMessage(role: .system, content: ChatContext.instructions),
                        LLMMessage(role: .user, content: context.report + "\n\n" + context.analysis)] + history
            + [LLMMessage(role: .user, content: sent)]
        let client = provider(url, config.token)
        let task = Task { @MainActor in
            defer {
                if self.generation == id {
                    self.isSending = false
                    self.pending = nil
                }
            }
            do {
                let response = try await client.complete(LLMRequest(model: config.model, messages: messages))
                guard !Task.isCancelled, self.generation == id else { return }
                let estimate = max(1, messages.reduce(0) { $0 + $1.content.utf8.count } / 4)
                let truncated = response.inputTokens.map { $0 < estimate / 2 } ?? false
                let plan = await self.planner?.review(response.text, requested: asksForPlan)
                guard !Task.isCancelled, self.generation == id else { return }
                self.replies.append(Reply(message: .init(role: .user, content: sent), possiblyTruncated: false,
                                          text: question))
                self.replies.append(Reply(message: .init(role: .assistant, content: response.text),
                                          possiblyTruncated: truncated, plan: plan))
                self.errorMessage = nil
            } catch {
                guard !Task.isCancelled, self.generation == id else { return }
                self.errorMessage = L10n.text("The model server could not answer. Check the connection and try again.")
            }
        }
        pending = task
        await task.value
    }
}
