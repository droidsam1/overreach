import Domain
import Foundation
import Testing
@testable import TrendsPresentation

@Suite("Cycle calendar")
@MainActor
struct CycleCalendarModelTests {
    private func model(
        _ logs: [CycleDayLog], profile: AthleteProfile = cycleProfile(), health: (any CycleSource)? = nil
    ) async -> CycleCalendarModel {
        let store = CycleLogStore(logs)
        let model = CycleCalendarModel(
            cycle: LoggedCycleSource(health: health, logs: store), logs: store,
            profiles: CycleProfileStore(stored: profile), calendar: cycleCalendar,
            locale: Locale(identifier: "en_US"), now: { cycleToday.startDate(in: cycleCalendar) }
        )
        await model.load()
        return model
    }

    private func screen(_ model: CycleCalendarModel) throws -> CycleCalendarModel.Screen {
        guard case .ready(let screen) = model.state else { throw CycleTestFailure() }
        return screen
    }

    /// Today is 21 November 2026; lengths 28, 30 and 29, the latest period on 17 November.
    private let threeCycles = [periodStart(91), periodStart(63), periodStart(33), periodStart(4)]

    @Test func marksLoggedDaysAndOtherEntries() async throws {
        let spotting = CycleDayLog(day: cycleDay(2), flow: .spotting)
        let screen = try screen(await model(threeCycles + [spotting]))
        #expect(screen.days.filter(\.isPeriod).map(\.id) == [cycleDay(4)])
        #expect(screen.days.filter(\.hasEntry).map(\.id) == [cycleDay(2)])
        #expect(screen.days.first { $0.id == cycleDay(2) }?.accessibilityLabel.hasSuffix("Spotting") == true)
        #expect(screen.leadingBlanks == 6)
        #expect(screen.days.count == 30)
    }

    @Test func answersGivenElsewhereLeaveNoMark() async throws {
        let option = CycleDayLog(day: cycleDay(2), sessionOption: .rest)
        #expect(try screen(await model([option])).days.allSatisfy { !$0.hasEntry })
    }

    @Test func thePredictedRangeIsShownAheadAndBoundsTheMonths() async throws {
        let model = await model(threeCycles)
        #expect(try screen(model).canShowNextMonth)
        model.showNextMonth()
        let next = try screen(model)
        let predicted = next.days.filter(\.isPredicted)
        #expect(!predicted.isEmpty && predicted.allSatisfy(\.isFuture))
        #expect(next.prediction != nil)
        #expect(!next.canShowNextMonth)
    }

    @Test func noPredictionOutsideANaturalCycle() async throws {
        let screen = try screen(await model(threeCycles, profile: cycleProfile(.hormonalContraception)))
        #expect(screen.prediction == nil && screen.days.allSatisfy { !$0.isPredicted })
        #expect(!screen.canShowNextMonth)
    }

    @Test func aFailedHealthReadPredictsNothing() async throws {
        let screen = try screen(await model(threeCycles, health: BrokenHealth()))
        #expect(screen.prediction == nil && screen.notice != nil)
    }

    @Test func onlyDaysUpToTodayCanBeLogged() async throws {
        let model = await model([])
        #expect(model.logModel(for: cycleDay(0))?.day == cycleToday)
        #expect(model.logModel(for: cycleDay(-1)) == nil)
    }

    @Test func previousMonthsAreReachable() async throws {
        let model = await model(threeCycles)
        model.showPreviousMonth()
        #expect(try screen(model).days.filter(\.isPeriod).map(\.id) == [cycleDay(33)])
    }

    @Test func trackingOffShowsNothing() async {
        #expect(await model(threeCycles, profile: cycleProfile(.off)).state == .trackingOff)
    }
}
