@testable import AIExchange
import Domain
import Foundation
import Testing

@Suite("Offline plan evaluation")
struct PlanEvaluationTests {
    private let start = CalendarDay(year: 2027, month: 1, day: 4)
    private let exercise = Exercise(id: UUID.stable("press"), name: "Press", primaryMuscles: [.chest],
                                    secondaryMuscles: [.triceps])
    private let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0) ?? .current
        return calendar
    }()

    private let plan = """
        {
          "format": "overreach.plan", "version": 2, "startDate": "2027-01-04",
          "goal": {"kind": "hybrid"},
          "routines": [
            {"id": "a", "name": "A", "exercises": ["Press"],
             "prescriptions": [{"exercise": "Press", "restSeconds": 90,
                "scheme": {"type": "linearLoad", "sets": 4, "reps": 5, "targetRPE": 8}}]},
            {"id": "b", "name": "B", "exercises": ["Press"]},
            {"id": "c", "name": "C", "exercises": ["Press"], "kind": "mobility"}
          ],
          "blocks": [{"id": "base", "focus": "strength", "weeks": 3, "routines": ["a", "b"],
                      "optionalRoutines": ["c"], "sessionsPerWeek": 3, "minSessionsPerWeek": 2,
                      "weekAdjustments": [{"week": 2, "setsMultiplier": 0.5, "rpeOffset": -1}],
                      "runSessions": [
                        {"id": "easy", "purpose": "easy", "distanceMeters": 2000, "preferredDays": ["tuesday"]},
                        {"id": "extra", "purpose": "easy", "durationMinutes": 20, "required": false}
                      ]}]
        }
        """

    @Test func projectsRotationsDeloadAndAvailability() throws {
        let travel = start.adding(days: 7, calendar: calendar)
        let snapshot = PlanEvaluationSnapshot(today: start, calendar: calendar, exercises: [exercise],
                                              availability: [travel: .init(strengthSlots: 1, runSlots: 0)])
        let result = PlanImporter.evaluate(plan, snapshot: snapshot)
        let block = try #require(result.proposed?.blocks.first)
        #expect(result.canImport && result.readable)
        #expect(block.minimum == 2 && block.target == 3 && block.maximum == 3)
        #expect(block.weeks[0].scenarios.map { $0.sessions.map(\.name) } == [["A", "B"], ["A", "B", "A"]])
        #expect(block.weeks[1].scenarios.map { $0.sessions.map(\.name) } == [["A"], ["B"]])
        #expect(block.weeks[2].scenarios.first?.sessions.map(\.name) == ["B", "A"])
        let lighter = try #require(block.weeks[1].scenarios.first?.sessions.first)
        #expect(lighter.workingSets == 2 && lighter.averageTargetRPE == 7 && lighter.estimatedSeconds == 150)
        let triceps = block.weeks[1].scenarios.first?.setsByMuscle.first { $0.muscle == .triceps }
        #expect(triceps?.direct == 0 && triceps?.fractional == 1)
        #expect(block.weeks[1].optionalRoutines.map(\.name) == ["C"])
        #expect(block.weeks[1].requiredRunning.count == 1 && block.weeks[1].optionalRunning.count == 1)
        #expect(result.warnings.map(\.code) == ["runAvailability", "strengthAvailability", "continuousRunUnavailable"])
        #expect(result.actualRunning == nil)

        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        #expect(try encoder.encode(result) == encoder.encode(PlanImporter.evaluate(plan, snapshot: snapshot)))
    }

    @Test func separatesUnreadableCandidatesFromImportErrorsAndWarnings() {
        let snapshot = PlanEvaluationSnapshot(today: start, calendar: calendar, exercises: [exercise])
        let unknown = PlanImporter.evaluate(plan.replacingOccurrences(of: "Press", with: "Other"), snapshot: snapshot)
        #expect(unknown.readable && !unknown.canImport && unknown.proposed == nil)
        #expect(unknown.errors.contains { $0.code == "unknownExercise" })
        let invalid = plan.replacingOccurrences(of: "\"reps\": 5", with: "\"reps\": 0")
        #expect(PlanImporter.evaluate(invalid, snapshot: snapshot).errors.first?.path
                == "routines[0].prescriptions[0].scheme.reps")
        let newer = plan.replacingOccurrences(of: #""version": 2"#, with: #""version": 9"#)
        let unsupported = PlanImporter.evaluate(newer, snapshot: snapshot)
        #expect(!unsupported.readable && unsupported.candidateVersion == 9)
        #expect(unsupported.errors.first?.path == "version")
        let extra = plan.replacingOccurrences(of: "\"weeks\": 3", with: "\"weeks\": 3, \"travel\": true")
        let ignored = PlanImporter.evaluate(extra, snapshot: snapshot)
        #expect(ignored.canImport && ignored.warnings.first?.path == "blocks[0].travel")
    }

    @Test func comparesRunningWithActualUnmatchedActivitiesAndLeavesContinuityUnknown() throws {
        let running = RunWalkSplits.Part(distanceMeters: 1_600, durationSeconds: 700, segments: 2,
                                         longestSegmentMeters: 900)
        let split = recorded("split", daysAgo: 4, meters: 2_000, runWalk: .init(running: running))
        let unknown = recorded("unknown", daysAgo: 9, meters: 6_000)
        let duplicate = RunActivity(id: "copy", source: .appleHealth, startedAt: split.startedAt,
                                    durationSeconds: split.durationSeconds, distanceMeters: split.distanceMeters)
        let snapshot = PlanEvaluationSnapshot(today: start, calendar: calendar, exercises: [exercise],
                                              runs: [duplicate, split, unknown])
        let report = PlanImporter.evaluate(plan, snapshot: snapshot)
        let history = try #require(report.actualRunning)
        #expect(history.weeks.map(\.dose.count) == [0, 0, 1, 1])
        #expect(history.longestKnownContinuousMeters == 900 && history.activitiesWithKnownContinuity == 1)
        #expect(history.unmatchedActivities == 2)
        #expect(report.proposed?.runningWeeks.first?.requiredDistanceRatioToObservedWeek == 1)
        #expect(report.proposed?.runningWeeks.first?.requiredDurationRatioToObservedWeek == nil)
    }

    @Test(arguments: ["replace", "extend"])
    func keepsCompletedRunsAndStableIDsOnReplay(_ mode: String) throws {
        let performed = recorded("done", daysAgo: 2, meters: 2_000)
        let done = PlannedRun(id: UUID.stable("done"), day: start, purpose: .easy, durationMinutes: 21)
            .updatingCompletion(PlannedRunCompletion(performed))
        let superseded = PlannedRun(id: UUID.stable("superseded"), day: start.adding(days: 4, calendar: calendar),
                                    purpose: .easy, durationMinutes: 15)
        var goal = TrainingGoal(kind: .hybrid)
        goal.setRunningSchedule([done, superseded])
        var profile = AthleteProfile(goal: goal)
        let reply = plan.replacingOccurrences(of: "\"version\": 2", with: "\"version\": 2, \"mode\": \"\(mode)\"")
        let snapshot = PlanEvaluationSnapshot(today: start, calendar: calendar, exercises: [exercise], profile: profile)
        let first = PlanImporter.evaluate(reply, snapshot: snapshot)
        let projected = try #require(first.proposed)
        #expect(projected.runs.contains(done) && first.changes?.completedRunsPreserved == 1)
        #expect(projected.runs.contains(superseded) == (mode == "extend"))

        let message = try PlanMessageReader.read(reply).get()
        let preview = PlanImporter.plan(message, exercises: [exercise], routines: [], settings: [:], profile: profile,
                                        today: start, calendar: calendar)
        profile.goal = preview.applying(to: profile.goal)
        profile.declaredBlocks = preview.applying(to: profile.declaredBlocks)
        let replay = PlanEvaluationSnapshot(today: start, calendar: calendar, exercises: [exercise],
                                            routines: preview.routines.map(\.routine), profile: profile)
        let second = PlanImporter.evaluate(reply, snapshot: replay)
        #expect(second.proposed?.runs == projected.runs)
        #expect(second.proposed?.blocks.map(\.id) == ["base"])
        #expect(second.changes?.routines.allSatisfy { $0.action == .keep } == true)
    }

    @Test(arguments: [true, false])
    func firstPlannedWeekUsesRecordedRunningWhenCovered(_ covered: Bool) {
        let candidate = plan
            .replacingOccurrences(of: #"{"kind": "hybrid"}"#,
                                  with: #"{"kind": "hybrid", "running": {"distanceMeters": 5000}}"#)
            .replacingOccurrences(of: #""distanceMeters": 2000"#, with: #""durationMinutes": 30"#)
        let snapshot = PlanEvaluationSnapshot(
            today: start, calendar: calendar, exercises: [exercise],
            runs: [recorded("prior", daysAgo: 4, meters: 3_000)], coversPreviousRunningWeek: covered
        )
        let report = PlanImporter.evaluate(candidate, snapshot: snapshot)
        #expect(report.canImport)
        #expect(report.warnings.contains { $0.code == "runWeeklyIncrease" } == covered)
    }

    @Test func sharedRunningAssessmentUsesWholeLapEffortsWithoutCallingTheGoalFarBeyond() throws {
        var short = recorded("short", daysAgo: 4, meters: 1_000)
        short.laps = [RunLap(distanceMeters: 1_000, durationSeconds: 225)]
        var long = recorded("long", daysAgo: 6, meters: 3_000)
        long.laps = [RunLap(distanceMeters: 3_000, durationSeconds: 750)]
        let candidate = plan.replacingOccurrences(
            of: #"{"kind": "hybrid"}"#,
            with: #"{"kind": "hybrid", "running": {"distanceMeters": 5000, "targetSeconds": 900}}"#
        )
        let snapshot = PlanEvaluationSnapshot(today: start, calendar: calendar, exercises: [exercise],
                                              runs: [short, long])
        let preview = PlanImporter.plan(try PlanMessageReader.read(candidate).get(), exercises: [exercise],
                                        routines: [], settings: [:], today: start, calendar: calendar)
        let assessment = PlanProjection(snapshot, history: PlanEvaluationHistory(snapshot), preview: preview)
            .runningAssessment
        #expect(assessment?.estimate?.source == .training)
        #expect(assessment?.realism == nil)
        let report = PlanImporter.evaluate(candidate, snapshot: snapshot)
        #expect(report.canImport)
        #expect(!report.warnings.contains { $0.code == "runGoalFarBeyond" })
    }

    @Test func reflectsSharedPlacementAndDistanceFitting() throws {
        // #491 and #492 own the shared fitting and placement fixes.
        let candidate = """
            {
              "format": "overreach.plan", "version": 2, "startDate": "2027-01-04", "goal": {"kind": "hybrid"},
              "blocks": [{"id": "run", "focus": "endurance", "weeks": 1, "sessionsPerWeek": 0,
                "weekAdjustments": [{"week": 1, "runDoseMultiplier": 0.5}],
                "runSessions": [
                  {"id": "optional", "purpose": "easy", "required": false, "durationMinutes": 20},
                  {"id": "required", "purpose": "intervals", "distanceMeters": 3000,
                   "prescription": {"repetitions": 3, "workMeters": 1000}}
                ]}],
              "runs": [
                {"day": "2027-01-04", "purpose": "rest", "required": false},
                {"day": "2027-01-05", "purpose": "rest"},
                {"day": "2027-01-06", "purpose": "rest"},
                {"day": "2027-01-07", "purpose": "rest"},
                {"day": "2027-01-08", "purpose": "rest"},
                {"day": "2027-01-09", "purpose": "rest"}
              ]
            }
            """
        let snapshot = PlanEvaluationSnapshot(today: start, calendar: calendar, exercises: [])
        let result = PlanImporter.evaluate(candidate, snapshot: snapshot)
        let preview = PlanImporter.plan(try PlanMessageReader.read(candidate).get(), exercises: [], routines: [],
                                        settings: [:], today: start, calendar: calendar)
        #expect(result.canImport && result.proposed?.runs == preview.applying(to: nil)?.scheduledRuns)
        #expect(result.warnings.contains { $0.path == "runs[0].required" })
        #expect(result.warnings.contains { $0.code == "runSessionNotPlaced" })
        #expect(result.proposed?.blocks.first?.target == 0)

        // With both slots available the adjusted distance reaches the same preview check.
        let firstRest = #"{"day": "2027-01-04", "purpose": "rest", "required": false},"#
        let withSpace = candidate.replacingOccurrences(of: firstRest, with: "")
        let fitted = PlanImporter.evaluate(withSpace, snapshot: snapshot)
        let intervals = try #require(fitted.proposed?.runs.first { $0.purpose == .intervals })
        #expect(intervals.distanceMeters == 1_500)
        let over = (intervals.prescription?.repetitions ?? 0) * (intervals.prescription?.workMeters ?? 0) > 1_700
        #expect(fitted.warnings.contains { $0.code == "runStructureOverDistance" } == over)
    }

    @Test func seedsRotationFromCompletedWorkWithoutBiometrics() throws {
        // The logged day differs from any assumed weekday in a two- or three-session rotation (#493).
        let liftedDay = start.adding(days: 3, calendar: calendar)
        let lifted = liftedDay.startDate(in: calendar)
        let routineID = UUID.stable("ai-routine|a")
        let finished = StrengthSession(name: "A", startedAt: lifted, endedAt: lifted.addingTimeInterval(900),
                                       entries: [ExerciseEntry(exerciseID: exercise.id)], routineID: routineID)
        let today = liftedDay.adding(days: 1, calendar: calendar)
        let snapshot = PlanEvaluationSnapshot(today: today, calendar: calendar, exercises: [exercise],
                                              strengthSessions: [finished])
        let report = PlanImporter.evaluate(plan, snapshot: snapshot)
        let next = try #require(report.proposed?.blocks.first?.weeks.first?.scenarios.first?.sessions.first)
        #expect(next.name == "B")
        #expect(report.actualRunning == nil)
    }

    @Test(arguments: [false, true])
    func timeTrialMarksSurviveContextAndSetEvaluationFitness(_ includeRace: Bool) throws {
        let trial = RunActivity(id: "trial", source: .garmin,
                                startedAt: start.adding(days: -4, calendar: calendar).startDate(in: calendar),
                                durationSeconds: 720, distanceMeters: 2_500)
        var profile = AthleteProfile(goal: TrainingGoal(kind: .hybrid))
        profile.timeTrialRuns = [RunMark(trial)]
        var runs = [trial]
        if includeRace {
            runs.append(RunActivity(id: "race", source: .garmin,
                                    startedAt: start.adding(days: -8, calendar: calendar).startDate(in: calendar),
                                    durationSeconds: 1_200, distanceMeters: 5_000, kind: .race))
        }
        let input = ContextInput(exercises: [exercise], profile: profile, runs: runs)
        let pack = ContextPackBuilder.build(input, period: start.adding(days: -28, calendar: calendar)...start,
                                            now: start.startDate(in: calendar), calendar: calendar)
        let decoded = try ContextMessage.decode(ContextMessage.json(pack))
        let snapshot = try ContextPlanSnapshot.make(decoded, today: start, calendar: calendar)
        let candidate = plan.replacingOccurrences(
            of: #"{"kind": "hybrid"}"#,
            with: #"{"kind": "hybrid", "running": {"distanceMeters": 5000, "targetSeconds": 1400}}"#
        )
        let report = PlanImporter.evaluate(candidate, snapshot: snapshot)
        let fitness = try #require(report.runningFitness)
        #expect(fitness.source == (includeRace ? "race" : "timeTrial"))
        #expect(fitness.seconds == (includeRace ? 1_200 : 720))
        #expect(fitness.distanceMeters == (includeRace ? 5_000 : 2_500))
        #expect(fitness.day == start.adding(days: includeRace ? -8 : -4, calendar: calendar))
        let direct = PlanEvaluationSnapshot(today: start, calendar: calendar, exercises: [exercise],
                                            profile: profile, runs: runs)
        #expect(PlanImporter.evaluate(candidate, snapshot: direct).runningFitness?.source == fitness.source)

        // Older context messages omit the compatible run fields and still decode.
        var legacy = pack
        for index in legacy.runs.indices {
            legacy.runs[index].kind = nil
            legacy.runs[index].isTimeTrial = nil
            legacy.runs[index].elapsedSeconds = nil
            legacy.runs[index].elevationLossMeters = nil
        }
        let old = try ContextMessage.decode(ContextMessage.json(legacy))
        #expect(old.runs.allSatisfy { $0.isTimeTrial == nil })
    }

    private func recorded(_ id: String, daysAgo: Int, meters: Double, runWalk: RunWalkSplits? = nil) -> RunActivity {
        let date = start.adding(days: -daysAgo, calendar: calendar).startDate(in: calendar)
        return RunActivity(id: id, source: .garmin, startedAt: date, durationSeconds: 1_200,
                           distanceMeters: meters, runWalk: runWalk)
    }
}
