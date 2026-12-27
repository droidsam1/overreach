import AssistantPresentation
import Domain
import Fixtures
import Foundation
import PresentationKit
import Testing

private actor PlanStore: ModelServerStore {
    func load() -> ModelServerConfiguration? { .init(address: "https://example.test", model: "local") }
    func save(_: ModelServerConfiguration) {}
    func remove() {}
}

private actor PlanClient: LLMProvider {
    nonisolated let kind = LLMProviderKind.openAICompatible
    let text: String
    var requests: [LLMRequest] = []

    init(_ text: String) { self.text = text }
    func complete(_ request: LLMRequest) async throws -> LLMResponse {
        requests.append(request)
        return .init(text: text, inputTokens: nil)
    }
}

@MainActor
@Suite("Plans from a chat reply")
struct ChatPlanTests {
    private let squat = Exercise(name: "Squat (Barbell)", primaryMuscles: [.quadriceps], equipment: .barbell)
    private let valid = """
        ```json
        {"format":"overreach.plan","version":1,
         "routines":[{"id":"a","name":"Full A","exercises":["Squat (Barbell)"]}]}
        ```
        """

    private func makePlanner() -> (ChatPlanner, TestStore) {
        let store = TestStore(exercises: [squat])
        let importer = PlanImportModel(
            exercises: store, routines: store, progression: store, profiles: store,
            format: Format(locale: Locale(identifier: "en_US"))
        )
        return (ChatPlanner(importer: importer, workouts: store), store)
    }

    @Test func proseWithoutARequestIsNotAPlan() async {
        let (planner, _) = makePlanner()
        #expect(await planner.review("Train easy today.", requested: false) == nil)
    }

    @Test func proseWithBracesIsNotABrokenPlan() async {
        let (planner, _) = makePlanner()
        #expect(await planner.review("Use the {RPE} scale.", requested: false) == nil)
    }

    @Test func aRequestAnsweredWithProseComesWithACorrection() async throws {
        let (planner, _) = makePlanner()
        let plan = try #require(await planner.review("Train easy today.", requested: true))
        #expect(!plan.canImport)
        #expect(plan.correction != nil)
    }

    @Test func invalidAndPartlyValidPlansAreRejected() async throws {
        let (planner, store) = makePlanner()
        let truncated = String(valid.prefix(60))
        let partial = valid.replacingOccurrences(of: "[\"Squat (Barbell)\"]", with: "[\"Squat (Barbell)\",\"Nope\"]")
        for reply in [truncated, partial] {
            let plan = try #require(await planner.review(reply, requested: false))
            #expect(!plan.canImport)
            #expect(!plan.issues.isEmpty)
            #expect(plan.correction != nil)
            await planner.preview(reply)
            #expect(planner.importer.preview?.canImport == false)
            #expect(await planner.importer.confirm() == false)
        }
        #expect(try await store.allRoutines().isEmpty)
    }

    @Test func warningsAppearAndNothingIsSavedWithoutConfirmation() async throws {
        let (planner, store) = makePlanner()
        let reply = """
            {"format":"overreach.plan","version":2,
             "goal":{"kind":"hybrid","running":{"distanceMeters":5000,"aimsForPainFree":true}},
             "runs":[{"id":"r1","day":"2099-01-05","purpose":"easy","distanceMeters":5000}],
             "extra":1}
            """
        let plan = try #require(await planner.review(reply, requested: true))
        #expect(plan.canImport, "\(plan.issues)")
        #expect(plan.warnings.contains { $0.hasPrefix("Continuous running was not checked") })
        #expect(plan.warnings.contains { $0.contains("extra") })
        #expect(plan.warnings.last == HealthAdviceText.disclaimer)

        await planner.preview(reply)
        let preview = try #require(planner.importer.preview)
        #expect(preview.warnings.contains { $0.hasPrefix("Continuous running was not checked") })
        #expect(preview.correction != nil)
        #expect(try await store.profile().goal == nil)
        #expect(await planner.importer.confirm())
        #expect(try await store.profile().goal?.scheduledRuns.count == 1)
    }

    @Test func aPlanRequestSendsTheFormatAndChecksTheReply() async throws {
        let (planner, store) = makePlanner()
        let client = PlanClient(valid)
        let chat = TrainingChatModel(store: PlanStore(), planner: planner) { _, _ in client }
        let context = ChatContext(report: "report", analysis: "analysis")
        await chat.prepare(context)
        chat.approve(context)
        await chat.send("Plan my week", context: context, asksForPlan: true)

        #expect(await client.requests.first?.messages.last?.content.contains("overreach.plan") == true)
        #expect(chat.replies.first?.text == "Plan my week")
        #expect(chat.replies.last?.plan?.canImport == true)
        #expect(try await store.allRoutines().isEmpty)

        // The clinician referral leaves no context, so there is no reply and no plan to import.
        await chat.prepare(nil)
        await chat.send("Plan my week", context: nil, asksForPlan: true)
        #expect(chat.replies.isEmpty)
    }
}
