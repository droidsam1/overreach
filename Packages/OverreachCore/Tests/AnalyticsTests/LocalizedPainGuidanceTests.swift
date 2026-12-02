import Analytics
import Domain
import Foundation
import Testing

@Suite("Localized pain guidance")
struct LocalizedPainGuidanceTests {
    private let calendar = Calendar(identifier: .gregorian)
    private let today = CalendarDay(year: 2026, month: 12, day: 2)

    private func day(_ daysAgo: Int) -> CalendarDay { today.adding(days: -daysAgo, calendar: calendar) }

    private func checkIn(_ daysAgo: Int = 0, _ pain: LocalizedPain?) -> CheckIn {
        CheckIn(day: day(daysAgo), localizedPain: pain)
    }

    private func checkIn(_ pain: LocalizedPain?) -> CheckIn { checkIn(0, pain) }

    private func evaluate(_ pain: LocalizedPain, history: [CheckIn] = []) -> LocalizedPainGuidance.Result? {
        LocalizedPainGuidance.evaluate(today: checkIn(pain), history: history, calendar: calendar)
    }

    private func soreness(_ zone: LocalizedPain.Zone = .thigh) -> LocalizedPain {
        LocalizedPain(zone: zone, side: .both, extent: .diffuse, quality: .dullAche)
    }

    private func focal(_ zone: LocalizedPain.Zone = .knee, severity: Int? = 2) -> LocalizedPain {
        LocalizedPain(
            zone: zone, side: .left, extent: .focal, quality: .sharp, onset: .gradual,
            severityDuringActivity: severity, settledOvernight: true, morningStiffness: false,
            limitsMovement: false, worseThanYesterday: false
        )
    }

    @Test func nothingWithoutTodaysReportOrZone() {
        #expect(LocalizedPainGuidance.evaluate(today: nil, history: [], calendar: calendar) == nil)
        #expect(LocalizedPainGuidance.evaluate(today: checkIn(nil), history: [], calendar: calendar) == nil)
        #expect(evaluate(LocalizedPain(extent: .focal)) == nil)
    }

    @Test func diffuseDullSorenessIsExpected() throws {
        let result = try #require(evaluate(soreness()))
        #expect(result.level == .expectedSoreness)
        #expect(result.episodeDays == 1)
        #expect(result.recentReports == 1)
        #expect(!result.pausesRunning)
        #expect(result.reasons == [.diffuseDullSoreness])
        #expect(result.evidence.key == "localized-pain-guidance")
    }

    @Test func aZoneWithNoOtherAnswerIsReadAsSoreness() throws {
        #expect(try #require(evaluate(LocalizedPain(zone: .shoulder))).level == .expectedSoreness)
    }

    @Test func aFocalSpotWithMildSettledPainOnlyModifiesTheLoad() throws {
        let result = try #require(evaluate(focal()))
        #expect(result.level == .modifyLoad)
        #expect(result.reasons.isEmpty)
        #expect(!result.pausesRunning)
    }

    @Test func sharpDiffusePainStillNeedsFollowUp() throws {
        let pain = LocalizedPain(zone: .elbowWristHand, extent: .diffuse, quality: .sharp)
        #expect(try #require(evaluate(pain)).level == .modifyLoad)
    }

    @Test func severityAtTheToleratedLimitIsTolerated() throws {
        #expect(try #require(evaluate(focal(severity: 3))).level == .modifyLoad)
        let above = try #require(evaluate(focal(severity: 4)))
        #expect(above.level == .modifyAndSeeClinician)
        #expect(above.reasons == [.severityAboveTolerance(4)])
    }

    @Test func eachEscalatorModifiesAndSendsToAClinician() throws {
        var worse = focal()
        worse.worseThanYesterday = true
        var limits = focal()
        limits.limitsMovement = true
        var unsettled = focal()
        unsettled.settledOvernight = false
        let results = try [worse, limits, unsettled].map { try #require(evaluate($0)) }
        #expect(results.map(\.level) == Array(repeating: .modifyAndSeeClinician, count: 3))
        #expect(results.map(\.reasons) == [[.worseThanYesterday], [.limitsMovement], [.notSettledOvernight]])
    }

    @Test func aTightenedToleranceChangesTheLevel() throws {
        let settings = LocalizedPainGuidance.Settings(toleratedSeverity: 1)
        let result = LocalizedPainGuidance.evaluate(
            today: checkIn(focal(severity: 2)), history: [], settings: settings, calendar: calendar
        )
        #expect(try #require(result).level == .modifyAndSeeClinician)
    }

    @Test(arguments: LocalizedPain.RedFlag.allCases)
    func anyRedFlagSendsToAClinicianNow(flag: LocalizedPain.RedFlag) throws {
        var pain = soreness(.shoulder)
        pain.redFlagSet = [flag]
        let result = try #require(evaluate(pain))
        #expect(result.level == .seeClinicianNow)
        #expect(result.reasons == [.redFlag(flag)])
        #expect(!result.pausesRunning)
    }

    @Test func suddenOnsetThatLimitsMovementIsUrgent() throws {
        var pain = focal(.shoulder)
        pain.onset = .suddenDuringSession
        pain.limitsMovement = true
        #expect(try #require(evaluate(pain)).level == .seeClinicianNow)
        pain.limitsMovement = false
        #expect(try #require(evaluate(pain)).level == .modifyLoad)
    }

    @Test func tinglingInTheLowerBackIsUrgentButNotElsewhere() throws {
        let back = LocalizedPain(zone: .lowerBack, quality: .tinglingOrNumb)
        #expect(try #require(evaluate(back)).level == .seeClinicianNow)
        #expect(try #require(evaluate(back)).reasons == [.tinglingInLowerBack])
        let hand = LocalizedPain(zone: .elbowWristHand, quality: .tinglingOrNumb)
        #expect(try #require(evaluate(hand)).level == .modifyLoad)
    }

    @Test func runningPausesForUrgentOrEscalatedLowerLimbPain() throws {
        var bone = focal(.shinCalfAchilles)
        bone.redFlagSet = [.pointOnBone]
        #expect(try #require(evaluate(bone)).pausesRunning)
        var worse = focal(.knee)
        worse.worseThanYesterday = true
        #expect(try #require(evaluate(worse)).pausesRunning)
        worse.zone = .shoulder
        #expect(try #require(evaluate(worse)).pausesRunning == false)
        var upperBone = focal(.neckUpperBack)
        upperBone.redFlagSet = [.pointOnBone]
        #expect(try #require(evaluate(upperBone)).pausesRunning == false)
        #expect(try #require(evaluate(focal(.ankleFoot))).pausesRunning == false)
    }

    @Test(arguments: [(LocalizedPain.Zone.hipGroin, true), (.thigh, true), (.knee, true), (.shinCalfAchilles, true),
                      (.ankleFoot, true), (.lowerBack, false), (.neckUpperBack, false), (.shoulder, false),
                      (.elbowWristHand, false)])
    func lowerLimbZones(zone: LocalizedPain.Zone, isLowerLimb: Bool) {
        #expect(zone.isLowerLimb == isLowerLimb)
    }

    // MARK: - Episodes

    @Test func anEpisodeContinuesAcrossGapsOfUpToThreeDays() throws {
        let history = [checkIn(3, soreness()), checkIn(6, soreness())]
        let result = try #require(evaluate(soreness(), history: history))
        #expect(result.episodeDays == 7)
        #expect(result.recentReports == 3)
    }

    @Test func aGapOfFourDaysStartsANewEpisode() throws {
        let history = [checkIn(4, soreness()), checkIn(5, soreness())]
        let result = try #require(evaluate(soreness(), history: history))
        #expect(result.episodeDays == 1)
        #expect(result.recentReports == 3)
    }

    @Test func otherZonesAndDaysWithoutPainAreIgnored() throws {
        let history = [checkIn(1, soreness(.shoulder)), checkIn(2, nil), checkIn(3, soreness(.shoulder))]
        let result = try #require(evaluate(soreness(.thigh), history: history))
        #expect(result.episodeDays == 1)
        #expect(result.recentReports == 1)
    }

    @Test func todayInHistoryIsNotCountedTwiceAndLaterDaysAreIgnored() throws {
        let history = [checkIn(0, soreness()), CheckIn(day: today.adding(days: 1, calendar: calendar),
                                                       localizedPain: soreness())]
        let result = try #require(evaluate(soreness(), history: history))
        #expect(result.recentReports == 1)
        #expect(result.episodeDays == 1)
    }

    @Test func theWindowCoversThirtyDaysTodayIncluded() throws {
        let inside = try #require(evaluate(soreness(), history: [checkIn(29, soreness())]))
        #expect(inside.recentReports == 2)
        let outside = try #require(evaluate(soreness(), history: [checkIn(30, soreness())]))
        #expect(outside.recentReports == 1)
    }

    @Test func diffuseSorenessThatLastsAWeekEscalates() throws {
        let history = (1...6).map { checkIn($0, soreness()) }
        let result = try #require(evaluate(soreness(), history: history))
        #expect(result.episodeDays == 7)
        #expect(result.level == .modifyAndSeeClinician)
        #expect(result.reasons == [.longEpisode(days: 7)])
        #expect(!result.pausesRunning)
        let sixDays = try #require(evaluate(soreness(), history: (1...5).map { checkIn($0, soreness()) }))
        #expect(sixDays.level == .expectedSoreness)
    }

    @Test func aLongEpisodeOrRecurrenceAloneDoesNotPauseRunning() throws {
        let weekLong = [checkIn(2, focal()), checkIn(4, focal()), checkIn(6, focal())]
        let long = try #require(evaluate(focal(.knee), history: weekLong))
        #expect(long.level == .modifyAndSeeClinician)
        #expect(!long.pausesRunning)
        let separate = [checkIn(10, focal(.knee)), checkIn(20, focal(.knee))]
        let recurring = try #require(evaluate(focal(.knee), history: separate))
        #expect(recurring.level == .modifyAndSeeClinician)
        #expect(!recurring.pausesRunning)
        var unsettled = focal(.knee)
        unsettled.settledOvernight = false
        #expect(try #require(evaluate(unsettled)).pausesRunning)
        #expect(try #require(evaluate(focal(.knee, severity: 5))).pausesRunning)
    }

    @Test func onlyUrgentRedFlagsNeedCareToday() throws {
        let urgent: Set<LocalizedPain.RedFlag> = [
            .saddleNumbnessOrBladderChange, .darkUrineAfterSevereSoreness, .cannotBearWeight, .feverWithJointPain,
        ]
        for flag in LocalizedPain.RedFlag.allCases {
            var pain = soreness(.lowerBack)
            pain.redFlagSet = [flag]
            let result = try #require(evaluate(pain))
            #expect(result.level == .seeClinicianNow)
            #expect(result.needsCareToday == urgent.contains(flag))
        }
        #expect(try #require(evaluate(focal())).needsCareToday == false)
    }

    @Test func aFocalEpisodeOfAWeekEscalates() throws {
        let history = [checkIn(2, focal()), checkIn(4, focal()), checkIn(6, focal())]
        let result = try #require(evaluate(focal(), history: history))
        #expect(result.level == .modifyAndSeeClinician)
        #expect(result.reasons.contains(.longEpisode(days: 7)))
    }

    @Test func recurrenceOverSeparateEpisodesEscalates() throws {
        let history = [checkIn(10, focal()), checkIn(20, focal())]
        let result = try #require(evaluate(focal(), history: history))
        #expect(result.recentReports == 3)
        #expect(result.episodeDays == 1)
        #expect(result.level == .modifyAndSeeClinician)
        #expect(result.reasons == [.recurrence(reports: 3)])
    }

    @Test func twoSeparateReportsAreNotYetRecurrence() throws {
        let result = try #require(evaluate(focal(), history: [checkIn(10, focal())]))
        #expect(result.level == .modifyLoad)
    }

    @Test func threeReportsInOneEpisodeAreNotRecurrence() throws {
        let history = [checkIn(1, focal()), checkIn(2, focal())]
        let result = try #require(evaluate(focal(), history: history))
        #expect(result.recentReports == 3)
        #expect(result.level == .modifyLoad)
    }

    @Test func episodeDaysCountAcrossAMonthBoundary() throws {
        let todayInJanuary = CalendarDay(year: 2027, month: 1, day: 2)
        let earlier = CheckIn(day: CalendarDay(year: 2026, month: 12, day: 30), localizedPain: soreness())
        let result = LocalizedPainGuidance.evaluate(
            today: CheckIn(day: todayInJanuary, localizedPain: soreness()), history: [earlier], calendar: calendar
        )
        #expect(try #require(result).episodeDays == 4)
    }
}
