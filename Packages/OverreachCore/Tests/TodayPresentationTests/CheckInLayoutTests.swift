import Domain
import Foundation
import Testing
import TodayPresentation

@MainActor
@Suite("Check-in layout and guided pain flow")
struct CheckInLayoutTests {
    private let day = CalendarDay(year: 2026, month: 10, day: 5)

    private func sheet(
        existing: CheckIn? = nil, context: CheckIn.Context.Question? = nil, legs: Bool = false,
        deviation: Bool = false
    ) -> CheckInModel {
        CheckInModel(
            day: day, existing: existing, checkIns: CheckInStore(), contextQuestion: context,
            asksAboutLegResponse: legs, asksAboutDeviation: deviation
        )
    }

    @Test func aPlainSheetShowsEnergyThenSorenessPainDetailsAndAnythingElse() {
        #expect(sheet().visibleSections == [.energy, .soreness, .pain, .details, .anythingElse])
    }

    @Test func theQuestionsThatChangeTheRecommendationComeFirst() {
        let model = sheet(context: .fatigue, legs: true, deviation: true)
        #expect(model.visibleSections == [
            .context, .deviation, .legResponse, .energy, .soreness, .pain, .details, .anythingElse,
        ])
    }

    @Test func detailsAreCollapsedUnlessADeviationShowsOrTheyAreFilled() {
        #expect(!sheet().detailsExpandedByDefault)
        #expect(sheet(deviation: true).detailsExpandedByDefault)
        #expect(sheet(existing: CheckIn(day: day, stress: 3)).detailsExpandedByDefault)
        #expect(sheet(existing: CheckIn(day: day, sleepQuality: 2)).detailsExpandedByDefault)
        #expect(sheet(existing: CheckIn(day: day, note: "Slept badly")).detailsExpandedByDefault)
        #expect(!sheet(existing: CheckIn(day: day, energy: 3)).detailsExpandedByDefault)
    }

    @Test func anythingElseIsCollapsedUnlessSickOrWarningSignsAreOn() {
        #expect(!sheet().anythingElseExpandedByDefault)
        #expect(sheet(existing: CheckIn(day: day, isSick: true)).anythingElseExpandedByDefault)
        #expect(sheet(existing: CheckIn(day: day, exerciseWarningSigns: true)).anythingElseExpandedByDefault)
        #expect(!sheet(existing: CheckIn(day: day, exerciseWarningSigns: false)).anythingElseExpandedByDefault)
    }

    @Test func energyUsesABatteryFamilyAndEveryScaleHasOneSymbolPerAnswer() {
        let model = sheet()
        #expect(model.energyScaleOptions.map(\.symbolName) == [
            "battery.0percent", "battery.25percent", "battery.50percent", "battery.75percent", "battery.100percent",
        ])
        #expect(model.energyScaleOptions.map(\.value) == [1, 2, 3, 4, 5])
        #expect(model.sorenessScale.map(\.value) == [0, 1, 2, 3])
        #expect(model.stressScale.count == 5)
        #expect(model.sleepQualityScale.count == 5)
        let symbols = model.sorenessScale + model.stressScale + model.sleepQualityScale + model.energyScaleOptions
        #expect(symbols.allSatisfy { !$0.symbolName.isEmpty && !$0.symbolName.contains("cloud") })
    }

    @Test func tappingTheChosenAnswerAgainClearsIt() {
        #expect(CheckInModel.toggled(nil, 3) == 3)
        #expect(CheckInModel.toggled(2, 3) == 3)
        #expect(CheckInModel.toggled(3, 3) == nil)
    }

    // MARK: - Pain flow

    @Test func theFlowNeedsAnAreaBeforeNext() {
        let model = sheet()
        model.reportsLocalizedPain = true
        #expect(model.painSteps == [.area, .kind])
        #expect(!model.canAdvance(from: .area))
        model.pain.zone = .knee
        #expect(model.canAdvance(from: .area))
        #expect(model.painStep(after: .area) == .kind)
        #expect(model.painSummary == model.painZoneOptions.first { $0.value == .knee }?.name)
        model.pain.side = .left
        #expect(model.painSummary?.hasSuffix(", Left") == true)
    }

    @Test func aDullDiffusePainEndsAfterTwoSteps() {
        let model = sheet()
        model.reportsLocalizedPain = true
        model.pain.zone = .thigh
        #expect(!model.canAdvance(from: .kind))
        model.pain.quality = .dullAche
        model.pain.extent = .diffuse
        #expect(model.canAdvance(from: .kind))
        #expect(model.painSteps == [.area, .kind])
        #expect(model.painStep(after: .kind) == nil)
        #expect(model.painNextTitle(from: .kind) == "Done")
        #expect(model.painStepProgress(.kind) == "Step 2 of 2")
    }

    @Test func aFocalOrSharpPainAddsTheSeverityStep() {
        let model = sheet()
        model.reportsLocalizedPain = true
        model.pain.zone = .knee
        model.pain.quality = .sharp
        #expect(model.painSteps == [.area, .kind, .severity])
        #expect(model.asksPainOnset)
        #expect(model.painStep(after: .kind) == .severity)
        #expect(model.painNextTitle(from: .kind) == "Next")
        #expect(model.painStepProgress(.severity) == "Step 3 of 3")
        #expect(!model.canAdvance(from: .severity))
        model.setPainSeverityBand(5)
        #expect(model.canAdvance(from: .severity))
        #expect(model.painNextTitle(from: .severity) == "Done")
    }

    @Test func severityBandsStoreRepresentativeValuesAndReadStoredOnes() {
        let model = sheet()
        model.reportsLocalizedPain = true
        model.setPainSeverityBand(7)
        #expect(model.pain.severityDuringActivity == 7)
        model.setPainSeverityBand(7)
        #expect(model.pain.severityDuringActivity == nil)
        for (stored, band) in [(0, 0), (1, 0), (3, 2), (4, 5), (6, 7), (8, 9), (10, 9)] {
            model.pain.severityDuringActivity = stored
            #expect(model.painSeverityBand == band)
        }
    }

    @Test func redFlagsShowOnlyWhenSeverityIsHighOnsetIsSuddenOrOneIsAlreadyMarked() {
        let model = sheet()
        model.reportsLocalizedPain = true
        #expect(!model.showsRedFlags)
        model.pain.zone = .knee
        model.pain.quality = .sharp
        model.pain.severityDuringActivity = 3
        #expect(!model.showsRedFlags)
        model.pain.severityDuringActivity = 4
        #expect(model.showsRedFlags)
        model.pain.severityDuringActivity = 1
        model.pain.onset = .suddenDuringSession
        #expect(model.showsRedFlags)
        model.pain.onset = .gradual
        #expect(!model.showsRedFlags)
        model.setRedFlag(.pointOnBone, isOn: true)
        #expect(model.showsRedFlags)
    }

    @Test func everyStoredPainFieldStaysSavedAsBefore() {
        let model = sheet()
        model.reportsLocalizedPain = true
        model.pain = LocalizedPain(
            zone: .knee, side: .right, extent: .focal, quality: .sharp, onset: .suddenDuringSession,
            severityDuringActivity: 6, settledOvernight: false, morningStiffness: true, limitsMovement: true,
            worseThanYesterday: true, redFlags: [.lockingOrGivingWay]
        )
        #expect(model.draft.localizedPain == model.pain)
    }
}
