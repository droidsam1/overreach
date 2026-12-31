import Domain
import Fixtures
import Foundation
import PresentationKit
import Testing
import TodayPresentation

private struct CycleTestFailure: Error {}

private actor LogStore: CycleLogRepository {
    private(set) var stored: [CalendarDay: CycleDayLog]
    private var failsWrites = false
    private var failsReads = false

    init(_ logs: [CycleDayLog]) {
        stored = Dictionary(logs.map { ($0.day, $0) }, uniquingKeysWith: { _, last in last })
    }

    func failWrites() { failsWrites = true }
    func failReads() { failsReads = true }

    func cycleLogs(in range: ClosedRange<CalendarDay>) async throws -> [CycleDayLog] {
        if failsReads { throw CycleTestFailure() }
        return stored.values.filter { range.contains($0.day) }.sorted { $0.day < $1.day }
    }

    func save(_ log: CycleDayLog) async throws {
        if failsWrites { throw CycleTestFailure() }
        stored[log.day] = log
    }

    func deleteCycleLog(on day: CalendarDay) async throws { stored[day] = nil }
    func deleteAllCycleLogs() async throws { stored = [:] }
}

/// The urgent referral, symptom options and flow question on Today (S8, S9).
@MainActor
@Suite("Today with the cycle log")
struct TodayCycleSymptomTests {
    private let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC") ?? .gmt
        return calendar
    }()
    private let now = Date(timeIntervalSince1970: 1_795_000_000)
    private var today: CalendarDay { CalendarDay(now, calendar: calendar) }
    private var yesterday: CalendarDay { today.adding(days: -1, calendar: calendar) }
    private let squat = Exercise(name: "Back Squat", primaryMuscles: [.quadriceps], equipment: .barbell)

    private func load(
        _ logs: [CycleDayLog], mode: CycleTrackingMode = .naturalCycle, planned: Bool = false
    ) async throws -> (TodayModel, LogStore) {
        let routine = Routine(name: "Lower", exerciseIDs: [squat.id])
        let store = TestStore(exercises: [squat], routines: planned ? [routine] : [])
        var profile = AthleteProfile(sex: .female, cycleTracking: mode)
        if planned {
            var goal = TrainingGoal(kind: .hybrid)
            goal.setStrengthSchedule([PlannedStrength(day: today, routineID: routine.id)])
            profile.goal = goal
        }
        try await store.save(profile)
        let logStore = LogStore(logs)
        let model = TodayModel(
            sources: [], profiles: store, workouts: store, exercises: store, routines: store,
            cycle: LoggedCycleSource(health: nil, logs: logStore), cycleLogs: logStore,
            calendar: calendar, format: Format(locale: Locale(identifier: "en_US"))
        )
        await model.load(now: now)
        return (model, logStore)
    }

    struct UrgentCase: Sendable {
        var mode = CycleTrackingMode.naturalCycle
        var signs: Set<BleedingSign> = []
        var flow: LoggedFlow?
    }

    @Test(arguments: [
        UrgentCase(signs: [.soakingHourly]),
        UrgentCase(signs: [.faintOrDizzy], flow: .heavy),
        UrgentCase(mode: .pregnancy, flow: .spotting),
        UrgentCase(mode: .pregnancy, flow: .light),
        UrgentCase(mode: .pregnancy, signs: [.stopsActivities])
    ])
    func anUrgentReferralHidesEveryTrainingSuggestion(_ urgent: UrgentCase) async throws {
        let (mode, signs, flow) = (urgent.mode, urgent.signs, urgent.flow)
        let log = CycleDayLog(day: today, flow: flow, bleedingSigns: signs)
        let (model, _) = try await load([log], mode: mode, planned: true)
        #expect(!model.showsTrainingGuidance)
        #expect(model.heroTitle == "Seek care now")
        #expect(model.nextAction == .rest)
        #expect(model.optionCards.isEmpty)
        #expect(model.pendingPrompt == nil || model.visibleBlocks == [.hero, .linkRow])
        #expect(!model.visibleBlocks.contains(.scheduledPlan))
    }

    @Test func loggingRestUnderAReferralShowsNoPlanForTomorrow() async throws {
        let log = CycleDayLog(day: today, bleedingSigns: [.soakingHourly])
        let routine = Routine(name: "Lower", exerciseIDs: [squat.id])
        let store = TestStore(exercises: [squat], routines: [routine])
        var goal = TrainingGoal(kind: .hybrid)
        goal.setStrengthSchedule([
            PlannedStrength(day: today.adding(days: 1, calendar: calendar), routineID: routine.id)
        ])
        var profile = AthleteProfile(sex: .female, cycleTracking: .naturalCycle, goal: goal)
        profile.restDays = [today]
        try await store.save(profile)
        let logs = LogStore([log])
        let model = TodayModel(
            sources: [], profiles: store, workouts: store, exercises: store, routines: store,
            cycle: LoggedCycleSource(health: nil, logs: logs), cycleLogs: logs, calendar: calendar
        )
        await model.load(now: now)
        #expect(model.nextAction == .restLogged)
        #expect(model.doneToday?.tomorrow.isEmpty == true)
        #expect(model.heroReason.contains("soaking"))
    }

    @Test func aFailedLogReadIsSaid() async throws {
        let (model, logs) = try await load([])
        await logs.failReads()
        await model.load(now: now)
        #expect(model.trainingReadNote == "Could not load your cycle log.")
    }

    @Test func trackingOffReadsNothing() async throws {
        let log = CycleDayLog(day: today, symptoms: CycleSymptoms(cramps: 3), bleedingSigns: [.soakingHourly])
        let (model, _) = try await load([log], mode: .off, planned: true)
        #expect(model.showsTrainingGuidance)
        #expect(model.readiness.reasons.allSatisfy { $0 != .cycleCramps })
        #expect(model.cycleWeekLine == nil)
        #expect(model.pendingPrompt != .periodFlow)
    }

    @Test func crampsOfferTrainingByEffortAndTheChoiceIsStored() async throws {
        let log = CycleDayLog(day: today, symptoms: CycleSymptoms(cramps: 2), note: "keep me")
        let (model, logs) = try await load([log], planned: true)
        #expect(model.readiness.level == .amber)
        #expect(model.cycleOptions == [.byEffort, .keep, .fewerSets, .rest])
        #expect(model.nextAction.title == "Train by effort")
        #expect(model.heroReason.contains("cramps"))

        await model.chooseCycleOption(.rest)
        #expect(model.nextAction == .rest)
        let stored = await logs.stored[today]
        #expect(stored?.sessionOption == .rest)
        #expect(stored?.note == "keep me")

        await model.chooseCycleOption(.keep)
        #expect(model.nextAction.title == "Start Lower")
    }

    @Test func aFailedSaveKeepsTheAdvice() async throws {
        let (model, logs) = try await load(
            [CycleDayLog(day: today, symptoms: CycleSymptoms(headache: 2))], planned: true
        )
        await logs.failWrites()
        await model.chooseCycleOption(.rest)
        #expect(model.choiceSaveError != nil)
        #expect(model.cycleOption == nil)
    }

    @Test func theFlowQuestionFollowsYesterdaysBleedingAndSavesWithOneTap() async throws {
        let (model, logs) = try await load([CycleDayLog(day: yesterday, flow: .medium, isPeriodStart: true)])
        #expect(model.pendingPrompt == .periodFlow)
        await model.answerPeriodFlow(.light, now: now)
        #expect(await logs.stored[today]?.flow == .light)
        #expect(model.pendingPrompt != .periodFlow)
        #expect(model.cycleWeekLine == "Period day 2")
    }

    @Test func noFlowQuestionOnAnOrdinaryDay() async throws {
        let (model, _) = try await load([])
        #expect(model.pendingPrompt != .periodFlow)
        #expect(model.cycleWeekLine == nil)
    }
}
