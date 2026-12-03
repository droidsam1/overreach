import Domain
import Foundation
import PresentationKit
import Testing
@testable import TodayPresentation

private struct BudgetSource: MetricsSource {
    let kind = DataSourceKind.garmin
    func isAvailable() async -> Bool { true }
    func requestAccess() async {}
    func dailyMetrics(in range: ClosedRange<CalendarDay>) async throws -> [DailyMetrics] {
        range.upperBound.days(back: 28, through: range.upperBound).map { day in
            var metrics = DailyMetrics(day: day, sources: [.garmin])
            metrics.steps = 9_000
            metrics.sleepSeconds = 7 * 3_600
            return metrics
        }
    }
    func runs(from start: Date, to end: Date) async throws -> [RunActivity] { [] }
}

private extension CalendarDay {
    func days(back count: Int, through end: CalendarDay) -> [CalendarDay] {
        let calendar = Calendar(identifier: .iso8601)
        return (0...count).map { end.adding(days: -$0, calendar: calendar) }
    }
}

@MainActor
@Suite("Today: block budget")
struct TodayBlockBudgetTests {
    private let now = Date(timeIntervalSince1970: 1_790_000_000)
    private let calendar = Calendar(identifier: .iso8601)

    private func model(sources: [any MetricsSource]) -> TodayModel {
        TodayModel(sources: sources, calendar: calendar, format: Format(locale: Locale(identifier: "en_US")))
    }

    @Test func showsOnlyTheHeroWhileLoading() {
        let model = model(sources: [])
        #expect(model.visibleBlocks == [.hero])
        #expect(model.links.isEmpty)
    }

    @Test func neverExceedsTheBudget() async {
        for sources in [[], [BudgetSource()]] as [[any MetricsSource]] {
            let model = model(sources: sources)
            await model.load(now: now)
            #expect(model.visibleBlocks.count <= TodayModel.blockBudget)
            #expect(TodayModel.blockBudget == 4)
        }
    }

    @Test func linkRowKeepsWhyRecoveryAndHistoryInOrder() async {
        let model = model(sources: [BudgetSource()])
        await model.load(now: now)
        let links = model.links
        #expect(links.first == .why)
        #expect(links.last == .recovery)
        #expect(model.visibleBlocks.contains(.linkRow))
    }

    @Test func heroComesFirstAndPromptBeforeLinks() async {
        let model = model(sources: [BudgetSource()])
        await model.load(now: now)
        let blocks = model.visibleBlocks
        #expect(blocks.first == .hero)
        if let prompt = blocks.firstIndex(of: .pendingPrompt), let links = blocks.firstIndex(of: .linkRow) {
            #expect(prompt < links)
        }
    }
}

@MainActor
@Suite("Today: pain guidance within the block budget")
struct TodayPainBlockBudgetTests {
    private let now = Date(timeIntervalSince1970: 1_790_000_000)
    private let calendar = Calendar(identifier: .iso8601)

    private func model(_ pain: LocalizedPain?) async -> TodayModel {
        let today = CalendarDay(now, calendar: calendar)
        let checkIns = CheckInStore(pain.map { [CheckIn(day: today, localizedPain: $0)] } ?? [])
        let model = TodayModel(
            sources: [BudgetSource()], checkIns: checkIns, calendar: calendar,
            format: Format(locale: Locale(identifier: "en_US"))
        )
        await model.load(now: now)
        return model
    }

    private var urgent: LocalizedPain {
        var pain = LocalizedPain(zone: .lowerBack)
        pain.redFlagSet = [.saddleNumbnessOrBladderChange]
        return pain
    }

    private var caution: LocalizedPain {
        LocalizedPain(zone: .shoulder, extent: .focal, quality: .sharp, severityDuringActivity: 2,
                      settledOvernight: true, limitsMovement: false, worseThanYesterday: false)
    }

    private var calm: LocalizedPain { LocalizedPain(zone: .thigh, extent: .diffuse, quality: .dullAche) }

    @Test func guidanceAddsNoBlock() async {
        let without = await model(nil).visibleBlocks
        for pain in [urgent, caution, calm] {
            let blocks = await model(pain).visibleBlocks
            #expect(blocks == without)
            #expect(blocks.count <= TodayModel.blockBudget)
            #expect(blocks.first == .hero)
        }
    }

    @Test func theHeroReasonStatesTheGuidance() async throws {
        for pain in [urgent, caution, calm] {
            let model = await model(pain)
            let card = try #require(model.painGuidance)
            #expect(model.heroReason == (card.emphasis == .calm ? card.reason : card.body))
            #expect(!card.linkTitle.isEmpty)
        }
        #expect(await model(nil).painGuidance == nil)
    }

    @Test func urgentGuidanceIsTheReasonAndKeepsItsLink() async throws {
        let model = await model(urgent)
        let card = try #require(model.painGuidance)
        #expect(card.emphasis == .urgent)
        #expect(model.heroTitle == card.title)
        #expect(model.heroReason == card.body)
        #expect(card.linkTitle == "What to do about the pain")
    }

    @Test func sorenessLinksToTheSorenessGuidance() async throws {
        let card = try #require(await model(calm).painGuidance)
        #expect(card.linkTitle == "What to do about the soreness")
    }
}
