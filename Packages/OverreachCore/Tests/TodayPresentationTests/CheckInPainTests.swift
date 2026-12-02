import Domain
import Foundation
import PresentationKit
import Testing
import TodayPresentation

private struct QuietMetrics: MetricsSource {
    let kind = DataSourceKind.appleHealth
    func isAvailable() async -> Bool { true }
    func dailyMetrics(in range: ClosedRange<CalendarDay>) async throws -> [DailyMetrics] { [] }
    func runs(from start: Date, to end: Date) async throws -> [RunActivity] { [] }
}

@MainActor
@Suite("Localized pain in the check-in")
struct CheckInPainTests {
    private let now = Date(timeIntervalSince1970: 1_790_000_000)
    private let calendar = Calendar(identifier: .gregorian)
    private var today: CalendarDay { CalendarDay(now, calendar: calendar) }

    private func sheet(existing: CheckIn? = nil, store: CheckInStore = CheckInStore()) -> CheckInModel {
        CheckInModel(day: today, existing: existing, checkIns: store)
    }

    @Test func theToggleIsOffUntilSorenessSuggestsIt() {
        let model = sheet()
        #expect(!model.reportsLocalizedPain)
        model.soreness = 1
        #expect(!model.reportsLocalizedPain)
        model.soreness = 2
        #expect(model.reportsLocalizedPain)
        model.reportsLocalizedPain = false
        #expect(!model.reportsLocalizedPain)
        model.soreness = 3
        #expect(!model.reportsLocalizedPain)
    }

    @Test func theBlockNeedsAZoneToBeSaved() {
        let model = sheet()
        model.reportsLocalizedPain = true
        model.pain.quality = .sharp
        #expect(model.draft.localizedPain == nil)
        #expect(!model.canSave)
        model.pain.zone = .knee
        #expect(model.draft.localizedPain?.zone == .knee)
        #expect(model.canSave)
    }

    @Test func followUpsAppearOnlyForAFocalOrNonDullPain() {
        let model = sheet()
        model.reportsLocalizedPain = true
        #expect(!model.asksPainFollowUp)
        model.pain.zone = .thigh
        model.pain.extent = .diffuse
        model.pain.quality = .dullAche
        #expect(!model.asksPainFollowUp)
        model.pain.extent = .focal
        #expect(model.asksPainFollowUp)
        model.pain.extent = .diffuse
        model.pain.quality = .tinglingOrNumb
        #expect(model.asksPainFollowUp)
    }

    @Test func answersThatWereNotAskedAreNotSaved() throws {
        let model = sheet()
        model.reportsLocalizedPain = true
        model.pain = LocalizedPain(
            zone: .thigh, extent: .focal, quality: .sharp, severityDuringActivity: 6, limitsMovement: true
        )
        model.pain.extent = .diffuse
        model.pain.quality = .dullAche
        model.setRedFlag(.feverWithJointPain, isOn: true)
        let saved = try #require(model.draft.localizedPain)
        #expect(saved.severityDuringActivity == nil)
        #expect(saved.limitsMovement == nil)
        #expect(saved.redFlagSet == [.feverWithJointPain])
    }

    @Test func redFlagsAreOfferedWheneverTheBlockIsOn() {
        let model = sheet()
        #expect(model.redFlagOptions.map(\.value) == LocalizedPain.RedFlag.allCases)
        model.reportsLocalizedPain = true
        model.pain.zone = .shinCalfAchilles
        model.setRedFlag(.pointOnBone, isOn: true)
        #expect(model.isRedFlagOn(.pointOnBone))
        model.setRedFlag(.pointOnBone, isOn: false)
        #expect(model.draft.localizedPain?.redFlags == nil)
    }

    @Test func turningTheToggleOffClearsTheBlock() {
        let model = sheet()
        model.reportsLocalizedPain = true
        model.pain.zone = .knee
        model.setRedFlag(.cannotBearWeight, isOn: true)
        model.reportsLocalizedPain = false
        #expect(model.pain == LocalizedPain())
        #expect(model.draft.localizedPain == nil)
    }

    @Test func offersEveryZoneInPlainWords() {
        let model = sheet()
        #expect(model.painZoneOptions.map(\.value) == LocalizedPain.Zone.allCases)
        #expect(model.painZoneOptions.map(\.name).contains("Shin, calf or Achilles"))
        #expect(model.painSeverityOptions.map(\.value) == Array(0...10))
        #expect(model.painToggleTitle == "Pain in one specific area?")
        #expect(model.redFlagOptions.map(\.name).contains("I can't put weight on it"))
        let wording = (model.painQualityOptions.map(\.name) + model.redFlagOptions.map(\.name)).joined(separator: " ")
        for word in ["injury", "tendinitis", "fracture"] { #expect(!wording.lowercased().contains(word)) }
    }

    @Test func savesAndLoadsTheBlockBack() async throws {
        let store = CheckInStore()
        let model = sheet(store: store)
        model.reportsLocalizedPain = true
        model.pain = LocalizedPain(
            zone: .knee, side: .left, extent: .focal, quality: .sharp, severityDuringActivity: 2,
            settledOvernight: true, redFlags: [.lockingOrGivingWay]
        )
        #expect(await model.save())
        let saved = try #require(await store.byDay[today])

        let edit = sheet(existing: saved, store: store)
        #expect(edit.reportsLocalizedPain)
        #expect(edit.pain.zone == .knee)
        #expect(edit.isRedFlagOn(.lockingOrGivingWay))
        #expect(!edit.canSave)
        edit.pain.side = .right
        #expect(edit.canSave)
    }

    @Test func aCheckInWithoutPainLoadsWithTheBlockOff() {
        let model = sheet(existing: CheckIn(day: today, soreness: 1))
        #expect(!model.reportsLocalizedPain)
        #expect(!model.canSave)
    }

    // MARK: - Today

    private func todayModel(_ checkIn: CheckIn?) async -> TodayModel {
        let store = CheckInStore(checkIn.map { [$0] } ?? [])
        let model = TodayModel(sources: [QuietMetrics()], checkIns: store, calendar: calendar)
        await model.load(now: now)
        return model
    }

    @Test func todayHasNoCardWithoutAPainReport() async {
        #expect(await todayModel(CheckIn(day: today, soreness: 1)).painGuidance == nil)
        #expect(await todayModel(nil).painGuidance == nil)
    }

    @Test func todayShowsTheCardForEachLevel() async throws {
        let soreness = LocalizedPain(zone: .thigh, extent: .diffuse, quality: .dullAche)
        let card = try #require(await todayModel(CheckIn(day: today, localizedPain: soreness)).painGuidance)
        #expect(card.title == "Soreness is expected")
        #expect(card.body.contains("thigh"))
        #expect(card.body.contains("keep its load light"))
        #expect(!card.body.contains("Pause running"))
        #expect(card.footnote == HealthAdviceText.disclaimer)
        #expect(card.footnote.hasPrefix("Suggestion based on published evidence"))
        #expect(card.footnote.hasSuffix("Not a diagnosis or medical advice."))

        let focal = LocalizedPain(zone: .shoulder, extent: .focal, quality: .sharp, severityDuringActivity: 2,
                                  settledOvernight: true, limitsMovement: false, worseThanYesterday: false)
        let modify = try #require(await todayModel(CheckIn(day: today, localizedPain: focal)).painGuidance)
        #expect(modify.title == "Train around this area")
        #expect(modify.body.contains("Keep training your shoulder if pain stays at 3/10 or less"))
        #expect(!modify.body.contains("eccentric"))
        #expect(modify.body.contains("next morning"))

        var worse = focal
        worse.worseThanYesterday = true
        let review = try #require(await todayModel(CheckIn(day: today, localizedPain: worse)).painGuidance)
        #expect(review.title == "Change your training and get it checked")
        #expect(review.body.contains("book a clinician review"))
        #expect(!review.body.contains("days"))
    }

    @Test func aLowerLimbEscalationPausesRunning() async throws {
        let knee = LocalizedPain(zone: .knee, extent: .focal, quality: .sharp, limitsMovement: true)
        let card = try #require(await todayModel(CheckIn(day: today, localizedPain: knee)).painGuidance)
        #expect(card.body.contains("Pause running for now"))
        #expect(card.body.contains("cycling or swimming"))
    }

    @Test func aRedFlagSaysToSeeAClinicianBeforeTraining() async throws {
        var pain = LocalizedPain(zone: .shinCalfAchilles, extent: .focal)
        pain.redFlagSet = [.pointOnBone]
        let card = try #require(await todayModel(CheckIn(day: today, localizedPain: pain)).painGuidance)
        #expect(card.title == "See a clinician before training this area")
        #expect(card.emphasis == .urgent)
        #expect(card.body.contains("Pause running"))
    }

    @Test func anUrgentRedFlagSaysToGetMedicalCareToday() async throws {
        var pain = LocalizedPain(zone: .lowerBack)
        pain.redFlagSet = [.saddleNumbnessOrBladderChange]
        let card = try #require(await todayModel(CheckIn(day: today, localizedPain: pain)).painGuidance)
        #expect(card.title == "Get medical care today")
        #expect(card.body.hasPrefix("What you reported needs medical care today."))
        #expect(card.body.contains("your lower back until you have been seen."))
        #expect(card.emphasis == .urgent)
    }

    @Test func aLongEpisodeAloneDoesNotPauseRunning() async throws {
        let pain = LocalizedPain(zone: .knee, extent: .focal, quality: .sharp)
        let earlier = [2, 4, 6].map { CheckIn(day: today.adding(days: -$0, calendar: calendar), localizedPain: pain) }
        let store = CheckInStore(earlier + [CheckIn(day: today, localizedPain: pain)])
        let model = TodayModel(sources: [QuietMetrics()], checkIns: store, calendar: calendar)
        await model.load(now: now)
        let card = try #require(model.painGuidance)
        #expect(card.title == "Change your training and get it checked")
        #expect(!card.body.contains("Pause running"))
    }

    @Test func aWeekOfSorenessMentionsTheDays() async throws {
        let pain = LocalizedPain(zone: .thigh, extent: .diffuse, quality: .dullAche)
        let earlier = (1...6).map { CheckIn(day: today.adding(days: -$0, calendar: calendar), localizedPain: pain) }
        let store = CheckInStore(earlier + [CheckIn(day: today, localizedPain: pain)])
        let model = TodayModel(sources: [QuietMetrics()], checkIns: store, calendar: calendar)
        await model.load(now: now)
        let card = try #require(model.painGuidance)
        #expect(card.body.contains("You have reported it for 7 days."))
    }

    @Test func painDoesNotChangeTheReadinessLight() async {
        let plain = await todayModel(CheckIn(day: today, energy: 4, soreness: 1))
        let pain = LocalizedPain(zone: .knee, extent: .focal, quality: .sharp, limitsMovement: true,
                                 redFlags: [.cannotBearWeight])
        let withPain = await todayModel(CheckIn(day: today, energy: 4, soreness: 1, localizedPain: pain))
        #expect(withPain.readinessLevel == plain.readinessLevel)
        #expect(withPain.readiness.reasons == plain.readiness.reasons)
    }
}
