import AIExchange
import Domain
import Foundation
import Testing

@Suite("AI coaching: athlete analysis")
struct AthleteAnalysisTests {
    private typealias Fixture = AthleteAnalysisFixture

    private func analysis(
        asOf: CalendarDay = Fixture.lastDay, pack: ContextPack? = nil, shared: Set<ContextMetricGroup>? = nil
    ) throws -> AthleteAnalysis {
        AthleteAnalysisBuilder.build(
            try pack ?? Fixture.pack(), asOf: asOf, calendar: Fixture.calendar, sharedGroups: shared
        )
    }

    private func window(_ analysis: AthleteAnalysis, weeks: Int) throws -> AthleteAnalysis.Window {
        try #require(analysis.windows.first { $0.weeks == weeks })
    }

    @Test func countsTheReferenceWeeksAndLeavesUncoveredWeeksUnknown() throws {
        let analysis = try analysis(asOf: Fixture.referenceDay)
        #expect(analysis.weeks.count == 24)
        #expect(analysis.weekStart == "monday")
        #expect(analysis.timeZone == "UTC")
        let observed = analysis.weeks.suffix(6)
        #expect(observed.map(\.strengthSessions) == [2, 3, 2, 2, 3, 2])
        #expect(observed.map(\.runs) == [0, 1, 2, 1, 0, 2])
        #expect(observed.first?.start == "2026-11-23")
        #expect(analysis.weeks.prefix(18).allSatisfy { $0.strengthSessions == nil && $0.coveredDays == 0 })

        let longest = try window(analysis, weeks: 24)
        #expect(longest.coverage.completeWeeks == 6)
        #expect(longest.coverage.uncoveredWeeks == 18)
        #expect(longest.strength.sessionsPerWeek.weeks == 6)
        #expect(longest.strength.sessionsPerWeek.total == 14)
        #expect(longest.running.runsPerWeek.zeroWeeks == 2)
        #expect(longest.running.duplicatesRemoved == 1)
        #expect(longest.missing.contains(.init(key: "coverage", reason: "notInContext", count: 18)))
    }

    @Test func keepsZeroTravelWeeksAndLeavesThePartialWeekOutOfRates() throws {
        let analysis = try analysis()
        let travel = try #require(analysis.weeks.first { $0.start == Fixture.travelWeek.description })
        #expect(travel.strengthSessions == 0)
        #expect(travel.runs == 0)
        #expect(travel.partial == false)
        let current = try #require(analysis.weeks.last)
        #expect(current.partial)
        #expect(current.coveredDays == 3)
        #expect(current.end == "2027-01-27")
        #expect(current.strengthSessions == 1)

        let month = try window(analysis, weeks: 4)
        #expect(month.from == "2027-01-04")
        #expect(month.coverage.completeWeeks == 3)
        #expect(month.coverage.partialWeeks == 1)
        #expect(month.strength.sessions == 5)
        #expect(month.strength.sessionsPerWeek == .init(
            total: 4, weeks: 3, perWeek: 1.33, minimum: 0, maximum: 2, zeroWeeks: 1
        ))
    }

    @Test func distinguishesActivitiesFromTrainingDays() throws {
        let week = try #require(try analysis().weeks.first { $0.start == "2027-01-11" })
        #expect(week.strengthSessions == 2)
        #expect(week.runs == 1)
        #expect(week.activities == 3)
        #expect(week.trainingDays == 2)
    }

    @Test func separatesPlannedFromActualAndNeverCountsOptionalRunsAsMissed() throws {
        let analysis = try analysis()
        let week = try #require(analysis.weeks.first { $0.start == "2027-01-11" })
        #expect(week.planned == .init(
            requiredStrengthSessions: 2, maximumStrengthSessions: 3, requiredRuns: 1, optionalRuns: 1,
            completedRequiredRuns: 1, completedOptionalRuns: 0
        ))
        #expect(analysis.weeks.first { $0.start == "2026-12-28" }?.planned == nil)
        let plan = try #require(analysis.plan)
        #expect(plan.activeBlock?.name == "Sample block")
        #expect(plan.goal?.running?.continuous == true)
        #expect(plan.goal?.runningSchedule == nil)
        #expect(plan.upcomingRuns?.map(\.day) == ["2027-01-29"])
    }

    @Test func pairsWatchCopiesWithLoggedSessionsAndKeepsUnloggedRecordingsApart() throws {
        let analysis = try analysis()
        let all = try window(analysis, weeks: 24)
        #expect(all.strength.sessions == 19)
        #expect(all.strength.watchMatchedSessions == 1)
        // The Apple Health copy joins the paired session; only the hotel gym recording stays unmatched.
        #expect(all.strength.watchUnmatchedRecordings == 1)
        let travel = try #require(analysis.weeks.first { $0.start == Fixture.travelWeek.description })
        #expect(travel.strengthSessions == 0)
    }

    @Test func separatesWarmupsWorkingSetsRPECoverageAndMuscleContributions() throws {
        let reference = try window(try analysis(asOf: Fixture.referenceDay), weeks: 8)
        // 14 sessions × (3 squat + 3 bench) working sets, plus 1 set of the unknown exercise.
        #expect(reference.strength.workingSets == 85)
        #expect(reference.strength.warmupSets == 14)
        #expect(reference.strength.workingSetsWithRPE == 70)
        #expect(reference.missing.contains(.init(key: "rpe", reason: "notRecorded", count: 15)))

        let quads = try #require(reference.muscles.first { $0.muscle == "quadriceps" })
        #expect(quads.directSets == 42)
        #expect(quads.fractionalSets == 0)
        #expect(quads.effectiveSetsPerWeek == 7)
        #expect(quads.evidenceKey == "effective-set-threshold")
        let glutes = try #require(reference.muscles.first { $0.muscle == "glutes" })
        #expect(glutes.directSets == 0)
        #expect(glutes.fractionalSets == 21)

        let unknown = try #require(reference.exercises.first { $0.unmapped == true })
        #expect(unknown.exercise == "Unknown exercise")
        #expect(reference.missing.contains(.init(key: "muscleMapping", reason: "notRecorded", count: 1)))

        let squat = try #require(reference.exercises.first { $0.exercise == "Sample Squat" })
        // The app's estimate counts reps in reserve from RPE: 80 kg × 5 at RPE 8 is 80 × (1 + 7 / 30).
        #expect(squat.exposures == 14)
        #expect(squat.warmupSets == 14)
        #expect(squat.firstEstimatedOneRepMax == .init(date: "2026-11-23", kg: 98.7))
        #expect(squat.lastEstimatedOneRepMax == .init(date: "2026-12-31", kg: 138.8))
        #expect(squat.evidenceKey == "e1rm-estimation")
    }

    @Test func separatesTotalDistanceFromContinuousRunning() throws {
        let running = try window(try analysis(), weeks: 12).running
        #expect(running.runs == 8)
        #expect(running.distanceMeters == 32_800)
        #expect(running.longestRunMeters == 4_800)
        #expect(running.runsWithRunWalk == 1)
        #expect(running.runningDistanceMeters == 4_200)
        #expect(running.walkingDistanceMeters == 600)
        #expect(running.longestContinuousRunMeters == 1_500)
        #expect(running.longestContinuousRunDate == "2027-01-02")
        #expect(running.runsWithoutContinuityData == 7)
        #expect(running.sources == ["appleHealth", "garmin"])
    }

    @Test func keepsHRVStatisticsApartAndReportsMissingDays() throws {
        let recovery = try #require(try window(try analysis(), weeks: 4).recovery)
        #expect(recovery.hrv.map(\.metric) == ["rmssd", "sdnn"])
        let rmssd = try #require(recovery.hrv.first)
        #expect(rmssd.trend.windowDays == 24)
        #expect(rmssd.trend.days == 22)
        #expect(rmssd.evidenceKey == "hrv-metric-type")
        #expect(recovery.hrv.last?.trend.mean == 40)
        #expect(recovery.sleepSeconds?.days == 22)
        #expect(recovery.sources == ["appleHealth", "garmin"])
    }

    @Test func summarisesPainAnswersAndUnansweredRuns() throws {
        let pain = try #require(try window(try analysis(), weeks: 12).pain)
        #expect(pain.runsWithAnswers == 1)
        #expect(pain.runsWithoutAnswers == 7)
        #expect(pain.maximumSeverityAfter == 3)
        #expect(pain.notSettledByMorning == 1)
        #expect(pain.checkInsWithLocalizedPain == 1)
        #expect(pain.checkInsWithRedFlags == 0)
    }

    @Test func keepsPainAnsweredOnlyOnTheDroppedCopyOfARun() throws {
        var pack = try Fixture.pack()
        let copied = Fixture.day(week: 2, weekday: 1).description
        let index = try #require(pack.runs.firstIndex { $0.date == copied && $0.source == "appleHealth" })
        pack.runs[index].pain = try Fixture.decode(#"{"severityDuring":6,"settledByMorning":false}"#)
        let pain = try #require(try window(try analysis(pack: pack), weeks: 12).pain)
        #expect(pain.runsWithAnswers == 2)
        #expect(pain.runsWithoutAnswers == 6)
        #expect(pain.maximumSeverityDuring == 6)
        #expect(pain.notSettledByMorning == 2)
    }

    @Test func combinesTheAnswersOfBothCopiesKeepingTheWorst() throws {
        var pack = try Fixture.pack()
        let copied = Fixture.day(week: 2, weekday: 1).description
        for index in pack.runs.indices where pack.runs[index].date == copied {
            pack.runs[index].pain = try Fixture.decode(
                pack.runs[index].source == "garmin"
                    ? #"{"severityDuring":1,"severityAfter":5,"settledByMorning":true}"#
                    : #"{"severityDuring":4,"settledByMorning":false}"#
            )
        }
        let pain = try #require(try window(try analysis(pack: pack), weeks: 12).pain)
        #expect(pain.runsWithAnswers == 2)
        #expect(pain.maximumSeverityDuring == 4)
        #expect(pain.maximumSeverityAfter == 5)
        #expect(pain.notSettledByMorning == 2)
    }

    @Test func leavesRestDaysAndPostponedRunsOutOfPlannedRuns() throws {
        var pack = try Fixture.pack()
        pack.athlete.goal?.runningSchedule?.append(contentsOf: [
            try Fixture.decode(#"{"day":"2027-01-12","purpose":"rest"}"#),
            try Fixture.decode(#"{"day":"2027-01-14","purpose":"easy","postponed":true}"#),
        ])
        let week = try #require(try analysis(pack: pack).weeks.first { $0.start == "2027-01-11" })
        #expect(week.planned?.requiredRuns == 1)
        #expect(week.planned?.completedRequiredRuns == 1)
        #expect(week.planned?.optionalRuns == 1)
    }

    @Test func respectsTheSharedSelection() throws {
        let shared: Set<ContextMetricGroup> = [.sleep, .load]
        let pack = try Fixture.pack().selectingMetrics(shared, cycle: false)
        let month = try window(try analysis(pack: pack, shared: shared), weeks: 4)
        #expect(month.pain == nil)
        #expect(month.recovery?.hrv.isEmpty == true)
        #expect(month.recovery?.restingHeartRate == nil)
        #expect(month.recovery?.sleepSeconds != nil)
        #expect(month.missing.contains(.init(key: "hrv", reason: "notShared", count: nil)))
        #expect(month.missing.contains(.init(key: "pain", reason: "notShared", count: nil)))
        #expect(month.missing.contains(.init(key: "steps", reason: "notShared", count: nil)))

        let unknown = try window(try analysis(pack: pack), weeks: 4)
        #expect(unknown.missing.contains(.init(key: "hrv", reason: "absent", count: nil)))
    }

    @Test func leavesOutNotesNamesAndRawRecords() throws {
        let text = try #require(String(data: try AthleteAnalysisMessage.json(try analysis()), encoding: .utf8))
        #expect(!text.contains(Fixture.privateNote))
        #expect(!text.contains("Sample session"))
        #expect(!text.contains("startedAt"))
        #expect(!text.contains("fixture-"))
    }

    @Test func givesTheSameBytesEveryTimeAndRoundTrips() throws {
        let first = try AthleteAnalysisMessage.json(try analysis())
        let second = try AthleteAnalysisMessage.json(try analysis())
        #expect(first == second)
        #expect(try AthleteAnalysisMessage.decode(first) == analysis())
    }

    /// The documented example is this fixture's four-week window, byte for byte.
    @Test func matchesTheDocumentedExample() throws {
        let analysis = try analysis()
        var example = analysis
        example.weeks = Array(analysis.weeks.suffix(4))
        example.windows = [try window(analysis, weeks: 4)]
        let data = try AthleteAnalysisMessage.json(example, prettyPrinted: true)
        let json = try #require(String(data: data, encoding: .utf8)) + "\n"
        let url = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("docs/examples/overreach.analysis.v1.json")
        if ProcessInfo.processInfo.environment["OVERREACH_UPDATE_EXAMPLES"] == "1" {
            try json.write(to: url, atomically: true, encoding: .utf8)
        }
        #expect(try String(contentsOf: url, encoding: .utf8) == json)
    }
}
