import Domain
import Fixtures
import Foundation
import SettingsPresentation
import Testing

@MainActor
@Suite("Training profile")
struct TrainingProfileModelTests {
    @Test func loadsCurrentAnswersAndSavesEditsWithoutReplacingPlanDetails() async throws {
        let store = TestStore()
        let lift = UUID()
        try await store.save(AthleteProfile(
            sex: .female,
            cycleTracking: .naturalCycle,
            walkingRoutine: WalkingRoutine(hasDog: true, dogName: "Nanuk", usualWalksPerDay: 3),
            goal: TrainingGoal(kind: .strength, priorityLifts: [lift]),
            wearables: [.appleWatch]
        ))
        let model = TrainingProfileModel(profiles: store)
        #expect(!model.canSave)
        await model.load()
        #expect(model.canSave)
        #expect(model.goalKind == .strength)
        #expect(model.cycleTracking == .naturalCycle && model.showsCycleTracking)
        #expect(model.dogName == "Nanuk" && model.walkingRoutine.usualWalksPerDay == 3)
        #expect(model.isSelected(.appleWatch))

        model.goalKind = .hybrid
        model.sex = .male
        model.dogName = "  Nanoq  "
        model.walkingRoutine.walksAreFixed = true
        model.walkingRoutine.canRunDuringWalks = true
        model.setWearable(.appleWatch, isSelected: false)
        model.setWearable(.garmin, isSelected: true)

        #expect(await model.save())
        let updated = try await store.profile()
        #expect(updated.goal?.kind == .hybrid && updated.goal?.priorityLifts == [lift])
        #expect(updated.sex == .male && updated.cycleTracking == .off)
        #expect(updated.walkingRoutine == WalkingRoutine(
            hasDog: true, dogName: "Nanoq", usualWalksPerDay: 3, walksAreFixed: true, canRunDuringWalks: true
        ))
        #expect(updated.wearables == [.garmin])
        #expect(await !store.isOnboardingCompleted())
    }

    @Test func aProfileEditPreservesOtherChangesMadeAfterLoading() async throws {
        let store = TestStore()
        let model = TrainingProfileModel(profiles: store)
        await model.load()
        model.setWearable(.garmin, isSelected: true)

        try await store.save(AthleteProfile(
            walkingRoutine: WalkingRoutine(hasDog: true, dogName: "Nanoq"),
            goal: TrainingGoal(kind: .hybrid),
            effortScale: .repsInReserve
        ))
        #expect(await model.save())
        let updated = try await store.profile()
        #expect(updated.walkingRoutine.hasDog && updated.walkingRoutine.dogName == "Nanoq")
        #expect(updated.goal?.kind == .hybrid && updated.effortScale == .repsInReserve)
        #expect(updated.wearables == [.garmin])
    }

    @Test func failedSaveKeepsTheDogEditForRetryAndTurningOffDogClearsItsName() async throws {
        let store = TestStore()
        try await store.save(AthleteProfile(walkingRoutine: WalkingRoutine(hasDog: true, dogName: "Nanoq")))
        let model = TrainingProfileModel(profiles: store)
        await model.load()
        model.walkingRoutine.hasDog = false
        await store.setFailing(true)

        #expect(await !model.save())
        #expect(model.errorMessage == "Could not save your profile. Try again.")
        #expect(!model.walkingRoutine.hasDog && model.canSave)
        #expect(try await store.profile().walkingRoutine.hasDog)

        await store.setFailing(false)
        #expect(await model.save())
        #expect(model.errorMessage == nil)
        #expect(try await store.profile().walkingRoutine == WalkingRoutine())
    }

    @Test func menopauseAsksAboutTheLastPeriodAndSavesTheAnswer() async throws {
        let store = TestStore()
        let model = TrainingProfileModel(profiles: store)
        await model.load()
        #expect(!model.asksAboutLastPeriod)
        model.cycleTracking = .menopause
        #expect(model.asksAboutLastPeriod)
        model.noPeriodForAYear = true
        #expect(await model.save())
        #expect(try await store.profile().noPeriodForAYear == true)

        model.sex = .male
        #expect(!model.asksAboutLastPeriod)
    }

    @Test func hormonalStopDayIsSavedWhenReturningToNaturalCycle() async throws {
        let store = TestStore()
        try await store.save(AthleteProfile(cycleTracking: .hormonalContraception))
        let today = CalendarDay(year: 2026, month: 12, day: 31)
        let stop = today.adding(days: -20)
        let model = TrainingProfileModel(profiles: store, today: { today })
        await model.load()
        model.cycleTracking = .naturalCycle
        #expect(model.asksContraceptionStop)
        model.knowsContraceptionStop = true
        model.contraceptionStop = stop.startDate(in: .current)
        #expect(await model.save())
        let saved = try await store.profile()
        #expect(saved.cyclePausedUntil == stop && saved.contraceptionStopDay == stop)
    }

    @Test func choosingNaturalCycleAfterAPauseRemembersTheDay() async throws {
        let store = TestStore()
        try await store.save(AthleteProfile(cycleTracking: .pregnancy))
        let day = CalendarDay(year: 2026, month: 12, day: 31)
        let model = TrainingProfileModel(profiles: store, today: { day })
        await model.load()
        model.cycleTracking = .naturalCycle
        #expect(await model.save())
        let saved = try await store.profile()
        #expect(saved.cyclePausedUntil == day && !saved.cyclePausePending)
    }

    @Test func aYesAboutTheLastPeriodCanBeChangedInANaturalCycle() async throws {
        let store = TestStore()
        var profile = AthleteProfile(cycleTracking: .naturalCycle)
        profile.noPeriodForAYear = true
        try await store.save(profile)
        let model = TrainingProfileModel(profiles: store)
        await model.load()
        #expect(model.asksAboutLastPeriod)
        model.noPeriodForAYear = false
        #expect(model.asksAboutLastPeriod)
        #expect(await model.save())
        #expect(try await store.profile().noPeriodForAYear == false)
    }

    @Test func aToggleLeftOnKeepsTheMenopauseAnswer() async throws {
        let store = TestStore()
        var profile = AthleteProfile(cycleTracking: .naturalCycle)
        profile.fuellingContext = .init()
        profile.fuellingContext?.pregnancyOrBreastfeeding = true
        try await store.save(profile)
        let model = TrainingProfileModel(profiles: store)
        await model.load()
        model.cycleTracking = .menopause
        model.noPeriodForAYear = true
        #expect(await model.save())
        #expect(try await store.profile().noPeriodForAYear == true)
        // A later unrelated save keeps it too.
        model.goalKind = .hybrid
        #expect(await model.save())
        #expect(try await store.profile().noPeriodForAYear == true)
    }

    @Test func onlyMaleHidesAndTurnsOffCycleTracking() async throws {
        let store = TestStore()
        try await store.save(AthleteProfile(sex: .female, cycleTracking: .naturalCycle))
        let model = TrainingProfileModel(profiles: store)
        await model.load()

        model.sex = .unspecified
        #expect(model.showsCycleTracking && model.cycleTracking == .naturalCycle)
        #expect(await model.save())
        #expect(try await store.profile().cycleTracking == .naturalCycle)

        model.sex = .male
        #expect(!model.showsCycleTracking && model.cycleTracking == .off)
    }

    @Test func theBirthYearIsOptionalSavedAndEditableWithoutReplacingOtherFields() async throws {
        let store = TestStore()
        try await store.save(AthleteProfile(sex: .female, goal: TrainingGoal(kind: .hybrid)))
        let model = TrainingProfileModel(profiles: store, currentYear: 2026)
        await model.load()
        #expect(model.birthYear == nil)
        #expect(model.birthYearOptions.first == 2026 && model.birthYearOptions.last == 1926)

        // The screen is dismissed after saving, so each edit uses a new model.
        for year in [1990, 1991, nil] {
            let editor = TrainingProfileModel(profiles: store, currentYear: 2026)
            await editor.load()
            editor.birthYear = year
            #expect(await editor.save())
            let saved = try await store.profile()
            #expect(saved.birthYear == year && saved.sex == .female && saved.goal?.kind == .hybrid)
        }
    }
}
