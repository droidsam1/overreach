import Analytics
import Domain
import Foundation
import Testing

@Suite
struct RunLiftPairingComparisonTests {
    typealias Comparison = RunLiftPairingComparison

    private func group(
        _ result: Comparison.Result, _ order: Comparison.Order, _ runType: Comparison.RunType
    ) throws -> Comparison.GroupResult {
        try #require(result.groups.first { $0.group.kind.order == order && $0.group.kind.runType == runType })
    }

    /// The boundary fixture: equal spacing, a tolerated pairing beside one with lower output.
    @Test func separatesOrderAndRunTypeAtEqualSpacing() throws {
        let result = PairingFixture.standard().evaluate()
        let hard = try group(result, .runThenLift, .hard)
        let easy = try group(result, .runThenLift, .easy)
        let reversed = try group(result, .liftThenRun, .easy)

        #expect(hard.group.interval == .threeToTwentyFourHours)
        #expect(easy.group.interval == hard.group.interval)
        #expect(hard.group.sameDay && easy.group.sameDay && reversed.group.sameDay)
        #expect(hard.pairs == 4)
        #expect(hard.pattern == .lowerOutput)
        #expect(hard.differences.median == -2)
        #expect(!hard.isRepeatedlyTolerated)
        #expect(easy.pattern == .similarOutput)
        #expect(easy.isRepeatedlyTolerated)
        #expect(reversed.group.kind.outcome == .run(protocolName: "easy 30"))
        #expect(reversed.group.kind.legDemand == .moderate)
        #expect(reversed.isRepeatedlyTolerated)
        #expect(result.missingIntervals.isEmpty)
    }

    @Test func showsASlowerRunAfterSquatsAtTheSameEffort() throws {
        let result = PairingFixture.standard(runAfterSquatMeters: 5_700).evaluate()
        let reversed = try group(result, .liftThenRun, .easy)
        #expect(reversed.pattern == .lowerOutput)
        #expect(abs((reversed.differences.median ?? 0) + 5) < 0.000_1)
    }

    @Test func higherEffortForTheSameRepsIsNotTolerated() throws {
        var fixture = PairingFixture()
        for cycle in 0..<3 {
            fixture.addLift(day: cycle * 9, hour: 15)
            fixture.addHardRun("hard-\(cycle)", day: cycle * 9 + 4, hour: 8)
            fixture.addLift(day: cycle * 9 + 4, hour: 15, rpe: 9)
        }
        let hard = try group(fixture.evaluate(), .runThenLift, .hard)
        #expect(hard.pattern == .similarOutput)
        #expect(hard.effortDifferences.median == 2)
        #expect(!hard.isRepeatedlyTolerated)
        // The harder effort does not move the measured lift into the heavy group.
        #expect(hard.group.kind.legDemand == .moderate)
    }

    @Test func twoPairsAreNotRepeatedEvidence() throws {
        var fixture = PairingFixture()
        for cycle in 0..<2 {
            fixture.addLift(day: cycle * 9, hour: 15)
            fixture.addHardRun("hard-\(cycle)", day: cycle * 9 + 4, hour: 8)
            fixture.addLift(day: cycle * 9 + 4, hour: 15)
        }
        let hard = try group(fixture.evaluate(), .runThenLift, .hard)
        #expect(hard.pairs == 2)
        #expect(hard.pattern == .insufficient)
        #expect(!hard.isRepeatedlyTolerated)
    }

    @Test(arguments: [
        // Gap from the end of a 30 minute run to the start of the lift.
        (2.99, Comparison.Interval.underThreeHours), (3, .threeToTwentyFourHours),
        (23.99, .threeToTwentyFourHours), (24, .oneToTwoDays), (48, .oneToTwoDays),
    ])
    func binsTheGapInHours(gap: Double, interval: Comparison.Interval) {
        var fixture = PairingFixture()
        fixture.addHardRun("hard", day: 5, hour: 8)
        fixture.addLift(day: 5, hour: 8.5 + gap)
        #expect(fixture.evaluate().groups.map(\.group.interval) == [interval])
    }

    @Test func aRunMoreThanTwoDaysBeforeLeavesTheLiftAlone() {
        var fixture = PairingFixture()
        fixture.addHardRun("hard", day: 5, hour: 8)
        fixture.addLift(day: 7, hour: 8.6)
        #expect(fixture.evaluate().groups.isEmpty)
    }

    @Test func keepsMissingEndTimesOutOfTheHourBins() throws {
        var fixture = PairingFixture()
        fixture.addLift(day: 5, hour: 8, ended: false)
        fixture.addRun("warm-a", day: -6, hour: 7)
        fixture.addRun("warm-b", day: -3, hour: 7)
        fixture.addRun("after", day: 5, hour: 15)
        let result = fixture.evaluate()
        #expect(result.groups.isEmpty)
        let missing = try #require(result.missingIntervals.first)
        #expect(missing.kind.order == .liftThenRun)
        #expect(result.missingIntervals.count == 1)
    }

    @Test(arguments: ["size" as String?, nil])
    func rejectsUnmatchedAndUnknownGoals(goal: String?) throws {
        var fixture = PairingFixture()
        fixture.addHardRun("hard", day: 5, hour: 8)
        fixture.addLift(day: 5, hour: 15, goal: goal)
        fixture.addLift(day: 12, hour: 15)
        let result = fixture.evaluate()
        #expect(result.groups.allSatisfy { $0.pairs == 0 })
        #expect(result.exclusions[.goal] == (goal == nil ? 1 : nil))
        #expect(result.exclusions[.unmatched] == (goal == nil ? 1 : 2))
    }

    @Test func rejectsARunWithADifferentGoal() throws {
        var fixture = PairingFixture()
        fixture.addRun("warm-a", day: -6, hour: 7)
        fixture.addRun("warm-b", day: -3, hour: 7)
        fixture.addLift(day: 5, hour: 8)
        fixture.addRun("after", day: 5, hour: 15, goal: "race")
        fixture.addRun("alone", day: 10, hour: 15)
        let reversed = try group(fixture.evaluate(), .liftThenRun, .easy)
        #expect(reversed.pairs == 0)
        #expect(reversed.unmatched == 1)
    }

    @Test func preservesSymptomsAndKeepsThemOutOfTheDifferences() throws {
        var fixture = PairingFixture.standard(afterHardReps: 8)
        let run = try #require(fixture.runs.first { $0.id == "hard-0" })
        var pain = RunPainReport(run)
        pain.painDuring = true
        fixture.painReports = [pain]
        let day = CalendarDay(fixture.date(18 + PairingFixture.hardThenSquat + 1, 8), calendar: fixture.calendar)
        fixture.checkIns = [CheckIn(day: day, soreness: 3)]

        let hard = try group(fixture.evaluate(), .runThenLift, .hard)

        #expect(hard.symptomatic.map(\.symptoms) == [[.pain], [.soreness]])
        #expect(hard.pairs == 2)
        #expect(!hard.isRepeatedlyTolerated)
    }

    @Test func symptomsSurviveAnIneligibleSession() throws {
        var fixture = PairingFixture()
        fixture.addHardRun("hard", day: 5, hour: 8)
        fixture.addLift(day: 5, hour: 15, eligible: false)
        let day = CalendarDay(fixture.date(5, 15), calendar: fixture.calendar)
        fixture.checkIns = [CheckIn(day: day, isSick: true)]
        let hard = try group(fixture.evaluate(), .runThenLift, .hard)
        #expect(hard.symptomatic.map(\.symptoms) == [[.illness]])
    }

    @Test func keepsPainReportedOnAnEarlierStartingCopy() throws {
        var fixture = PairingFixture.standard(afterHardReps: 8)
        let copy = try #require(fixture.healthCopy(of: "hard-0"))
        fixture.runs.append(copy)
        var pain = RunPainReport(copy)
        pain.painDuring = true
        fixture.painReports = [pain]

        let hard = try group(fixture.evaluate(), .runThenLift, .hard)

        #expect(hard.symptomatic.map(\.symptoms) == [[.pain]])
        #expect(!hard.isRepeatedlyTolerated)
    }

    @Test func countsATwoSourceRunOnceAndKeepsItsCopyPain() throws {
        var fixture = PairingFixture.standard()
        let copy = try #require(fixture.healthCopy(of: "after-0"))
        fixture.runs.append(copy)
        fixture.measuredRuns.append(.init(goal: "base", observation: .init(
            run: copy, report: RunEffortReport(copy), context: nil, contextEligible: true,
            temperatureCelsius: 12, readings: []
        )))
        var pain = RunPainReport(copy)
        pain.painDuring = true
        fixture.painReports = [pain]

        let result = fixture.evaluate()

        #expect(result.exclusions[.run(.duplicate)] == 1)
        #expect(try group(result, .liftThenRun, .easy).symptomatic.map(\.symptoms) == [[.pain]])
        // The lift earlier that day shares the report; the run itself is listed only in its group.
        #expect(!result.otherSymptomatic.contains { $0.outcome == .run(protocolName: "easy 30") })
    }

    @Test func aShortenedSessionKeepsItsPrescribedLegDemand() throws {
        var fixture = PairingFixture()
        fixture.addHardRun("hard", day: 5, hour: 8)
        fixture.addLift(day: 5, hour: 15, prescribedSets: 8, performedSets: 3)
        let hard = try group(fixture.evaluate(), .runThenLift, .hard)
        #expect(hard.group.kind.legDemand == .heavy)
    }

    /// Effort recorded on the first of three paired lifts, or on none.
    @Test(arguments: [0, 1, 2, 3])
    func aLiftIsToleratedOnlyWithEnoughRecordedEffort(rated: Int) throws {
        var fixture = PairingFixture()
        for cycle in 0..<3 {
            fixture.addLift(day: cycle * 9, hour: 15)
            fixture.addHardRun("hard-\(cycle)", day: cycle * 9 + 4, hour: 8)
            fixture.addLift(day: cycle * 9 + 4, hour: 15, rpe: cycle < rated ? 7 : nil)
        }
        let hard = try group(fixture.evaluate(), .runThenLift, .hard)
        #expect(hard.pattern == .similarOutput)
        #expect(hard.effortDifferences.count == rated)
        #expect(hard.isRepeatedlyTolerated == (rated == 3))
    }

    @Test func aRunWithoutElapsedTimeHasNoKnownGap() throws {
        var fixture = PairingFixture()
        fixture.addHardRun("hard", day: 5, hour: 8)
        fixture.runs[0].elapsedSeconds = nil
        fixture.addLift(day: 5, hour: 15)
        let result = fixture.evaluate()
        #expect(result.groups.isEmpty)
        #expect(result.missingIntervals.map(\.kind.order) == [.runThenLift])
    }

    @Test func aSinglePairingNeedsHistoryCoveringTheWindow() {
        var fixture = PairingFixture()
        fixture.addHardRun("hard", day: 5, hour: 8)
        fixture.addLift(day: 5, hour: 15)
        let result = fixture.evaluate(coveredSinceDay: 4)
        #expect(result.groups.isEmpty)
        #expect(result.exclusions[.coverage] == 1)
    }

    /// Three tolerated hard run then squat pairings, followed by one that each test spoils.
    private func toleratedThenHardRun() throws -> PairingFixture {
        var fixture = PairingFixture()
        for cycle in 0..<3 {
            fixture.addLift(day: cycle * 9, hour: 15)
            fixture.addHardRun("hard-\(cycle)", day: cycle * 9 + 4, hour: 8)
            fixture.addLift(day: cycle * 9 + 4, hour: 15)
        }
        #expect(try group(fixture.evaluate(), .runThenLift, .hard).isRepeatedlyTolerated)
        fixture.addHardRun("hard-3", day: 40, hour: 8)
        return fixture
    }

    private func stillTolerated(_ fixture: PairingFixture) -> Bool {
        fixture.evaluate().groups.contains(where: \.isRepeatedlyTolerated)
    }

    @Test(arguments: [
        "reducedPrescription", "liftedLess", "lighterLaterSets", "skippedSets", "fewerPrescribedSets",
        "ineligible", "unknownGoal", "missingEndOfRun",
    ])
    func aPairingThatFellShortOrCannotBeComparedIsNotTolerated(change: String) throws {
        var fixture = try toleratedThenHardRun()
        switch change {
        case "reducedPrescription": fixture.addLift(day: 40, hour: 15, load: 80)
        case "liftedLess": fixture.addLift(day: 40, hour: 15, performedLoad: 80)
        case "lighterLaterSets": fixture.addLift(day: 40, hour: 15, laterReps: 5)
        case "skippedSets": fixture.addLift(day: 40, hour: 15, performedSets: 2)
        case "fewerPrescribedSets": fixture.addLift(day: 40, hour: 15, prescribedSets: 2, performedSets: 2)
        case "ineligible": fixture.addLift(day: 40, hour: 15, eligible: false)
        case "unknownGoal": fixture.addLift(day: 40, hour: 15, goal: nil)
        default:
            fixture.runs[fixture.runs.count - 1].elapsedSeconds = nil
            fixture.addLift(day: 40, hour: 15)
        }
        fixture.addLift(day: 45, hour: 15)
        #expect(!stillTolerated(fixture))
    }

    @Test func symptomsOnAnUnplacedSessionCountAgainstThePairing() throws {
        var fixture = try toleratedThenHardRun()
        fixture.addHardRun("again", day: 39, hour: 8)
        fixture.addLift(day: 40, hour: 15)
        fixture.checkIns = [CheckIn(day: CalendarDay(fixture.date(40, 8), calendar: fixture.calendar), isSick: true)]
        #expect(fixture.evaluate().exclusions[.competing] == 1)
        #expect(!stillTolerated(fixture))
    }

    @Test(arguments: [
        (CheckIn.LegResponse.heavy, RunLiftPairingComparison.Symptom.heavyOrLimitedLegs),
        (.limited, .heavyOrLimitedLegs),
    ])
    func readsSymptomsReportedOnlyBetweenTheSessions(
        legs: CheckIn.LegResponse, symptom: RunLiftPairingComparison.Symptom
    ) throws {
        var fixture = try toleratedThenHardRun()
        fixture.addLift(day: 42, hour: 8)
        let between = CalendarDay(fixture.date(41, 8), calendar: fixture.calendar)
        fixture.checkIns = [CheckIn(day: between, isSick: true, legResponse: legs)]
        let result = fixture.evaluate()
        let spoiled = try #require(result.groups.first { !$0.symptomatic.isEmpty })
        #expect(spoiled.group.interval == .oneToTwoDays)
        #expect(spoiled.symptomatic.map(\.symptoms) == [[.illness, symptom]])
    }

    @Test func readsBetweenDaySymptomsOfAPairingWithoutAnInterval() throws {
        var fixture = PairingFixture()
        fixture.addHardRun("hard", day: 5, hour: 8)
        fixture.runs[0].elapsedSeconds = nil
        fixture.addLift(day: 7, hour: 7)
        let between = CalendarDay(fixture.date(6, 8), calendar: fixture.calendar)
        fixture.checkIns = [CheckIn(day: between, exerciseWarningSigns: true)]
        #expect(fixture.evaluate().missingIntervals.map(\.symptoms) == [[.warningSigns]])
    }

    @Test func aTargetLoweredByEffortStillComparesWithTheSessionDoneAlone() throws {
        var fixture = PairingFixture()
        for cycle in 0..<4 {
            fixture.addLift(day: cycle * 9, hour: 15, prescribedSets: 8, performedSets: 8)
            fixture.addHardRun("hard-\(cycle)", day: cycle * 9 + 4, hour: 8)
            fixture.addLift(
                day: cycle * 9 + 4, hour: 15, reps: 6, rpe: 9, prescribedSets: 8, performedSets: 8, adjustedLoad: 90
            )
        }
        let hard = try group(fixture.evaluate(), .runThenLift, .hard)
        #expect(hard.pairs == 4)
        #expect(hard.pattern == .lowerOutput)
        #expect(hard.differences.median == -2)
        #expect(hard.group.kind.legDemand == .heavy)
        #expect(hard.shortOfPrescription == 4)
    }

    @Test func abstainsWhenWhatCameBeforeIsUnknownOrAmbiguous() {
        var fixture = PairingFixture()
        fixture.addLift(day: 5, hour: 15)
        #expect(fixture.evaluate(coveredSinceDay: nil).exclusions[.coverage] == 1)
        #expect(fixture.evaluate(coveredSinceDay: 4).exclusions[.coverage] == 1)
        fixture.addHardRun("first", day: 4, hour: 8)
        fixture.addHardRun("second", day: 5, hour: 8)
        #expect(fixture.evaluate().exclusions[.competing] == 1)
    }

    @Test func ignoresSessionsAfterTheCutoff() throws {
        let result = PairingFixture.standard().evaluate(throughDay: 2 * 18 - 1)
        #expect(try group(result, .runThenLift, .hard).pairs == 2)
    }
}

extension RunLiftPairingComparisonTests {
    @Test func measuredHardRunsHaveTheSameTypeInBothOrders() throws {
        var fixture = PairingFixture()
        for cycle in 0..<4 {
            let day = cycle * 9 + 2
            let before = "before-hard-\(cycle)"
            let after = "after-hard-\(cycle)"
            fixture.addRun(before, day: day, hour: 8, aerobicEffect: 4.5)
            fixture.purposes.removeValue(forKey: before)
            fixture.addLift(day: day, hour: 15)
            fixture.addLift(day: day + 4, hour: 8)
            fixture.addRun(after, day: day + 4, hour: 15, aerobicEffect: 4.5)
            fixture.purposes.removeValue(forKey: after)
            fixture.addRun("alone-\(cycle)", day: day + 7, hour: 15)
        }
        let result = fixture.evaluate()
        #expect(try group(result, .runThenLift, .hard).group.kind.runType == .hard)
        #expect(try group(result, .liftThenRun, .hard).group.kind.runType == .hard)
    }
    @Test func longEasyRunsRemainEasyInBothOrders() throws {
        var fixture = PairingFixture()
        for cycle in 0..<4 {
            let day = cycle * 9 + 2
            fixture.addRun("before-\(cycle)", day: day, hour: 8, duration: 4_000)
            fixture.addLift(day: day, hour: 15)
            fixture.addLift(day: day + 4, hour: 8)
            fixture.addRun("after-\(cycle)", day: day + 4, hour: 15, duration: 4_000)
            fixture.addRun("alone-\(cycle)", day: day + 7, hour: 15)
        }
        let result = fixture.evaluate()
        #expect(try group(result, .runThenLift, .easy).group.kind.runType == .easy)
        #expect(try group(result, .liftThenRun, .easy).group.kind.runType == .easy)
    }
}
