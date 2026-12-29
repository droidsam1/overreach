import Domain
import Fixtures
import Foundation
import Testing
import TodayPresentation

private actor SlotStore: CheckInRepository {
    private var byDay: [CalendarDay: CheckIn]

    init(_ checkIns: [CheckIn] = []) {
        byDay = Dictionary(uniqueKeysWithValues: checkIns.map { ($0.day, $0) })
    }

    func checkIn(for day: CalendarDay) async throws -> CheckIn? { byDay[day] }
    func checkIns(in range: ClosedRange<CalendarDay>) async throws -> [CheckIn] {
        byDay.values.filter { range.contains($0.day) }.sorted { $0.day < $1.day }
    }
    func save(_ checkIn: CheckIn) async throws { byDay[checkIn.day] = checkIn }
}

private struct UnconnectedHealth: MetricsSource {
    let kind = DataSourceKind.appleHealth
    func isAvailable() async -> Bool { true }
    func dailyMetrics(in range: ClosedRange<CalendarDay>) async throws -> [DailyMetrics] { [] }
    func runs(from start: Date, to end: Date) async throws -> [RunActivity] { [] }
}

/// Last nights' HRV below the usual range, which the check-in asks about.
private struct LowHRV: MetricsSource {
    let kind = DataSourceKind.garmin
    func isAvailable() async -> Bool { true }
    func dailyMetrics(in range: ClosedRange<CalendarDay>) async throws -> [DailyMetrics] {
        (0...25).map { offset in
            var metrics = DailyMetrics(
                day: range.upperBound.adding(days: -offset, calendar: Calendar(identifier: .gregorian)),
                sources: [.garmin]
            )
            metrics.hrvRMSSDMs = offset < 4 ? 34 : 43
            return metrics
        }.filter { range.contains($0.day) }
    }
    func runs(from start: Date, to end: Date) async throws -> [RunActivity] { [] }
}

private struct SteadyHRV: MetricsSource {
    let kind = DataSourceKind.garmin
    func isAvailable() async -> Bool { true }
    func dailyMetrics(in range: ClosedRange<CalendarDay>) async throws -> [DailyMetrics] {
        (0...25).map { offset in
            var metrics = DailyMetrics(
                day: range.upperBound.adding(days: -offset, calendar: Calendar(identifier: .gregorian)),
                sources: [.garmin]
            )
            metrics.hrvRMSSDMs = 55
            return metrics
        }.filter { range.contains($0.day) }
    }
    func runs(from start: Date, to end: Date) async throws -> [RunActivity] { [] }
}

/// The check-in card holds Today's single prompt slot only while it has something to ask.
@MainActor
@Suite("Check-in prompt slot")
struct CheckInPromptSlotTests {
    private let now = Date(timeIntervalSince1970: 1_790_000_000)
    private let calendar = Calendar(identifier: .gregorian)
    private var today: CalendarDay { CalendarDay(now, calendar: calendar) }

    private func loadedModel(_ store: SlotStore) async -> TodayModel {
        let model = TodayModel(sources: [UnconnectedHealth()], checkIns: store, calendar: calendar)
        await model.load(now: now)
        return model
    }

    @Test func anUnansweredDayStillAsks() async {
        let model = await loadedModel(SlotStore())

        #expect(model.pendingPrompt == .checkIn || model.nextAction == .checkIn)
    }

    @Test func anAnsweredDayLeavesTheSlotToTheNextPrompt() async {
        let model = await loadedModel(SlotStore([CheckIn(day: today, energy: 4)]))

        #expect(model.pendingPrompt != .checkIn)
        #expect(model.pendingPrompt == .connectHealth || model.nextAction == .connectHealth)
    }

    @Test(arguments: [nil, CheckIn.DeviationCause.heat])
    func anUnansweredDeviationCauseKeepsAsking(cause: CheckIn.DeviationCause?) async {
        let checkIn = CheckIn(
            day: today, energy: 4, context: CheckIn.Context(question: .stress, answer: .no), deviationCause: cause
        )
        let model = TodayModel(sources: [LowHRV()], checkIns: SlotStore([checkIn]), calendar: calendar)
        await model.load(now: now)

        #expect((model.pendingPrompt == .checkIn) == (cause == nil))
        #expect(model.checkInAsksOnlyDeviationCause == (cause == nil))
        let question = "Your HRV or resting HR is off your usual range. What may explain it?"
        #expect((model.checkInButtonTitle == question) == (cause == nil))
        #expect(model.makeCheckInModel(now: now)?.deviationQuestionTitle == question)
    }

    @Test func answeringTheCardLeavesTheSlotQuietUntilTheNextLoad() async throws {
        // Recovery readings and an unanswered cycle question put a profile question next in line.
        let profiles = TestStore()
        try await profiles.save(AthleteProfile())
        let model = TodayModel(sources: [SteadyHRV()], checkIns: SlotStore(), profiles: profiles, calendar: calendar)
        await model.load(now: now)
        #expect(model.pendingPrompt == .checkIn)

        await model.answerQuickCheckIn(4, now: now)
        #expect(model.pendingPrompt == nil)

        // The full sheet, opened from the card for details, keeps it quiet too.
        await model.reloadAfterCheckInSaved(now: now)
        #expect(model.pendingPrompt == nil)

        await model.load(now: now)
        #expect(model.pendingPrompt == .profileQuestion)
    }

    @Test func tappingTheSameEnergyAgainDoesNotHideTheCard() async {
        let withPending = TodayModel(
            sources: [LowHRV()], checkIns: SlotStore([CheckIn(
                day: today, energy: 4, context: CheckIn.Context(question: .stress, answer: .no)
            )]), calendar: calendar
        )
        await withPending.load(now: now)
        #expect(withPending.pendingPrompt == .checkIn)

        await withPending.answerQuickCheckIn(4, now: now)

        #expect(withPending.pendingPrompt == .checkIn)
    }

    @Test func aCheckInWithoutEnergyKeepsAsking() async {
        let model = await loadedModel(SlotStore([CheckIn(day: today, soreness: 1)]))

        #expect(model.pendingPrompt == .checkIn)
    }
}

@MainActor
@Suite("Check-in after the card leaves")
struct CheckInRouteTests {
    private let now = Date(timeIntervalSince1970: 1_790_000_000)
    private let calendar = Calendar(identifier: .gregorian)

    @Test func anAnsweredCheckInStaysEditable() async {
        let today = CalendarDay(now, calendar: calendar)
        let store = SlotStore([CheckIn(day: today, energy: 4, note: "Slept well")])
        let model = TodayModel(sources: [UnconnectedHealth()], checkIns: store, calendar: calendar)
        await model.load(now: now)

        #expect(model.checkInToolbarTitle == "Edit today's check-in")
        #expect(model.makeCheckInModel(now: now)?.note == "Slept well")
    }

    @Test func aCheckInOpenedElsewhereStartsFromTheStoredAnswers() async throws {
        let today = CalendarDay(now, calendar: calendar)
        let store = SlotStore([CheckIn(day: today, energy: 2, note: "Heavy legs")])

        let sheet = try await CheckInModel.today(checkIns: store, now: now, calendar: calendar)

        #expect(sheet.energy == 2)
        #expect(sheet.note == "Heavy legs")
        #expect(!sheet.canSave)
    }
}
