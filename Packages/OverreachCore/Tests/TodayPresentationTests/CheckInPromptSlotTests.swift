import Domain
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
