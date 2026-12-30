import Domain
import Fixtures
import Foundation
@testable import PlanPresentation
import Testing

@MainActor
@Suite("Running goal progress")
struct RunningGoalProgressTests {
    private let now = Date(timeIntervalSince1970: 1_790_000_000)
    private let calendar = Calendar(identifier: .gregorian)

    private func linkedRun(
        id: String = "watch", distance: Double = 5_000, duration: Double = 900, daysAgo: Int = 1,
        purpose: PlannedRun.Purpose = .race
    ) -> PlannedRun {
        let start = now.addingTimeInterval(-Double(daysAgo) * 86_400)
        let activity = RunActivity(id: id, source: .garmin, startedAt: start, durationSeconds: duration,
                                   distanceMeters: distance)
        return PlannedRun(day: CalendarDay(start, calendar: calendar), purpose: purpose,
                          completion: PlannedRunCompletion(activity))
    }

    private func model(entries: [PlannedRun], goal: RunningGoal,
                       diagnostics: any DiagnosticSink = DiscardingDiagnosticJournal()
    ) async throws -> (PlanModel, TestStore) {
        var trainingGoal = TrainingGoal(kind: .hybrid, running: goal)
        trainingGoal.setRunningSchedule(entries)
        let store = TestStore()
        try await store.save(AthleteProfile(goal: trainingGoal))
        let fixedNow = now
        let model = PlanModel(profiles: store, workouts: store, exercises: store, progression: store,
                              clock: { fixedNow }, calendar: calendar,
                              diagnostics: diagnostics)
        await model.load()
        return (model, store)
    }

    @Test func noRunningGoalHasNoPathway() async {
        let store = TestStore()
        let model = PlanModel(profiles: store, workouts: store, exercises: store, progression: store)
        await model.load()
        #expect(model.runningGoalPathway == nil)
    }

    @Test func completionPathwayUsesCurrentSchedule() throws {
        let running = RunningGoal(distanceMeters: 10_000)
        var goal = TrainingGoal(kind: .hybrid, running: running)
        let today = CalendarDay(now, calendar: calendar)
        let next = today.adding(days: 3, calendar: calendar)
        let later = next.adding(days: 2, calendar: calendar)
        let linked = linkedRun()
        goal.setRunningSchedule([linked, PlannedRun(day: today, purpose: .rest), PlannedRun(day: next, purpose: .easy)])
        let progress = RunningGoalProgress(goal: running, schedule: goal.scheduledRuns, calendar: calendar)
        let pathway = RunningGoalPathway(goal: goal, running: running, progress: progress,
                                         runs: [], now: now, calendar: calendar)
        #expect(pathway.latestResult?.contains("5 km") == true)
        #expect(pathway.comparison == "1 linked run with distance recorded")
        #expect(pathway.nextScheduledDay == next)

        goal.setRunningSchedule([linked, PlannedRun(day: later, purpose: .easy)])
        let updated = RunningGoalPathway(goal: goal, running: running, progress: progress,
                                         runs: [], now: now, calendar: calendar)
        #expect(updated.nextScheduledDay == later)
        #expect(updated.nextAction != pathway.nextAction)
    }

    @Test func completionComparisonUsesGoalRelevantMeasurements() {
        let report = linkedRun(id: "first", distance: 4_000, daysAgo: 12)
        let latest = linkedRun(id: "second", distance: 5_000, daysAgo: 3)
        let incomparable = linkedRun(id: "third", distance: 8_000, purpose: .easy)
        let target = CalendarDay(now, calendar: calendar).adding(days: 14, calendar: calendar)

        func pathway(for running: RunningGoal) -> RunningGoalPathway {
            var goal = TrainingGoal(kind: .hybrid, targetDate: target, running: running)
            goal.setRunningSchedule([report, latest, incomparable])
            let progress = RunningGoalProgress(goal: running, schedule: goal.scheduledRuns, calendar: calendar)
            return RunningGoalPathway(goal: goal, running: running, progress: progress,
                                      runs: [], now: now, calendar: calendar)
        }

        let comparable = pathway(for: RunningGoal(distanceMeters: 10_000))
        #expect(comparable.comparison == "Distances in comparable linked runs: 4 km, then 5 km.")
        #expect(comparable.linkedEvidence.count == 2)
        #expect(comparable.linkedEvidence.first?.contains("5 km · Garmin") == true)
        #expect(comparable.linkedEvidence.last?.contains("4 km · Garmin") == true)
        let noContinuity = pathway(for: RunningGoal(distanceMeters: 10_000, requiresContinuousRunning: true))
        #expect(noContinuity.comparison == "3 linked runs with distance recorded")
        #expect(noContinuity.linkedEvidence.isEmpty)
        let noPainReport = pathway(for: RunningGoal(distanceMeters: 10_000, aimsForPainFree: true))
        #expect(noPainReport.comparison == "3 linked runs with distance recorded")
        #expect(noPainReport.linkedEvidence.isEmpty)
    }

    @Test func timePathwayComparesOnlyMeasuredSameSourceRaces() {
        let running = RunningGoal(distanceMeters: 5_000, targetSeconds: 1_200)
        var goal = TrainingGoal(kind: .hybrid, running: running)
        let progress = RunningGoalProgress(goal: running, schedule: [], calendar: calendar)

        func race(
            _ id: String, daysAgo: Int, elapsed: Double, meters: Double = 5_000, source: DataSourceKind = .garmin
        ) -> RunActivity {
            RunActivity(id: id, source: source, startedAt: now.addingTimeInterval(-Double(daysAgo) * 86_400),
                        durationSeconds: elapsed, distanceMeters: meters, elapsedSeconds: elapsed, kind: .race)
        }

        func pathway(_ runs: [RunActivity], goal: TrainingGoal, historyComplete: Bool = true) -> RunningGoalPathway {
            RunningGoalPathway(goal: goal, running: running, progress: progress, runs: runs,
                               now: now, calendar: calendar, historyComplete: historyComplete)
        }

        let first = race("first", daysAgo: 12, elapsed: 1_260)
        let latest = race("latest", daysAgo: 2, elapsed: 1_200)
        let longer = race("longer", daysAgo: 1, elapsed: 1_700, meters: 7_000)
        #expect(pathway([longer], goal: goal).latestResult == "No comparable race result yet.")
        #expect(pathway([first, latest], goal: goal).comparison == "2 comparable races from this source")
        goal.targetDate = CalendarDay(now, calendar: calendar).adding(days: 14, calendar: calendar)
        let otherSource = race("different-source", daysAgo: 4, elapsed: 1_320, source: .appleHealth)
        let improving = pathway([first, latest, longer, otherSource], goal: goal)
        #expect(improving.latestResult?.contains("20:00") == true)
        #expect(improving.comparison == "Latest two of 2 comparable races: 1:00 faster.")
        #expect(improving.raceEvidence.count == 2)
        #expect(improving.raceEvidence.first?.contains("20:00 · Garmin") == true)
        #expect(improving.raceEvidence.last?.contains("21:00 · Garmin") == true)
        let same = race("repeat", daysAgo: 1, elapsed: 1_200)
        let stable = pathway([latest, same], goal: goal)
        #expect(stable.comparison == "Latest two of 2 comparable races: same recorded time.")
        let unavailable = pathway([], goal: goal, historyComplete: false)
        #expect(unavailable.latestResult == "Comparable race results are unavailable.")
        let partial = pathway([latest, same], goal: goal, historyComplete: false)
        #expect(partial.latestResult?.contains("20:00") == true)
        #expect(partial.comparison == "Running history is incomplete.")
        #expect(partial.raceEvidence.count == 1)

        let next = CalendarDay(now, calendar: calendar).adding(days: 2, calendar: calendar)
        goal.setRunningSchedule([PlannedRun(day: next, purpose: .easy)])
        let plannedWithoutBaseline = pathway([], goal: goal)
        #expect(plannedWithoutBaseline.nextScheduledDay == next)
        #expect(plannedWithoutBaseline.nextAction.hasPrefix("You can review your next planned run"))
    }

    @Test func usesTheSameMeasuredRunForDistanceTimeAndPain() async throws {
        let goal = RunningGoal(distanceMeters: 5_000, targetSeconds: 900, aimsForPainFree: true)
        let (model, store) = try await model(entries: [linkedRun()], goal: goal)
        let row = try #require(model.runningGoalProgress?.rows.first)
        #expect(row.summary == "5 km · 15:00")
        #expect(!row.meetsGoal)
        #expect(await model.saveRunningPain(row, during: false, after: nil))
        #expect(model.runningGoalProgress?.rows.first?.meetsGoal == false)
        #expect(await model.saveRunningPain(row, during: false, after: false))
        #expect(model.runningGoalProgress?.rows.first?.meetsGoal == true)

        let profile = try await store.profile()
        let backup = BackupDocument(createdAt: now, profile: profile)
        #expect(try BackupCodec.decode(BackupCodec.encode(backup)).profile == profile)

        #expect(await model.saveRunningPain(row, during: true, after: false))
        #expect(model.runningGoalProgress?.rows.first?.meetsGoal == false)
    }

    @Test func savesSeverityAndNextMorningStatusWithTheLinkedRun() async throws {
        let goal = RunningGoal(distanceMeters: 5_000, aimsForPainFree: true)
        let (model, store) = try await model(entries: [linkedRun()], goal: goal)
        let row = try #require(model.runningGoalProgress?.rows.first)
        #expect(await model.saveRunningPain(row, severityDuring: 2, severityAfter: 3, settledByMorning: true))
        let saved = try #require(try await store.profile().goal?.scheduledRuns.first?.completion)
        #expect(saved.severityDuring == 2 && saved.severityAfter == 3 && saved.settledByMorning == true)
        #expect(saved.painDuring == true && saved.painAfter == true)
        #expect(saved.painReport.isTolerated())
        #expect(model.runningGoalProgress?.rows.first?.painStatus == "Pain up to 3/10, settled by morning")
        #expect(model.runningGoalProgress?.rows.first?.meetsGoal == false)
    }

    @Test func aLongerRunWithOnlyATotalTimeDoesNotSupplyAnUnobservedSplit() throws {
        let goal = RunningGoal(distanceMeters: 5_000, targetSeconds: 900)
        let long = try #require(linkedRun(distance: 8_000, duration: 1_600).completion)
        let short = try #require(linkedRun(distance: 4_999, duration: 890).completion)
        #expect(!goal.isMet(by: long))
        #expect(!goal.isMet(by: short))
        #expect(RunningGoal(distanceMeters: 5_000).isMet(by: long))
    }

    @Test func anOlderLinkHasUnknownDistanceAndPain() throws {
        let legacy = #"{"activityID":"watch","source":"garmin","startedAt":0,"durationSeconds":900}"#
        let result = try JSONDecoder().decode(PlannedRunCompletion.self, from: Data(legacy.utf8))
        #expect(result.distanceMeters == nil)
        #expect(result.painDuring == nil)
        #expect(result.painAfter == nil)
        #expect(!RunningGoal(distanceMeters: 5_000).isMet(by: result))
    }

    @Test func theAthleteCanSayARunWithoutRunWalkDataHadNoWalkBreaks() async throws {
        let goal = RunningGoal(distanceMeters: 5_000, requiresContinuousRunning: true)
        let (model, _) = try await model(entries: [linkedRun()], goal: goal)
        let row = try #require(model.runningGoalProgress?.rows.first)
        #expect(row.asksContinuity && !row.meetsGoal)
        #expect(row.continuityStatus == "Continuous running not recorded")
        #expect(await model.saveRunningPain(row, severityDuring: 0, severityAfter: 0, settledByMorning: nil,
                                            declaredContinuous: true))
        let said = try #require(model.runningGoalProgress?.rows.first)
        #expect(said.meetsGoal && said.continuityStatus == "You said you ran it without walking")
        // A later yes/no answer about pain keeps what the athlete said about walking.
        #expect(await model.saveRunningPain(said, during: false, after: false))
        #expect(model.runningGoalProgress?.rows.first?.meetsGoal == true)
        #expect(await model.saveRunningPain(said, severityDuring: 0, severityAfter: 0, settledByMorning: nil,
                                            declaredContinuous: false))
        #expect(model.runningGoalProgress?.rows.first?.meetsGoal == false)
    }

    @Test func savingAReportForAnUnlinkedRunLeavesTheScheduleAlone() async throws {
        let entry = linkedRun()
        let journal = RunningPlanJournal()
        let (model, store) = try await model(entries: [entry], goal: RunningGoal(distanceMeters: 5_000),
                                             diagnostics: journal)
        let row = try #require(model.runningGoalProgress?.rows.first)
        #expect(await model.removeRunningEntry(entry.id))
        #expect(!(await model.saveRunningPain(row, during: false, after: false)))
        #expect(try await store.profile().goal?.scheduledRuns.isEmpty == true)
        let events = await journal.events()
        #expect(events.contains { $0.operation == .planSave && $0.outcome == .failed(reason: .conflict) })
    }
}

private actor RunningPlanJournal: DiagnosticSink {
    private var entries: [DiagnosticEvent] = []
    func record(_ event: DiagnosticEvent) { entries.append(event) }
    func events() -> [DiagnosticEvent] { entries }
}
