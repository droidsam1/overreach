import Domain
import Fixtures
import Foundation
import PlanPresentation
import Testing

private struct RunsSource: MetricsSource {
    let runs: [RunActivity]
    var kind: DataSourceKind { .garmin }
    func isAvailable() async -> Bool { true }
    func dailyMetrics(in range: ClosedRange<CalendarDay>) async throws -> [DailyMetrics] { [] }
    func runs(from start: Date, to end: Date) async throws -> [RunActivity] {
        runs.filter { (start...end).contains($0.startedAt) }
    }
}

@MainActor
@Suite("12-minute time trial in Plan")
struct TimeTrialTests {
    private let now = Date(timeIntervalSince1970: 1_790_000_000)
    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC") ?? .current
        return calendar
    }

    private func run(id: String, daysAgo: Int, meters: Double = 3_000, seconds: Double = 720,
                     kind: RunActivity.Kind? = nil) -> RunActivity {
        RunActivity(id: id, source: .garmin, startedAt: now.addingTimeInterval(-Double(daysAgo) * 86_400),
                    durationSeconds: seconds, distanceMeters: meters, kind: kind)
    }

    private func model(
        runs: [RunActivity], targetSeconds: Int? = 1_500
    ) async throws -> (PlanModel, TestStore) {
        let running = RunningGoal(distanceMeters: 5_000, targetSeconds: targetSeconds)
        let goal = TrainingGoal(kind: .hybrid, running: running)
        let store = TestStore()
        try await store.save(AthleteProfile(goal: goal))
        let fixedNow = now
        let model = PlanModel(profiles: store, workouts: store, exercises: store, progression: store,
                              clock: { fixedNow }, calendar: calendar, runSources: [RunsSource(runs: runs)])
        await model.load()
        return (model, store)
    }

    @Test func suggestsTheTestWithoutARaceOrTimeTrialAndListsTheRunsToMark() async throws {
        let (model, _) = try await model(runs: [
            run(id: "trial", daysAgo: 3), run(id: "long", daysAgo: 2, meters: 10_000, seconds: 3_300),
        ])
        let notice = try #require(model.runningIntensity)
        let offer = try #require(notice.timeTrialOffer)
        #expect(offer.guide.text.contains("12-minute time trial"))
        #expect(offer.guide.text.contains("flat ground"))
        #expect(offer.guide.text.contains("warm-up"))
        #expect(offer.guide.evidence == "coaching heuristic")
        #expect(offer.candidates.count == 1)
        #expect(!notice.canUnmarkTimeTrial)
        #expect(notice.targets.count == 3)
    }

    @Test func offersNothingToMarkWhenNoRecentRunFits() async throws {
        let (model, _) = try await model(runs: [run(id: "long", daysAgo: 2, meters: 10_000, seconds: 3_300)])
        let offer = try #require(model.runningIntensity?.timeTrialOffer)
        #expect(offer.candidates.isEmpty)
        #expect(!offer.noCandidatesText.isEmpty)
    }

    @Test func hidesTheSuggestionWhenARaceIsInTheWindow() async throws {
        let race = run(id: "race", daysAgo: 10, meters: 5_000, seconds: 1_500, kind: .race)
        let (model, _) = try await model(runs: [race])
        #expect(model.runningIntensity?.timeTrialOffer == nil)
    }

    @Test func hidesTheSuggestionForAGoalWithoutATargetTime() async throws {
        let (model, _) = try await model(runs: [run(id: "trial", daysAgo: 3)], targetSeconds: nil)
        #expect(model.runningIntensity?.timeTrialOffer == nil)
    }

    @Test func markingARunGivesPacesHidesTheSuggestionAndIsStored() async throws {
        let (model, store) = try await model(runs: [run(id: "trial", daysAgo: 3)])
        let candidate = try #require(model.runningIntensity?.timeTrialOffer?.candidates.first)
        await model.markTimeTrial(candidate)

        let notice = try #require(model.runningIntensity)
        #expect(notice.timeTrialOffer == nil)
        #expect(notice.canUnmarkTimeTrial)
        #expect(notice.basis.text.hasPrefix("From your time trial on"))
        #expect(notice.basis.evidence == "coaching heuristic")
        #expect(notice.targets.count == 4)
        #expect(try await store.profile().timeTrialRuns?.count == 1)

        await model.clearTimeTrials()
        #expect(model.runningIntensity?.timeTrialOffer != nil)
        #expect(try await store.profile().timeTrialRuns == nil)
    }

    @Test func aMarkedRunOlderThanTheWindowDoesNotHideTheSuggestion() async throws {
        let stale = run(id: "stale", daysAgo: 100)
        let goal = TrainingGoal(kind: .hybrid, running: RunningGoal(distanceMeters: 5_000, targetSeconds: 1_500))
        let store = TestStore()
        try await store.save(AthleteProfile(goal: goal))
        var profile = try await store.profile()
        profile.timeTrialRuns = [RunMark(stale)]
        try await store.save(profile)
        let fixedNow = now
        let model = PlanModel(profiles: store, workouts: store, exercises: store, progression: store,
                              clock: { fixedNow }, calendar: calendar, runSources: [RunsSource(runs: [stale])])
        await model.load()
        #expect(model.runningIntensity?.timeTrialOffer != nil)
    }
}
