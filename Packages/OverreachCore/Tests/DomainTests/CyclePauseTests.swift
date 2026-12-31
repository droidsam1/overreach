import Domain
import Foundation
import Testing

@Suite("Cycle pause and age")
struct CyclePauseTests {
    private let today = CalendarDay(year: 2026, month: 12, day: 31)

    @Test(arguments: [CycleTrackingMode.pregnancy, .postpartum, .hormonalContraception, .menopause])
    func thePauseEndsWhenNaturalCycleIsChosenAgainEvenThroughOff(mode: CycleTrackingMode) {
        var profile = AthleteProfile(cycleTracking: mode)
        profile.applyCyclePause(today: today.adding(days: -9))
        #expect(profile.cyclePausePending)
        profile.cycleTracking = .off
        profile.applyCyclePause(today: today.adding(days: -5))
        #expect(profile.cyclePausePending && profile.cyclePausedUntil == nil)
        profile.cycleTracking = .naturalCycle
        profile.applyCyclePause(today: today)
        #expect(!profile.cyclePausePending && profile.cyclePausedUntil == today)
        profile.applyCyclePause(today: today.adding(days: 5))
        #expect(profile.cyclePausedUntil == today)
    }

    @Test func theToggleHoldsThePauseWhateverTheMode() {
        var profile = AthleteProfile(cycleTracking: .naturalCycle)
        profile.fuellingContext = .init()
        profile.fuellingContext?.pregnancyOrBreastfeeding = true
        profile.applyCyclePause(today: today.adding(days: -9))
        #expect(profile.cyclePausePending && profile.cyclePausedUntil == nil)
        profile.fuellingContext?.pregnancyOrBreastfeeding = false
        profile.applyCyclePause(today: today)
        #expect(profile.cyclePausedUntil == today)
    }

    @Test(arguments: [CycleTrackingMode.pregnancy, .postpartum])
    func pregnancyClearsTheAnswerAboutAYearWithoutAPeriod(mode: CycleTrackingMode) {
        var profile = AthleteProfile(cycleTracking: mode)
        profile.noPeriodForAYear = true
        profile.applyCyclePause(today: today)
        #expect(profile.noPeriodForAYear == nil)
    }

    @Test func switchingFromMenopauseKeepsTheAnswer() {
        var profile = AthleteProfile(cycleTracking: .menopause)
        profile.noPeriodForAYear = true
        profile.applyCyclePause(today: today)
        profile.cycleTracking = .naturalCycle
        profile.applyCyclePause(today: today)
        #expect(profile.noPeriodForAYear == true)
        #expect(profile.tracksNaturalCycle)
        profile.fuellingContext = .init()
        profile.fuellingContext?.pregnancyOrBreastfeeding = true
        #expect(!profile.tracksNaturalCycle)
    }

    @Test(arguments: [CycleTrackingMode.menopause, .naturalCycle])
    func aToggleLeftOnDoesNotClearTheAnswer(mode: CycleTrackingMode) {
        var profile = AthleteProfile(cycleTracking: mode)
        profile.fuellingContext = .init()
        profile.fuellingContext?.pregnancyOrBreastfeeding = true
        profile.noPeriodForAYear = true
        profile.applyCyclePause(today: today)
        #expect(profile.noPeriodForAYear == true && profile.cyclePausePending)
    }

    @Test func naturalCycleWithoutAPauseChangesNothing() {
        var profile = AthleteProfile(cycleTracking: .naturalCycle)
        profile.applyCyclePause(today: today)
        #expect(profile == AthleteProfile(cycleTracking: .naturalCycle))
    }

    @Test func thePauseSurvivesEncodingAndIsAbsentFromOlderProfiles() throws {
        var profile = AthleteProfile()
        profile.cyclePausePending = true
        profile.cyclePausedUntil = today
        let decoded = try JSONDecoder().decode(AthleteProfile.self, from: JSONEncoder().encode(profile))
        #expect(decoded == profile)
        let older = try JSONDecoder().decode(AthleteProfile.self, from: Data("{}".utf8))
        #expect(!older.cyclePausePending && older.cyclePausedUntil == nil)
    }

    @Test func ageSubtractsOneExceptForTheUpperLimit() {
        #expect(CycleAge(birthYear: 2008, year: 2026)?.years == 17)
        #expect(CycleAge(birthYear: 2007, year: 2026)?.years == 18)
        #expect(CycleAge(birthYear: 1976, year: 2026)?.reachesUpperLimit == true)
        #expect(CycleAge(birthYear: 1977, year: 2026)?.reachesUpperLimit == false)
        #expect(CycleAge(birthYear: nil, year: 2026) == nil)
    }
}
