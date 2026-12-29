import Domain
import Fixtures
import Foundation
import Testing
@testable import TodayPresentation

/// A source that cannot be read must not hide the questions about runs another source did read (#1089).
@MainActor
struct RunPromptPartialReadTests {
    private let calendar = Calendar(identifier: .gregorian)
    private let now = Date(timeIntervalSince1970: 1_800_000_000)

    private func model(painFree: Bool) async throws -> TodayModel {
        let store = TestStore()
        let goal = TrainingGoal(kind: .hybrid,
                                running: RunningGoal(distanceMeters: 5_000, aimsForPainFree: painFree))
        try await store.save(AthleteProfile(goal: goal))
        let run = RunActivity(id: "run", source: .garmin, startedAt: now.addingTimeInterval(-10_800),
                              durationSeconds: 1_800, distanceMeters: 5_000)
        let model = TodayModel(
            sources: [PartialSource(kind: .garmin, items: [run]), PartialSource(kind: .appleHealth, items: nil)],
            profiles: store, calendar: calendar
        )
        await model.load(now: now)
        return model
    }

    @Test func effortIsAskedAboutARunThatWasRead() async throws {
        let model = try await model(painFree: false)
        #expect(model.trainingReadNote != nil)
        #expect(model.pendingPrompt == .runEffort)
    }

    @Test func painIsAskedAboutARunThatWasReadAndTheFailureFollows() async throws {
        let model = try await model(painFree: true)
        #expect(model.pendingPrompt == .runPain)
        let pain = try #require(model.runPainPrompt)
        #expect(pain.question == .severity)

        #expect(await model.saveRunPain(pain, during: 0, after: 0, settledByMorning: nil, now: now))
        #expect(model.pendingPrompt == .runEffort)
        let effort = try #require(model.runEffortPrompt)
        #expect(await model.saveRunEffort(effort, rpe: 5, now: now))
        #expect(model.pendingPrompt == .sourceFailure)
    }
}

private struct PartialSource: MetricsSource {
    let kind: DataSourceKind
    /// `nil` makes the run read fail.
    let items: [RunActivity]?
    func isAvailable() async -> Bool { true }
    func requestAccess() async throws {}
    func dailyMetrics(in range: ClosedRange<CalendarDay>) async throws -> [DailyMetrics] { [] }
    func runs(from start: Date, to end: Date) async throws -> [RunActivity] {
        guard let items else { throw CancellationError() }
        return items
    }
}
