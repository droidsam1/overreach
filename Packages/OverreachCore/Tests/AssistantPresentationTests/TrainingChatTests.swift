import AssistantPresentation
import Domain
import Fixtures
import Foundation
import Testing

private actor ChatStore: ModelServerStore {
    var config: ModelServerConfiguration? = .init(address: "https://example.test:8443", model: "local")
    func load() -> ModelServerConfiguration? { config }
    func save(_ configuration: ModelServerConfiguration) { config = configuration }
    func remove() { config = nil }
}

private actor ChatClient: LLMProvider {
    nonisolated let kind = LLMProviderKind.openAICompatible
    var requests: [LLMRequest] = []
    var fails = false
    var waits = false

    func setFailure(_ value: Bool) { fails = value }
    func setWait(_ value: Bool) { waits = value }
    func complete(_ request: LLMRequest) async throws -> LLMResponse {
        requests.append(request)
        if waits { try await Task.sleep(nanoseconds: 60_000_000_000) }
        if fails { throw LLMError.transport }
        return .init(text: "Reply", inputTokens: 1)
    }
}

@MainActor
@Suite("Training chat consent")
struct TrainingChatTests {
    private let context = ChatContext(report: String(repeating: "selected ", count: 100), analysis: "analysis")

    @Test func consentSelectionAndServerChanges() async {
        let store = ChatStore()
        let client = ChatClient()
        let model = TrainingChatModel(store: store) { _, _ in client }
        await model.prepare(context)
        #expect(model.host == "https://example.test:8443")
        await model.send("Before consent", context: context)
        #expect(await client.requests.isEmpty)
        model.decline()
        await model.send("Declined", context: context)
        #expect(await client.requests.isEmpty)

        await model.prepare(context)
        model.approve(context)
        let changed = ChatContext(report: "withheld", analysis: "selected analysis")
        await model.send("Changed", context: changed)
        #expect(await client.requests.isEmpty)
        await model.prepare(changed)
        #expect(!model.isApproved)
        model.approve(changed)
        await store.save(.init(address: "https://example.test:9443", model: "local"))
        await model.send("Port changed", context: changed)
        #expect(!model.isApproved)
        #expect(model.host == "https://example.test:9443")
        #expect(await client.requests.isEmpty)
        model.approve(changed)
        await model.send("Question", context: changed)
        let requests = await client.requests
        #expect(requests.count == 1)
        #expect(requests.first?.messages.contains(.init(role: .user, content: "withheld\n\nselected analysis")) == true)
        let expected = [
            LLMMessage(role: .system, content: ChatContext.instructions),
            LLMMessage(role: .user, content: "withheld\n\nselected analysis"),
            LLMMessage(role: .user, content: "Question")
        ]
        #expect(requests.first?.messages == expected)
    }

    @Test func selectionChangesRequireConsentEvenWithoutNewData() async {
        let client = ChatClient()
        let model = TrainingChatModel(store: ChatStore()) { _, _ in client }
        await model.prepare(context)
        model.approve(context)
        let changed = ChatContext(report: context.report, analysis: context.analysis, includesBodyMass: true)
        await model.send("Question", context: changed)
        #expect(await client.requests.isEmpty)
        await model.prepare(changed)
        #expect(!model.isApproved)
    }

    @Test func failureTruncationAndHistory() async {
        let client = ChatClient()
        let model = TrainingChatModel(store: ChatStore()) { _, _ in client }
        await model.prepare(context)
        model.approve(context)
        await client.setFailure(true)
        await model.send("First", context: context)
        #expect(model.errorMessage != nil)
        #expect(model.replies.isEmpty)
        await client.setFailure(false)
        await model.send("First", context: context)
        #expect(model.replies.last?.possiblyTruncated == true)
        await model.send("Follow up", context: context)
        #expect(await client.requests.last?.messages.contains(.init(role: .assistant, content: "Reply")) == true)
    }

    @Test func cancellationDiscardsLateReplies() async {
        let client = ChatClient()
        await client.setWait(true)
        let model = TrainingChatModel(store: ChatStore()) { _, _ in client }
        await model.prepare(context)
        model.approve(context)
        let task = Task { await model.send("Question", context: context) }
        while await client.requests.isEmpty { await Task.yield() }
        model.cancel()
        await task.value
        #expect(!model.isSending)
        #expect(model.replies.isEmpty)
        #expect(model.errorMessage == nil)
    }

    @Test func clinicianReferralPreventsChatContext() async throws {
        let store = TestStore()
        var profile = AthleteProfile()
        profile.fuellingContext = .init()
        profile.fuellingContext?.needsClinician = true
        try await store.save(profile)
        let report = AskAIModel(workouts: store, exercises: store, progression: store, profiles: store, routines: store)
        await report.prepare()
        #expect(report.fuellingGuidance?.needsClinician == true)
        #expect(report.chatContext == nil)
        let client = ChatClient()
        let model = TrainingChatModel(store: ChatStore()) { _, _ in client }
        await model.prepare(report.chatContext)
        await model.send("Question", context: report.chatContext)
        #expect(await client.requests.isEmpty)
    }
}
