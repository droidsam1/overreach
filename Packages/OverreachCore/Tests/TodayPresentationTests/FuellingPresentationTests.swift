import AIExchange
import Analytics
import AssistantPresentation
import Domain
import Fixtures
import Foundation
import PresentationKit
import Testing
import TodayPresentation

@MainActor
struct FuellingPresentationTests {
    private let calendar = Calendar(identifier: .gregorian)
    private let day = CalendarDay(year: 2026, month: 12, day: 11)
    private var now: Date { day.startDate(in: calendar).addingTimeInterval(43_200) }

    @Test func cueHasReasonsDisclaimerAndNoNumericNutritionOrWeightAdvice() async throws {
        let (today, assistant) = try await models()
        let guidance = try #require(today.fuellingGuidance)
        #expect(!guidance.needsClinician)
        #expect(guidance.reasons.count >= 3)
        #expect(guidance.message == assistant.fuellingGuidance?.message)
        #expect(guidance.disclaimer == HealthAdviceText.disclaimer)
        #expect(today.heroCopy(continuing: .reviewDraft).reason == today.heroReason)
        #expect(guidance.evidence.contains("heuristics"))
        let text = ([guidance.message] + guidance.reasons).joined(separator: " ")
        #expect(!text.contains { $0.isNumber })
        #expect(!text.contains("calorie") && !text.contains("lose weight"))
        #expect(today.showsTrainingGuidance)
        #expect(today.links.contains(.why))
    }

    @Test func optOutAndMissingMassSuppressCueWithoutChangingTraining() async throws {
        let (shown, _) = try await models()
        let (hidden, hiddenAssistant) = try await models(disabled: true)
        let (missing, _) = try await models(massAvailable: false)
        #expect(shown.fuellingGuidance != nil)
        #expect(hidden.fuellingGuidance == nil && hiddenAssistant.fuellingGuidance == nil)
        #expect(missing.fuellingGuidance == nil)
        #expect(shown.nextAction == hidden.nextAction)
        #expect(shown.readiness == hidden.readiness)
    }

    @Test func normalStableMassDoesNotHideOtherSignalsAndIntentionalChangeHidesOnlyMass() async throws {
        let (normal, _) = try await models(stableMass: true, performance: true)
        #expect(normal.fuellingGuidance != nil)
        #expect(normal.fuellingGuidance?.reasons.contains("A sustained body-mass trend decline.") == false)
        let (intentional, _) = try await models(intentional: true)
        #expect(intentional.fuellingGuidance == nil)
        let (otherSignals, _) = try await models(intentional: true, performance: true)
        #expect(otherSignals.fuellingGuidance != nil)
    }

    @Test func referralOverridesOptOutAndNeverOffersTrainingOrAPlanRequest() async throws {
        let (today, assistant) = try await models(disabled: true, concern: true)
        #expect(today.fuellingGuidance?.needsClinician == true)
        #expect(today.whyHeading == nil)
        #expect(today.heroTitle == FuellingGuidance.clinicianMessage)
        #expect(today.primaryActionTitle() == nil)
        #expect(today.optionCards.isEmpty && today.movementNotes.isEmpty)
        #expect(today.visibleBlocks == [.hero, .linkRow])
        #expect(today.links == [.why])
        #expect(today.pendingRotationSummary == nil && today.runOffer == nil && !today.showsOtherOptions)
        #expect(today.signals.isEmpty && today.readinessLevel == .red)
        assistant.setRequest(.nextBlock)
        #expect(assistant.previewMessage?.contains("only a clinician referral") == true)
        #expect(assistant.previewMessage?.contains("Help me plan my next training block.") == false)
        #expect(FuellingGuidance.help.contains("morning erections"))
        #expect(FuellingGuidance.help.contains("low libido"))
    }

    @Test func cycleReferralsNeedConfirmedCoverageAndRespectExclusions() async throws {
        for exclusion in [false, true] {
            let (model, assistant) = try await models(cycleCoverage: true, excluded: exclusion)
            #expect((model.fuellingGuidance?.needsClinician == true) == !exclusion)
            #expect((assistant.fuellingGuidance?.needsClinician == true) == !exclusion)
        }
        let (unconfirmed, _) = try await models()
        #expect(unconfirmed.fuellingGuidance?.needsClinician == false)
    }

    @Test func failedCycleSourceDoesNotTurnMissingImportsIntoAReferral() async throws {
        let (today, assistant) = try await models(cycleCoverage: true, cycleFails: true)
        #expect(today.fuellingGuidance?.needsClinician != true)
        #expect(assistant.fuellingGuidance?.needsClinician != true)
    }

    @Test func bodyMassRequiresItsOwnExplicitSharingChoice() async throws {
        let (_, assistant) = try await models()
        for group in ContextMetricGroup.allCases { assistant.setMetric(group, included: true) }
        #expect(assistant.previewMessage?.contains("bodyMassKg") == false)
        assistant.setIncludesBodyMass(true)
        #expect(assistant.previewMessage?.contains("bodyMassKg") == true)
        assistant.setIncludesBodyMass(false)
        #expect(assistant.previewMessage?.contains("bodyMassKg") == false)
    }

    private func models(
        disabled: Bool = false, massAvailable: Bool = true, stableMass: Bool = false,
        intentional: Bool = false, performance: Bool = false, concern: Bool = false,
        cycleCoverage: Bool = false, excluded: Bool = false, cycleFails: Bool = false
    ) async throws -> (TodayModel, AskAIModel) {
        let source = FuellingSource(
            day: day, calendar: calendar, massAvailable: massAvailable, stableMass: stableMass, cycleFails: cycleFails)
        let bench = try #require(ExerciseCatalog.builtIn.first { $0.name == "Bench Press (Barbell)" })
        let sessions: [StrengthSession] =
            performance
            ? zip([49, 42, 35, 21, 14, 7], [99.0, 100, 101, 99.5, 100, 102]).map {
                let date = day.adding(days: -$0.0, calendar: calendar).startDate(in: calendar)
                return StrengthSession(
                    name: "Strength", startedAt: date, endedAt: date.addingTimeInterval(1_800),
                    entries: [ExerciseEntry(exerciseID: bench.id, sets: [WorkoutSet(weightKg: $0.1, reps: 5, rpe: 9)])]
                )
            } : []
        let store = TestStore(exercises: [bench], sessions: sessions)
        var profile = AthleteProfile(bodyMassKg: 80, cycleTracking: cycleCoverage ? .naturalCycle : .off)
        profile.bodyMassTrendEnabled = true
        profile.fuellingContext = .init()
        profile.fuellingContext?.cuesDisabled = disabled
        profile.fuellingContext?.needsClinician = concern
        profile.fuellingContext?.pregnancyOrBreastfeeding = excluded
        profile.fuellingContext?.cycleRecordsCompleteFrom = cycleCoverage ? day.adding(days: -100) : nil
        profile.intentionalWeightChangeUntil = intentional ? day.adding(days: 55) : nil
        try await store.save(profile)
        let today = TodayModel(
            sources: [source], checkIns: source, profiles: store, workouts: store, exercises: store,
            cycle: source, bodyMass: source, calendar: calendar
        )
        let now = now
        let assistant = AskAIModel(
            workouts: store, exercises: store, progression: store, profiles: store, routines: store,
            checkIns: source, sources: [source], cycle: source, bodyMass: source, clock: { now }, calendar: calendar
        )
        await today.load(now: now)
        await assistant.prepare()
        return (today, assistant)
    }
}

private struct FuellingSource: MetricsSource, BodyMassSource, CheckInRepository, CycleSource {
    let kind = DataSourceKind.garmin
    let day: CalendarDay
    let calendar: Calendar
    let massAvailable: Bool
    let stableMass: Bool
    let cycleFails: Bool
    enum Failure: Error { case cycle }
    func isAvailable() async -> Bool { true }
    func requestBodyMassAccess() async throws {}
    func bodyMassReadings(in range: ClosedRange<CalendarDay>) async throws -> [BodyMassReading] {
        guard massAvailable else { return [] }
        return [-27, -14, -13, 0].map {
            .init(day: day.adding(days: $0, calendar: calendar), kilograms: stableMass || $0 < -13 ? 80 : 78)
        }
    }
    func dailyMetrics(in range: ClosedRange<CalendarDay>) async throws -> [DailyMetrics] {
        (-140...0).compactMap { offset in
            let date = day.adding(days: offset, calendar: calendar)
            guard range.contains(date) else { return nil }
            var metrics = DailyMetrics(day: date, sources: [.garmin])
            metrics.hrvRMSSDMs = offset < -27 ? 100 : 20
            metrics.sleepSeconds = 28_800
            return metrics
        }
    }
    func runs(from start: Date, to end: Date) async throws -> [RunActivity] { [] }
    func checkIn(for day: CalendarDay) async throws -> CheckIn? { .init(day: day, energy: 2) }
    func checkIns(in range: ClosedRange<CalendarDay>) async throws -> [CheckIn] {
        (-27...0).map { CheckIn(day: day.adding(days: $0, calendar: calendar), energy: 2) }
            .filter { range.contains($0.day) }
    }
    func save(_ checkIn: CheckIn) async throws {}
    func menstrualEvents(in range: ClosedRange<CalendarDay>) async throws -> [MenstrualEvent] {
        if cycleFails { throw Failure.cycle }
        return []
    }
    func cycleSymptoms(in range: ClosedRange<CalendarDay>) async throws -> [CycleSymptoms] { [] }
}
