import Domain
import Foundation
import PresentationKit
import Testing

@testable import TrendsPresentation

@MainActor
struct CyclePhaseGuideTests {
    @Test(arguments: [CyclePhase.menstrual, .follicular, .luteal, .lateLuteal])
    func opensOnTheEstimatedPhase(phase: CyclePhase) {
        let model = CyclePhaseGuideModel(estimated: phase)
        #expect(model.selection == phase)
        #expect(model.description != nil)
        #expect(model.estimateNote != nil)
    }

    @Test(arguments: [CyclePhase?.none, .unknown, .ovulatory])
    func selectsNothingWithoutAUsableEstimate(phase: CyclePhase?) {
        let model = CyclePhaseGuideModel(estimated: phase)
        #expect(model.selection == nil)
        #expect(model.description == nil)
        #expect(model.estimateNote == nil)
    }

    @Test func ovulationIsPickedByHandAndNeverTiedToToday() {
        let model = CyclePhaseGuideModel(estimated: .follicular)
        model.selection = .ovulatory
        #expect(model.description?.text.hasPrefix("A date estimate cannot tell") == true)
        #expect(model.estimateNote == nil)
    }

    @Test func everyTextStatesItsEvidenceLevel() {
        let model = CyclePhaseGuideModel(estimated: nil)
        let descriptions = model.options.map { option -> String? in
            model.selection = option.phase
            return model.description?.evidence
        }
        let limited = EvidenceLevel.limited.displayName
        let moderate = EvidenceLevel.moderate.displayName
        #expect(descriptions == ["\(moderate) (symptoms)", limited, limited, limited, limited])
        #expect(model.outcomes.map(\.id) == [.strength, .effort, .running, .recovery])
        #expect(model.outcomes.map(\.entry.evidence) == [limited, limited, limited, moderate])
        #expect(model.sources.count == 10)
        #expect(Set(model.sources.map(\.url)).count == model.sources.count)
    }

    private func guide(
        _ logs: [CycleDayLog] = [periodStart(91), periodStart(63), periodStart(33), periodStart(10)],
        profile: AthleteProfile = cycleProfile()
    ) async -> CyclePhaseGuideModel? {
        let store = CycleLogStore(logs)
        let model = CycleModel(
            cycle: LoggedCycleSource(health: nil, logs: store), logs: store,
            profiles: CycleProfileStore(stored: profile), calendar: cycleCalendar,
            locale: Locale(identifier: "en_US"), now: { cycleToday.startDate(in: cycleCalendar) }
        )
        await model.load()
        return model.phaseGuideModel()
    }

    @Test func theCycleScreenPassesItsEstimate() async {
        #expect(await guide()?.selection == .follicular)
    }

    @Test func noPeriodStillOpensTheTextsWithNothingSelected() async {
        let model = await guide([])
        #expect(model != nil)
        #expect(model?.selection == nil)
    }

    @Test(arguments: [CycleTrackingMode.hormonalContraception, .pregnancy, .postpartum, .off])
    func thereAreNoPhaseTextsOutsideANaturalCycle(mode: CycleTrackingMode) async {
        #expect(await guide(profile: cycleProfile(mode)) == nil)
    }

    @Test func thereAreNoPhaseTextsWhileCareIsNeededNow() async {
        let urgent = CycleDayLog(day: cycleDay(0), flow: .heavy, bleedingSigns: [.soakingHourly])
        #expect(await guide([periodStart(28), urgent]) == nil)
    }
}
