import Domain
import Foundation
import PresentationKit
import Testing
@testable import TrendsPresentation

private struct ReferenceProfileStore: ProfileRepository {
    let value: AthleteProfile
    func profile() async throws -> AthleteProfile { value }
    func save(_ profile: AthleteProfile) async throws {}
}

@MainActor
struct PowerliftingReferencePresentationTests {
    private let format = Format(locale: Locale(identifier: "en_US"))

    @Test func liftChoiceMapsOnlyToTheExactSourceExercises() throws {
        #expect(PowerliftingLiftChoice.notSelected.referenceLift == nil)
        #expect(PowerliftingLiftChoice.squat.referenceLift?.rawValue == "squat")
        #expect(PowerliftingLiftChoice.benchPress.referenceLift?.rawValue == "benchPress")
        #expect(PowerliftingLiftChoice.deadlift.referenceLift?.rawValue == "deadlift")
        #expect(PowerliftingLiftChoice.squat.referenceLift?.catalogExerciseID != nil)
    }

    @Test func profileDemographicsNeverFillComparisonInputs() async {
        let profile = AthleteProfile(sex: .female, birthYear: 1985, bodyMassKg: 61.5)
        let model = RecoveryProgressModel(sources: [], profiles: ReferenceProfileStore(value: profile), format: format)
        await model.load(now: Date(timeIntervalSince1970: 1_790_000_000))

        #expect(model.powerliftingCategoryChoice == .notSelected)
        #expect(model.powerliftingAgeText.isEmpty)
        #expect(model.powerliftingBodyMassText.isEmpty)
        #expect(model.powerliftingLoadText.isEmpty)
        #expect(model.powerliftingMeetYearText.isEmpty)
        #expect(!model.confirmsPowerliftingMeetCategory)
        #expect(!model.confirmsPowerliftingMeetAttempt)
    }

    @Test func categoryMustBeChosenOrExplicitlySkipped() {
        let model = readyModel()
        model.powerliftingCategoryChoice = .notSelected
        model.comparePowerliftingMeetResult()
        #expect(model.powerliftingReferenceUnavailable?.contains("Choose a source category") == true)
        #expect(model.powerliftingReferenceSummary == nil)

        model.powerliftingCategoryChoice = .skipped
        model.comparePowerliftingMeetResult()
        #expect(model.powerliftingReferenceUnavailable?.contains("skipped") == true)
        #expect(model.powerliftingReferenceSummary == nil)
    }

    @Test func localizedDecimalInputsAreAccepted() {
        let model = RecoveryProgressModel(sources: [], format: Format(locale: Locale(identifier: "es_ES")))
        model.powerliftingLiftChoice = .squat
        model.powerliftingMeetYearText = "2020"
        model.powerliftingLoadText = "140,0"
        model.powerliftingAgeText = "30"
        model.powerliftingBodyMassText = "100,0"
        model.powerliftingCategoryChoice = .female
        model.confirmsPowerliftingMeetCategory = true
        model.confirmsPowerliftingMeetAttempt = true

        model.comparePowerliftingMeetResult()

        #expect(model.powerliftingReferenceSummary?.result.contains("1,4") == true)
        #expect(model.powerliftingReferenceUnavailable == nil)
    }

    @Test func comparisonShowsRangeProvenanceLimitationsAndPersonalNextStep() throws {
        let model = readyModel()
        model.powerliftingCategoryChoice = .female
        model.comparePowerliftingMeetResult()
        let summary = try #require(model.powerliftingReferenceSummary)

        #expect(summary.result == "Your meet result: 1.8 × same-meet body mass")
        #expect(summary.range == "P20–P80 range: 1.40–2.07 × same-meet body mass")
        #expect(summary.sample == "127,378 meet entries")
        #expect(summary.stratum.contains("18–35") && summary.stratum.contains("female"))
        #expect(summary.p20Confidence.contains("95 percent confidence interval 1.39–1.40"))
        #expect(summary.p80Confidence.contains("95 percent confidence interval 2.06–2.07"))
        #expect(summary.sourceURL == "https://doi.org/10.1016/j.jsams.2024.07.005")
        #expect(summary.licenseURL == "https://creativecommons.org/licenses/by/4.0/")
        #expect(summary.population.contains("Drug-tested"))
        #expect(summary.limitations.contains("This is not a verified natural-athlete census or an average-gym sample."))
        #expect(summary.nextStep.contains("personal trend and next-session guidance"))

        model.clearPowerliftingMeetComparison()
        #expect(model.powerliftingReferenceSummary == nil)
        #expect(model.powerliftingReferenceUnavailable == nil)
        #expect(model.powerliftingLiftChoice == .notSelected)
        #expect(model.powerliftingCategoryChoice == .notSelected)
        #expect(model.powerliftingMeetYearText.isEmpty)
        #expect(model.powerliftingLoadText.isEmpty)
    }

    private func readyModel() -> RecoveryProgressModel {
        let model = RecoveryProgressModel(sources: [], format: format)
        model.powerliftingLiftChoice = .squat
        model.powerliftingMeetYearText = "2020"
        model.powerliftingLoadText = "180"
        model.powerliftingAgeText = "30"
        model.powerliftingBodyMassText = "100"
        model.confirmsPowerliftingMeetCategory = true
        model.confirmsPowerliftingMeetAttempt = true
        return model
    }
}
