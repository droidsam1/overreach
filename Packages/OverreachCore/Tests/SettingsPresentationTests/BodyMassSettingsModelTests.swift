import Domain
import Fixtures
import Foundation
import SettingsPresentation
import Testing

@MainActor
struct BodyMassSettingsModelTests {
    private let day = CalendarDay(year: 2026, month: 12, day: 11)

    @Test func offDoesNotRequestReadOrShowAnyBodyMass() async {
        let source = BodyMassStub()
        let model = makeModel(store: TestStore(), source: source)
        await model.load()
        #expect(model.canEdit && !model.isEnabled)
        #expect(model.status == nil)
        #expect(await source.requests == 0)
        #expect(await source.ranges.isEmpty)
    }

    @Test func enablingAsksSeparatePermissionAndDisablingStopsReads() async throws {
        let store = TestStore()
        let source = BodyMassStub()
        let model = makeModel(store: store, source: source)
        await model.load()
        await model.setEnabled(true)
        #expect(model.isEnabled)
        #expect(try await store.profile().bodyMassTrendEnabled == true)
        #expect(await source.requests == 1)
        #expect(await source.ranges == [day.adding(days: -27)...day])
        #expect(model.status != nil)
        await model.setEnabled(false)
        #expect(!model.isEnabled && model.status == nil)
        await model.load()
        #expect(await source.ranges.count == 1)
        #expect(await source.requests == 1)
    }

    @Test func intentionalChangePersistsEightWeeksAndStopsReadsUntilExpiry() async throws {
        let store = TestStore()
        var profile = AthleteProfile()
        profile.bodyMassTrendEnabled = true
        try await store.save(profile)
        let source = BodyMassStub()
        let model = makeModel(store: store, source: source)
        await model.load()
        await model.setIntentionalChange(true)
        let saved = try await store.profile()
        #expect(saved.intentionalWeightChangeUntil == day.adding(days: 55))
        #expect(model.isIntentionalChange)
        #expect(await source.ranges.count == 1)
        let expiry = day.adding(days: 55)
        let later = BodyMassSettingsModel(profiles: store, source: source, today: { expiry })
        await later.load()
        #expect(later.isIntentionalChange)
        #expect(await source.ranges.count == 1)
        let expiredDay = day.adding(days: 56)
        let expired = BodyMassSettingsModel(profiles: store, source: source, today: { expiredDay })
        await expired.load()
        #expect(!expired.isIntentionalChange)
        #expect(await source.ranges.count == 2)
        await expired.setIntentionalChange(false)
        #expect(try await store.profile().intentionalWeightChangeUntil == nil)
    }

    @Test func failedPermissionDoesNotEnableOrRead() async {
        let store = TestStore()
        let source = BodyMassStub(failsAccess: true)
        let model = makeModel(store: store, source: source)
        await model.load()
        await model.setEnabled(true)
        #expect(!model.isEnabled && model.status == nil)
        #expect(model.errorMessage != nil)
        #expect(await source.ranges.isEmpty)
    }

    @Test func savesPreserveUnrelatedProfileEdits() async throws {
        let store = TestStore()
        let model = makeModel(store: store, source: BodyMassStub())
        await model.load()
        try await store.save(AthleteProfile(sex: .female, goal: TrainingGoal(kind: .strength)))
        await model.setEnabled(true)
        let saved = try await store.profile()
        #expect(saved.sex == .female && saved.goal?.kind == .strength)
        #expect(saved.bodyMassTrendEnabled == true)
    }

    @Test func cueOptOutAndReferralArePersistedIndependentlyOfMassOptIn() async throws {
        let store = TestStore()
        let source = BodyMassStub()
        let model = makeModel(store: store, source: source)
        await model.load()
        await model.setCuesDisabled(true)
        await model.setNeedsClinician(true)
        let reloaded = makeModel(store: store, source: source)
        await reloaded.load()
        #expect(reloaded.fuellingContext.cuesDisabled)
        #expect(reloaded.fuellingContext.needsClinician)
        #expect(!reloaded.isEnabled)
        #expect(await source.ranges.isEmpty)
        await reloaded.setNeedsClinician(false)
        #expect(reloaded.fuellingContext.cuesDisabled)
        #expect(!reloaded.fuellingContext.needsClinician)
    }

    @Test func failedContextSaveKeepsThePreviousPreferenceAndReportsError() async {
        let store = TestStore()
        let model = makeModel(store: store, source: BodyMassStub())
        await model.load()
        await store.setFailing(true)
        await model.setCuesDisabled(true)
        #expect(!model.fuellingContext.cuesDisabled)
        #expect(model.errorMessage != nil)
    }

    @Test func theToggleStartsACyclePauseAndTurningItOffEndsIt() async throws {
        let store = TestStore()
        try await store.save(AthleteProfile(cycleTracking: .naturalCycle))
        let model = makeModel(store: store, source: BodyMassStub())
        await model.load()
        await model.setPregnancyOrBreastfeeding(true)
        #expect(try await store.profile().cyclePausePending)
        await model.setPregnancyOrBreastfeeding(false)
        let saved = try await store.profile()
        #expect(saved.cyclePausedUntil == day && !saved.cyclePausePending)
    }

    @Test func turningTheToggleOnClearsTheAnswerAboutAYearWithoutAPeriod() async throws {
        let store = TestStore()
        var profile = AthleteProfile(cycleTracking: .naturalCycle)
        profile.noPeriodForAYear = true
        try await store.save(profile)
        let model = makeModel(store: store, source: BodyMassStub())
        await model.load()
        await model.setCuesDisabled(true)
        #expect(try await store.profile().noPeriodForAYear == true)
        await model.setPregnancyOrBreastfeeding(true)
        #expect(try await store.profile().noPeriodForAYear == nil)
    }

    private func makeModel(store: TestStore, source: BodyMassStub) -> BodyMassSettingsModel {
        let day = day
        return BodyMassSettingsModel(profiles: store, source: source, today: { day })
    }
}

private actor BodyMassStub: BodyMassSource {
    enum Failure: Error { case access }
    let failsAccess: Bool
    var requests = 0
    var ranges: [ClosedRange<CalendarDay>] = []

    init(failsAccess: Bool = false) { self.failsAccess = failsAccess }

    func requestBodyMassAccess() async throws {
        requests += 1
        if failsAccess { throw Failure.access }
    }

    func bodyMassReadings(in range: ClosedRange<CalendarDay>) async throws -> [BodyMassReading] {
        ranges.append(range)
        return []
    }
}
