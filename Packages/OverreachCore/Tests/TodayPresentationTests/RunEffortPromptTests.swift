import Domain
import Fixtures
import Foundation
import PresentationKit
import Testing
@testable import TodayPresentation

@MainActor
struct RunEffortPromptTests {
    private let calendar = Calendar(identifier: .gregorian)
    private let now = Date(timeIntervalSince1970: 1_800_000_000)

    private func run(hoursAgo: Double = 3, source: DataSourceKind = .garmin) -> RunActivity {
        RunActivity(id: source.rawValue, source: source, startedAt: now.addingTimeInterval(-hoursAgo * 3_600),
                    durationSeconds: 1_800, distanceMeters: 5_000)
    }

    private func next(_ runs: [RunActivity], reports: [RunEffortReport] = []) -> RunEffortPrompt? {
        RunEffortPrompt.next(runs: runs, reports: reports, now: now, calendar: calendar, format: Format())
    }

    @Test func onlyCompletedRecentRunsAreEligible() {
        #expect(next([run()]) != nil)
        #expect(next([run(hoursAgo: 0.1)]) == nil)
        #expect(next([run(hoursAgo: -1)]) == nil)
        #expect(next([run(hoursAgo: 72)]) == nil)
    }

    @Test func anAnswerOrSkipFollowsTheRunAcrossSources() {
        let copy = run(source: .appleHealth)
        #expect(next([run(), copy], reports: [RunEffortReport(copy, sessionRPE: 8)]) == nil)
        #expect(next([run()], reports: [RunEffortReport(copy, skipped: true)]) == nil)
        #expect(next([run()], reports: [RunEffortReport(copy)]) != nil)
    }

    @Test func missingDistanceStillAllowsAnEffortAnswer() {
        let missing = RunActivity(id: "missing", source: .appleHealth, startedAt: run().startedAt,
                                  durationSeconds: 1_800, distanceMeters: 0)
        #expect(next([missing]) != nil)
        #expect(next([missing])?.summary.contains("0 km") == false)
    }

    @Test func oneAnswerDoesNotSuppressTwoDistinctOverlappingRuns() {
        let original = run()
        let second = RunActivity(id: "second", source: .garmin,
                                 startedAt: original.startedAt.addingTimeInterval(60),
                                 durationSeconds: 1_800, distanceMeters: 5_000)
        let answer = RunEffortReport(run(source: .appleHealth), sessionRPE: 7)
        #expect(next([original, second], reports: [answer])?.report.activityID == "second")
    }

    @Test func painHasPriorityOverEffortAndEffortOverCheckIn() {
        var facts = TodayPrompt.Facts()
        facts.runPain = true
        facts.runEffort = true
        facts.checkIn = true
        #expect(TodayPrompt.next(facts) == .runPain)
        facts.runPain = false
        #expect(TodayPrompt.next(facts) == .runEffort)
    }

    @Test func retrySubmitsTheOriginalRatingAndComparisonDetails() {
        let pending = RunEffortAnswer(
            rating: 7, protocolName: "Park loop", conditionsComparable: true, progressionComparable: false
        )
        var submitted: RunEffortAnswer?

        pending.submit {
            submitted = RunEffortAnswer(
                rating: $0, protocolName: $1, conditionsComparable: $2, progressionComparable: $3
            )
        }

        #expect(submitted == pending)
    }

    @Test func savesWithoutARunningGoalAndRoundTripsInBackup() async throws {
        let store = TestStore()
        let model = TodayModel(sources: [EffortRunSource(run: run())], profiles: store, calendar: calendar)
        await model.load(now: now)
        let prompt = try #require(model.runEffortPrompt)
        #expect(model.pendingPrompt == .runEffort)
        #expect(model.visibleBlocks.count <= 4)
        #expect(await model.saveRunEffort(prompt, rpe: 9, now: now))
        #expect(model.runEffortPrompt == nil)
        let profile = await store.profile()
        #expect(profile.goal == nil)
        let restored = try BackupCodec.decode(BackupCodec.encode(BackupDocument(createdAt: now, profile: profile)))
        #expect(restored.profile.runEffortReports.first?.validRPE == 9)
        #expect(restored.profile.runEffortReports.first?.matches(run()) == true)
    }

    @Test func failedSaveKeepsThePromptAndSkipSurvivesReload() async throws {
        let store = TestStore()
        let model = TodayModel(sources: [EffortRunSource(run: run())], profiles: store, calendar: calendar)
        await model.load(now: now)
        let prompt = try #require(model.runEffortPrompt)
        await store.setFailing(true)
        #expect(!(await model.saveRunEffort(prompt, rpe: 7, now: now)))
        #expect(model.runEffortPrompt == prompt)
        await store.setFailing(false)
        #expect(!(await model.saveRunEffort(prompt, rpe: 11, now: now)))
        #expect(await model.saveRunEffort(prompt, rpe: nil, now: now))
        await model.load(now: now)
        #expect(model.runEffortPrompt == nil)
        let profile = await store.profile()
        #expect(profile.runEffortReports.first?.skipped == true)
        #expect(profile.runEffortReports.first?.validRPE == nil)
    }
}

private struct EffortRunSource: MetricsSource {
    let run: RunActivity
    var kind: DataSourceKind { run.source }
    func isAvailable() async -> Bool { true }
    func requestAccess() async throws {}
    func dailyMetrics(in range: ClosedRange<CalendarDay>) async throws -> [DailyMetrics] { [] }
    func runs(from start: Date, to end: Date) async throws -> [RunActivity] { [run] }
}
