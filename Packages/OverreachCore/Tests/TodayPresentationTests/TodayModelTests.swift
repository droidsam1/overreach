import Domain
import Foundation
import Testing
@testable import TodayPresentation

private struct StubSource: MetricsSource {
    let kind: DataSourceKind
    var available = true
    var shouldFail = false
    var accessFails = false
    var configure: @Sendable (inout DailyMetrics) -> Void = { _ in }

    func isAvailable() async -> Bool { available }

    func requestAccess() async throws {
        if accessFails { throw MissingEntitlement() }
    }

    func dailyMetrics(in range: ClosedRange<CalendarDay>) async throws -> [DailyMetrics] {
        if accessFails { throw MissingEntitlement() }
        if shouldFail { throw URLError(.notConnectedToInternet) }
        var metrics = DailyMetrics(day: range.upperBound, sources: [kind])
        configure(&metrics)
        return [metrics]
    }

    func runs(from start: Date, to end: Date) async throws -> [RunActivity] { [] }
}

private struct MissingEntitlement: LocalizedError {
    var errorDescription: String? { "Missing com.apple.developer.healthkit entitlement." }
}

@MainActor
@Suite("TodayModel")
struct TodayModelTests {
    @Test func mergesSourcesInPriorityOrder() async {
        let garmin = StubSource(kind: .garmin) { $0.hrvRMSSDMs = 37; $0.restingHeartRate = 52 }
        let health = StubSource(kind: .appleHealth) { $0.restingHeartRate = 55; $0.sleepSeconds = 7 * 3600 }
        let model = TodayModel(sources: [garmin, health])

        await model.load()

        #expect(model.metrics?.hrvNightlyAverageMs == 37)
        #expect(model.metrics?.restingHeartRate == 52)
        #expect(model.metrics?.sleepSeconds == 25_200.0)  // 7 h
        #expect(model.failedSources.isEmpty)
        #expect(model.nextAction == .train)
        #expect(model.primaryActionTitle() == "Open Train")
    }

    @Test func aFailingSourceDoesNotHideTheOthers() async {
        let garmin = StubSource(kind: .garmin, shouldFail: true)
        let health = StubSource(kind: .appleHealth) { $0.restingHeartRate = 55 }
        let model = TodayModel(sources: [garmin, health])

        await model.load()

        #expect(model.metrics?.restingHeartRate == 55)
        #expect(model.failedSources == [.garmin])
    }

    @Test func aFailingSourceSaysWhy() async {
        let model = TodayModel(sources: [StubSource(kind: .appleHealth, shouldFail: true)])

        await model.load()

        #expect(model.nextAction == .retry)
        #expect(model.showsSourceWarning)
        #expect(model.sourceWarningDetail == "Apple Health: \(URLError(.notConnectedToInternet).localizedDescription)")
    }

    @Test func missingHealthEntitlementMapsToActionableMessageAndDismissalStaysQuiet() async {
        var savedSignature: String?
        let model = TodayModel(
            sources: [StubSource(kind: .appleHealth, accessFails: true)],
            saveDismissedSourceWarningSignature: { savedSignature = $0 }
        )

        await model.load()

        #expect(
            model.sourceWarningMessage == "Apple Health is not connected on this install. Open Settings to connect it."
        )
        #expect(model.sourceWarningDetail?.contains("com.apple.developer.healthkit") == true)
        #expect(model.showsSourceWarning)
        model.dismissSourceWarning()
        #expect(savedSignature?.contains("com.apple.developer.healthkit") == true)
        #expect(!model.showsSourceWarning)
    }

    @Test func dismissedSourceWarningReturnsWhenFailureChanges() async {
        var savedSignature: String?
        let failed = StubSource(kind: .appleHealth, shouldFail: true)
        let model = TodayModel(
            sources: [failed], saveDismissedSourceWarningSignature: { savedSignature = $0 }
        )
        await model.load()
        model.dismissSourceWarning()
        #expect(!model.showsSourceWarning)
        #expect(savedSignature != nil)

        let recovered = TodayModel(
            sources: [StubSource(kind: .appleHealth)], dismissedSourceWarningSignature: savedSignature
        )
        await recovered.load()
        #expect(!recovered.showsSourceWarning)

        let changed = TodayModel(
            sources: [StubSource(kind: .appleHealth, accessFails: true)],
            dismissedSourceWarningSignature: savedSignature
        )
        await changed.load()
        #expect(changed.showsSourceWarning)
        #expect(
            changed.sourceWarningMessage
                == "Apple Health is not connected on this install. Open Settings to connect it."
        )
    }

    @Test func aPermissionRequestThatCannotBeMadeIsShown() async {
        let model = TodayModel(sources: [StubSource(kind: .appleHealth, accessFails: true)])

        await model.connectHealth()

        #expect(model.accessError?.contains("Missing com.apple.developer.healthkit entitlement.") == true)
        #expect(model.accessError?.hasPrefix("Apple Health") == true)
    }

    @Test func aSuccessfulPermissionRequestShowsNoError() async {
        let model = TodayModel(sources: [StubSource(kind: .appleHealth)])

        await model.connectHealth()

        #expect(model.accessError == nil)
    }

    @Test func noAvailableSourcesMeansNoMetrics() async {
        let model = TodayModel(sources: [StubSource(kind: .garmin, available: false)])

        await model.load()

        #expect(model.nextAction == .connectHealth)
        #expect(model.primaryActionTitle() == "Connect Apple Health")
        #expect(!model.heroReason.isEmpty)
        #expect(model.showsReadinessCard)
        #expect(model.metrics == nil)
        #expect(model.readiness.level == .unknown)
    }

    @Test func workoutContinuationTakesPrecedenceWhileLoadingAndWithMissingData() async {
        let model = TodayModel(sources: [])
        let workout = TodayModel.WorkoutContinuation.resume("Strength A")

        #expect(model.nextAction(continuing: workout) == .continueWorkout(workout))

        await model.load()

        #expect(model.nextAction == .connectHealth)
        #expect(model.nextAction(continuing: .reviewDraft) == .continueWorkout(.reviewDraft))
    }

    @Test func everyPrimaryActionHasAnOutcomeTitleExceptLoading() {
        let routine = Routine(name: "Legs A")
        let cases: [(TodayModel.NextAction, String?)] = [
            (.loading, nil),
            (.continueWorkout(.resume("Legs A")), "Resume workout"),
            (.continueWorkout(.reviewDraft), "Review saved workout"),
            (.startStrength(routine), "Start Legs A"),
            (.runEasy(minutes: 30), "Run 30 min easy"),
            (.runEasy(minutes: nil), "Run easy"),
            (.reviewRun, "Review today's run"),
            (.rest, "Rest today"),
            (.checkIn, "Check in"),
            (.deload, DeloadProposalText.start(steadier: false)),
            (.retry, "Try again"),
            (.connectHealth, "Connect Apple Health"),
            (.connectGarmin, "Connect your Garmin"),
            (.train, "Open Train"),
        ]
        for (action, title) in cases {
            #expect(action.title == title)
        }
    }

    @Test func readinessIsReadyToDisplay() {
        let model = TodayModel(sources: [])

        #expect(model.readinessLevel == .unknown)
        #expect(model.readinessTitle == "Unknown")
        #expect(model.nextAction == .loading)
    }
}
