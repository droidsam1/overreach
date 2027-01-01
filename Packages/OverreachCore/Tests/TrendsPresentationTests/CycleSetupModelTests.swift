import Domain
import Foundation
import Testing
@testable import TrendsPresentation

@Suite("Cycle first use")
@MainActor
struct CycleSetupModelTests {
    private let profiles = SetupProfileStore(cycleProfile())

    private func screenModel(_ store: CycleLogStore) -> CycleModel {
        CycleModel(
            cycle: LoggedCycleSource(health: MissingHealth(), logs: store), logs: store, profiles: profiles,
            calendar: cycleCalendar, locale: Locale(identifier: "en_US"),
            now: { cycleToday.startDate(in: cycleCalendar) }
        )
    }

    private func showsFirstUse(_ model: CycleModel) async throws -> Bool {
        await model.load()
        guard case .ready(let screen) = model.state else { throw CycleTestFailure() }
        return screen.showsFirstUse
    }

    @Test func theLastPeriodStartEndsFirstUse() async throws {
        let store = CycleLogStore()
        let screen = screenModel(store)
        #expect(try await showsFirstUse(screen))
        let setup = screen.setupModel()
        await setup.load()
        setup.knowsLastPeriod = true
        setup.lastPeriodStart = cycleDay(4).startDate(in: cycleCalendar)

        #expect(await setup.save())

        #expect(await store.stored[cycleDay(4)] == CycleDayLog(day: cycleDay(4), isPeriodStart: true))
        #expect(try await showsFirstUse(screen) == false)
        #expect(screen.summary == "Cycle day 5")
    }

    @Test func nothingIsRecordedFromADefaultDate() async {
        let store = CycleLogStore()
        let setup = screenModel(store).setupModel()
        await setup.load()

        #expect(await setup.save())

        #expect(await store.stored.isEmpty)
    }

    @Test func symptomsAloneKeepFirstUse() async throws {
        let store = CycleLogStore([CycleDayLog(day: cycleToday, symptoms: CycleSymptoms(cramps: 1))])
        #expect(try await showsFirstUse(screenModel(store)))
    }

    @Test func noDateBeforeAPauseIsOffered() async throws {
        var paused = cycleProfile()
        paused.cyclePausedUntil = cycleDay(3)
        try await profiles.save(paused)
        let setup = screenModel(CycleLogStore()).setupModel()

        await setup.load()

        #expect(setup.dateRange.lowerBound == cycleDay(3).startDate(in: cycleCalendar))
        #expect(setup.dateNote != nil)
    }

    @Test func aStartDayKeepsItsAnswersAndCountsAsBleeding() async {
        let store = CycleLogStore([CycleDayLog(day: cycleToday, flow: .noFlow, note: "kept")])
        let setup = screenModel(store).setupModel()
        await setup.load()
        setup.knowsLastPeriod = true

        #expect(await setup.save())

        #expect(await store.stored[cycleToday]
            == CycleDayLog(day: cycleToday, flow: .unspecified, isPeriodStart: true, note: "kept"))
    }

    @Test func returningFromHormonalTrackingOffersOnlyCountedDates() async throws {
        try await profiles.save(AthleteProfile(cycleTracking: .hormonalContraception))
        let setup = screenModel(CycleLogStore()).setupModel()
        await setup.load()
        setup.mode = .naturalCycle
        #expect(setup.asksContraceptionStop)
        #expect(setup.dateRange.lowerBound == cycleToday.startDate(in: cycleCalendar))
        setup.knowsContraceptionStop = true
        setup.contraceptionStop = cycleToday.adding(days: -12, calendar: cycleCalendar).startDate(in: cycleCalendar)
        let first = cycleToday.adding(days: -4, calendar: cycleCalendar)
        #expect(setup.dateRange.lowerBound == first.startDate(in: cycleCalendar))
        setup.knowsContraceptionStop = false
        #expect(setup.dateRange.lowerBound == cycleToday.startDate(in: cycleCalendar))
    }

    @Test func aSavedStopKeepsItsWindowWhenSetupIsReopened() async throws {
        var profile = cycleProfile()
        let stop = cycleToday.adding(days: -12, calendar: cycleCalendar)
        profile.cyclePausedUntil = stop
        profile.contraceptionStopDay = stop
        try await profiles.save(profile)
        let setup = screenModel(CycleLogStore()).setupModel()
        await setup.load()
        let first = stop.adding(days: 8, calendar: cycleCalendar).startDate(in: cycleCalendar)
        #expect(setup.dateRange.lowerBound == first)
    }

    @Test func aStartTooCloseToAnExistingPeriodCannotBeSaved() async {
        let start = cycleDay(4)
        let store = CycleLogStore([CycleDayLog(day: start, flow: .medium, isPeriodStart: true)])
        let setup = screenModel(store).setupModel()
        await setup.load()
        setup.knowsLastPeriod = true
        setup.lastPeriodStart = cycleDay(2).startDate(in: cycleCalendar)
        #expect(!setup.canSave && setup.selectionNote != nil)
    }

    @Test func aHiddenPeriodSelectionDoesNotBlockSaving() async throws {
        try await profiles.save(AthleteProfile(cycleTracking: .hormonalContraception))
        let setup = screenModel(CycleLogStore()).setupModel()
        await setup.load()
        setup.mode = .naturalCycle
        setup.knowsLastPeriod = true
        setup.knowsContraceptionStop = true
        #expect(!setup.canOfferLastPeriod && setup.canSave)
        #expect(await setup.save())
    }

    @Test func aRecentStopHasNoPeriodStartToOffer() async throws {
        try await profiles.save(AthleteProfile(cycleTracking: .hormonalContraception))
        let setup = screenModel(CycleLogStore()).setupModel()
        await setup.load()
        setup.mode = .naturalCycle
        setup.knowsContraceptionStop = true
        #expect(!setup.canOfferLastPeriod)
    }

    @Test func anotherSituationSavesItAndNoDate() async throws {
        let store = CycleLogStore()
        let setup = screenModel(store).setupModel()
        await setup.load()
        setup.knowsLastPeriod = true
        setup.mode = .menopause
        setup.noPeriodForAYear = true
        #expect(!setup.asksLastPeriodStart && setup.asksAboutLastPeriod)

        #expect(await setup.save())

        let profile = try await profiles.profile()
        #expect(profile.cycleTracking == .menopause && profile.noPeriodForAYear == true)
        #expect(profile.cyclePausePending)
        #expect(await store.stored.isEmpty)
    }
}

private actor SetupProfileStore: ProfileRepository {
    private var stored: AthleteProfile

    init(_ profile: AthleteProfile) { stored = profile }

    func profile() async throws -> AthleteProfile { stored }
    func save(_ profile: AthleteProfile) async throws { stored = profile }
}
