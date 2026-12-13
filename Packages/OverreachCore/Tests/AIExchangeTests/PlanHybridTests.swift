import AIExchange
import Domain
import Foundation
import Testing

@Suite("AI plans with a hybrid goal and planned runs (v2)")
struct PlanHybridTests {
    private let squat = Exercise(name: "Squat (Barbell)", primaryMuscles: [.quadriceps], equipment: .barbell)
    private let bench = Exercise(name: "Bench Press (Barbell)", primaryMuscles: [.chest], equipment: .barbell)
    private let row = Exercise(name: "Bent Over Row (Barbell)", primaryMuscles: [.back], equipment: .barbell)
    private let plank = Exercise(name: "Plank", primaryMuscles: [.core], equipment: .bodyweight,
                                 progressionProfile: .isometric)
    private let today = CalendarDay(year: 2026, month: 11, day: 19)  // a Thursday
    private let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC") ?? .current
        return calendar
    }()

    private func importing(
        _ text: String, profile: AthleteProfile? = nil, recentRuns: [RunActivity] = []
    ) throws -> PlanImport {
        let message = try PlanMessageReader.read(text).get()
        return PlanImporter.plan(message, exercises: [squat, bench, row, plank], routines: [], settings: [:],
                                 profile: profile, recentRuns: recentRuns, today: today, calendar: calendar)
    }

    private func recorded(_ day: CalendarDay, meters: Double) -> RunActivity {
        RunActivity(id: "garmin-\(day)", source: .garmin, startedAt: day.startDate(in: calendar),
                    durationSeconds: meters * 0.36, distanceMeters: meters)
    }

    private func day(_ month: Int, _ day: Int, year: Int = 2026) -> CalendarDay {
        CalendarDay(year: year, month: month, day: day)
    }

    private func hybridProfile(runs: [PlannedRun], blocks: [TrainingBlock] = []) -> AthleteProfile {
        var goal = TrainingGoal(kind: .hybrid, running: RunningGoal(distanceMeters: 5_000))
        goal.setRunningSchedule(runs)
        return AthleteProfile(goal: goal, declaredBlocks: blocks)
    }

    private func completed(_ run: PlannedRun, meters: Double) -> PlannedRun {
        let activity = RunActivity(id: "garmin-\(run.day)", source: .garmin,
                                   startedAt: run.day.startDate(in: calendar), durationSeconds: 1_200,
                                   distanceMeters: meters)
        return run.updatingCompletion(PlannedRunCompletion(activity))
    }

    @Test func theGuideExampleIsAHybridPlan() throws {
        let example = PlanMessage.formatGuide.components(separatedBy: "Example:")[1]
        let planned = try importing(example)
        #expect(planned.issues.isEmpty)
        #expect(planned.canImport)
        let goal = try #require(planned.goal)
        #expect(goal.kind == .hybrid)
        #expect(goal.priority == .strength)
        #expect(goal.running == RunningGoal(distanceMeters: 5_000, aimsForPainFree: true))
        // The dated long run, then 4 weeks of the run/walk session and the optional easy run.
        #expect(planned.runs.count == 9)
        #expect(planned.runs[0].run.day == day(1, 9, year: 2027) && planned.runs[0].run.purpose == .long)
        #expect(planned.runs.allSatisfy { $0.action == .add })
        #expect(planned.runs.filter(\.run.isOptional).count == 4)
        let runWalk = planned.runs.filter { $0.run.prescription?.recovery == .walk }.map(\.run)
        // Tuesdays, the first preferred day; the fourth week has the lighter dose.
        #expect(runWalk.map(\.day) == [day(1, 5, year: 2027), day(1, 12, year: 2027), day(1, 19, year: 2027),
                                       day(1, 26, year: 2027)])
        #expect(runWalk.map(\.durationMinutes) == [28, 28, 28, 22])
        #expect(runWalk.first?.prescription?.structure?.warmUpMinutes == 5)
        let block = try #require(planned.blocks.first)
        #expect(block.requiredSessionsPerWeek == 2 && block.plannedSessionsPerWeek == 3)
        #expect(block.maxSessionsPerWeek == 3)
        #expect(block.optionalRoutineIDs.count == 1)
        #expect(block.adjustment(week: 4)?.setsMultiplier == 0.6)
        let core = try #require(planned.routines.first { $0.routine.name == "Core" }?.routine)
        #expect(core.kind == .mobility)
        #expect(core.holds == [RoutineHold(exerciseID: plank.id, sets: 3, seconds: 30)])
    }

    @Test func aVersionOneMessageIgnoresTheNewFields() throws {
        let text = """
            {"format": "overreach.plan", "version": 1, "goal": {"kind": "hybrid"},
             "runs": [{"day": "2026-11-20", "purpose": "easy"}],
             "routines": [{"name": "L", "exercises": ["Squat (Barbell)"]}]}
            """
        let planned = try importing(text)
        #expect(planned.warnings.contains(.ignoredField("goal")))
        #expect(planned.warnings.contains(.ignoredField("runs")))
        #expect(planned.goal == nil)
        #expect(planned.runs.isEmpty)
        #expect(planned.canImport)
    }

    @Test func skillGoalsImportAsOptionalRoutineTargets() throws {
        let text = #"""
            {"format":"overreach.plan","version":2,
             "routines":[{"id":"hang","name":"Hang","kind":"skill","exercises":["Plank"],
                          "skillGoal":{"measure":"holdSeconds","exercise":"Plank","target":45}}],
             "blocks":[{"focus":"strength","weeks":2,"optionalRoutines":["hang"]}]}
            """#
        let planned = try importing(text)
        #expect(planned.issues.isEmpty)
        let routine = try #require(planned.routines.first?.routine)
        #expect(routine.skillGoal == SkillGoal(measure: .holdSeconds, exerciseID: plank.id, target: 45))
        #expect(planned.blocks.first?.optionalRoutineIDs == [routine.id])
    }

    @Test func runsNeedAHybridGoal() throws {
        let text = """
            {"format": "overreach.plan", "version": 2, "runs": [{"day": "2026-11-20", "purpose": "easy"}]}
            """
        #expect(try importing(text).issues == [.needsHybridGoal(field: "runs")])
        let strength = AthleteProfile(goal: TrainingGoal(kind: .strength))
        #expect(try importing(text, profile: strength).issues == [.needsHybridGoal(field: "runs")])
        #expect(try importing(text, profile: hybridProfile(runs: [])).canImport)
    }

    @Test func theRunningGoalCanRequireContinuousRunning() throws {
        let text = """
            {"format": "overreach.plan", "version": 2,
             "goal": {"kind": "hybrid",
                      "running": {"distanceMeters": 5000, "aimsForPainFree": true, "continuous": true}}}
            """
        let goal = try #require(try importing(text).goal)
        #expect(goal.running == RunningGoal(distanceMeters: 5_000, aimsForPainFree: true,
                                            requiresContinuousRunning: true))
        let without = text.replacingOccurrences(of: ", \"continuous\": true", with: "")
        #expect(try importing(without).goal?.running?.requiresContinuousRunning == false)
        let wrongType = text.replacingOccurrences(of: "\"continuous\": true", with: "\"continuous\": \"yes\"")
        if case .success = PlanMessageReader.read(wrongType) { Issue.record("a text for continuous was accepted") }
    }

    @Test func aNewGoalNeedsAKind() throws {
        let text = #"{"format": "overreach.plan", "version": 2, "goal": {"priority": "running"}}"#
        #expect(try importing(text).issues == [
            .invalidValue(field: "goal.kind", value: "missing", expected: "a kind for a new goal"),
        ])
        let change = try #require(try importing(text, profile: hybridProfile(runs: [])).goal)
        #expect(change.kind == .hybrid)
        #expect(change.isUpdate)
    }

    @Test func extendingAddsUpdatesAndRemovesWithoutTouchingTheRest() throws {
        let done = completed(PlannedRun(day: day(11, 16), purpose: .easy, distanceMeters: 2_000), meters: 2_100)
        let kept = PlannedRun(day: day(11, 22), purpose: .easy, durationMinutes: 20)
        let changed = PlannedRun(day: day(11, 25), purpose: .easy, durationMinutes: 20)
        let dropped = PlannedRun(day: day(11, 27), purpose: .long, distanceMeters: 3_000)
        let block = TrainingBlock(focus: .strength, start: day(11, 2), plannedWeeks: 4, isDeclared: true)
        var profile = hybridProfile(runs: [done, kept, changed, dropped], blocks: [block])
        profile.goal?.priority = .strength
        let text = """
            {"format": "overreach.plan", "version": 2, "mode": "extend",
             "routines": [{"id": "full", "name": "Full", "exercises": ["Squat (Barbell)", "Bench Press (Barbell)"]}],
             "blocks": [{"name": "Hybrid", "focus": "mixed", "weeks": 4, "routines": ["full"], "sessionsPerWeek": 2}],
             "runs": [
               {"id": "\(changed.id.uuidString)", "day": "2026-11-25", "purpose": "easy", "durationMinutes": 22},
               {"id": "\(dropped.id.uuidString)", "remove": true},
               {"id": "w1-sat", "week": 1, "weekday": "saturday", "purpose": "easy", "durationMinutes": 24}
             ]}
            """
        let planned = try importing(text, profile: profile)
        #expect(planned.issues.isEmpty)
        #expect(planned.extendsPlan)
        // The new block follows the declared one, and so do its weeks of runs.
        #expect(planned.blocks.first?.start == day(11, 30))
        #expect(planned.runs.map(\.action) == [.update, .remove, .add])
        #expect(planned.runs[2].run.day == day(12, 5))

        let blocks = planned.applying(to: profile.declaredBlocks)
        #expect(blocks.map(\.start) == [day(11, 2), day(11, 30)])
        let goal = try #require(planned.applying(to: profile.goal))
        #expect(goal.priority == .strength)  // the plan set no goal
        #expect(goal.scheduledRuns.map(\.id) == [done.id, kept.id, changed.id, planned.runs[2].run.id])
        #expect(goal.scheduledRuns.first { $0.id == changed.id }?.durationMinutes == 22)
        #expect(goal.scheduledRuns.first?.completion != nil)

        // Importing the same reply again changes the same entries instead of adding more.
        var after = profile
        after.goal = goal
        let removal = #"{"id": "\#(dropped.id.uuidString)", "remove": true},"#
        let again = PlanImporter.plan(
            try PlanMessageReader.read(text.replacingOccurrences(of: removal, with: "")).get(),
            exercises: [squat, bench, row], routines: [], settings: [:], profile: after, today: today,
            calendar: calendar
        )
        #expect(again.runs.map(\.action) == [.update, .update])
    }

    @Test func replacingListsEveryRemovalAndKeepsWhatTheAthleteDidOrMoved() throws {
        let done = completed(PlannedRun(day: day(11, 24), purpose: .easy, distanceMeters: 2_000), meters: 2_000)
        let before = PlannedRun(day: day(11, 21), purpose: .easy, durationMinutes: 15)
        let after = PlannedRun(day: day(11, 26), purpose: .tempo, durationMinutes: 30)
        let moved = PlannedRun(day: day(11, 27), purpose: .easy, durationMinutes: 20, originalDay: day(11, 22))
        let profile = hybridProfile(runs: [before, done, after, moved])
        let text = """
            {"format": "overreach.plan", "version": 2, "startDate": "2026-11-23",
             "runs": [{"week": 1, "weekday": "wednesday", "purpose": "easy", "distanceMeters": 2000},
                      {"week": 2, "weekday": "monday", "purpose": "easy", "distanceMeters": 2200}]}
            """
        let planned = try importing(text, profile: profile)
        #expect(planned.issues.isEmpty)
        #expect(planned.runs.map(\.action) == [.add, .add, .remove])
        #expect(planned.runs.last?.run.id == after.id)
        let runs = try #require(planned.applying(to: profile.goal)).scheduledRuns
        #expect(runs.map(\.day) == [day(11, 21), day(11, 24), day(11, 25), day(11, 27), day(11, 30)])
    }

    @Test func flagsRunsPastTheSessionCeiling() throws {
        let text = """
            {"format": "overreach.plan", "version": 2, "goal": {"kind": "hybrid"},
             "runs": [{"day": "2026-11-21", "purpose": "easy", "distanceMeters": 3000},
                      {"day": "2026-11-28", "purpose": "long", "distanceMeters": 3300},
                      {"day": "2026-12-05", "purpose": "long", "distanceMeters": 4000}]}
            """
        let planned = try importing(text)
        #expect(planned.canImport)
        #expect(planned.warnings.count == 1)
        guard case let .runOverSessionCeiling(flagged, ceiling) = try #require(planned.warnings.first) else {
            Issue.record("expected a session ceiling warning")
            return
        }
        #expect(flagged == day(12, 5))
        #expect(ceiling.plannedMeters == 4_000)
        #expect(ceiling.longestMeters == 3_300)

        // Recorded runs count, those with no planned entry included.
        #expect(try importing(text, recentRuns: [recorded(day(11, 15), meters: 4_500)]).warnings.isEmpty)
        let short = try importing(text, recentRuns: [recorded(day(11, 15), meters: 2_000)])
        // 3000 m is over a 2000 m run; a flagged run counts at its ceiling, so the later ones are flagged too.
        #expect(short.warnings.count == 3)
    }

    @Test func extendingTheSameReplyTwiceChangesNothing() throws {
        let current = TrainingBlock(focus: .strength, start: day(11, 2), plannedWeeks: 4, isDeclared: true,
                                    name: "Base")
        var profile = hybridProfile(runs: [], blocks: [current])
        let text = """
            {"format": "overreach.plan", "version": 2, "mode": "extend",
             "blocks": [{"id": "hybrid-1", "name": "Hybrid", "focus": "mixed", "weeks": 4, "sessionsPerWeek": 2}],
             "runs": [{"week": 1, "weekday": "tuesday", "purpose": "easy", "durationMinutes": 20},
                      {"id": "w2-sat", "week": 2, "weekday": "saturday", "purpose": "long", "durationMinutes": 30}]}
            """
        let first = try importing(text, profile: profile)
        #expect(first.issues.isEmpty)
        #expect(first.blocks.map(\.start) == [day(11, 30)])
        #expect(first.runs.map(\.run.day) == [day(12, 1), day(12, 12)])
        profile.declaredBlocks = first.applying(to: profile.declaredBlocks)
        profile.goal = first.applying(to: profile.goal)

        let again = try importing(text, profile: profile)
        #expect(again.issues.isEmpty)
        #expect(again.updatedBlockKeys == ["hybrid-1"])
        #expect(again.runs.map(\.action) == [.update, .update])
        #expect(again.applying(to: profile.declaredBlocks) == profile.declaredBlocks)
        #expect(again.applying(to: profile.goal) == profile.goal)
    }

    @Test func extendingUpdatesABlockInPlace() throws {
        let hybrid = TrainingBlock(focus: .mixed, start: day(11, 16), plannedWeeks: 4, isDeclared: true,
                                   name: "Hybrid", sessionsPerWeek: 3, extendedWeeks: 1, planKey: "hybrid-1")
        let next = TrainingBlock(focus: .strength, start: day(12, 21), plannedWeeks: 4, isDeclared: true,
                                 planKey: "strength-2")
        let profile = hybridProfile(runs: [], blocks: [hybrid, next])
        let fewer = """
            {"format": "overreach.plan", "version": 2, "mode": "extend",
             "blocks": [{"id": "hybrid-1", "name": "Hybrid", "focus": "mixed", "weeks": 4, "sessionsPerWeek": 2}]}
            """
        let planned = try importing(fewer, profile: profile)
        #expect(planned.issues.isEmpty)
        let blocks = planned.applying(to: profile.declaredBlocks)
        #expect(blocks.count == 2)
        #expect(blocks[0].sessionsPerWeek == 2)
        #expect(blocks[0].start == hybrid.start)
        #expect(blocks[0].extendedWeeks == 1)
        #expect(blocks[1] == next)

        let longer = fewer.replacingOccurrences(of: #""weeks": 4"#, with: #""weeks": 6"#)
        #expect(try importing(longer, profile: profile).issues == [
            .overlappingBlocks(first: "Hybrid", second: "strength"),
        ])
    }

    @Test func aPlanCannotRewriteABlockThatHasEnded() throws {
        let past = TrainingBlock(focus: .strength, start: day(9, 7), plannedWeeks: 4, isDeclared: true, name: "Old",
                                 planKey: "old")
        let profile = hybridProfile(runs: [], blocks: [past])
        let replace = """
            {"format": "overreach.plan", "version": 2, "startDate": "2026-09-07",
             "blocks": [{"focus": "hypertrophy", "weeks": 8}]}
            """
        #expect(try importing(replace, profile: profile).issues == [.rewritesPastBlock(name: "Old")])
        let extend = """
            {"format": "overreach.plan", "version": 2, "mode": "extend",
             "blocks": [{"id": "old", "focus": "hypertrophy", "weeks": 4}]}
            """
        #expect(try importing(extend, profile: profile).issues == [.rewritesPastBlock(name: "Old")])
    }

    @Test func rejectsWrongRuns() throws {
        let done = completed(PlannedRun(day: day(11, 18), purpose: .easy, distanceMeters: 2_000), meters: 2_000)
        let text = """
            {"format": "overreach.plan", "version": 2, "mode": "extend",
             "runs": [{"id": "\(done.id.uuidString)", "remove": true},
                      {"id": "nope", "remove": true},
                      {"day": "2026-11-10", "purpose": "easy"},
                      {"week": 1, "purpose": "easy"},
                      {"day": "2026-11-20", "week": 1, "weekday": "monday", "purpose": "easy"},
                      {"day": "2026-11-20", "purpose": "jog"},
                      {"day": "2026-11-21", "purpose": "intervals",
                       "prescription": {"repetitions": 6, "intensityBasis": "heartRateZone", "intensityTarget": 12}}]}
            """
        let issues = try importing(text, profile: hybridProfile(runs: [done])).issues
        #expect(issues == [
            .completedRun(field: "runs[0]"),
            .unknownRun(id: "nope"),
            .invalidValue(field: "runs[2].day", value: "2026-11-10", expected: "today or later"),
            .invalidValue(field: "runs[3].weekday", value: "missing", expected: "monday to sunday"),
            .invalidValue(field: "runs[4].day", value: "2026-11-20", expected: "either day or week and weekday"),
            .invalidValue(field: "runs[5].purpose", value: "jog",
                          expected: "easy, intervals, tempo, threshold, long, race or rest"),
            .invalidValue(field: "runs[6].prescription.intensityTarget", value: "12", expected: "1 to 10"),
        ])
    }

    @Test func theCorrectionNamesTheVersionAndTheHybridIssues() {
        let prompt = PlanImporter.correctionPrompt(for: [.needsHybridGoal(field: "runs"),
                                                         .unreadable(.newerVersion(3))])
        #expect(prompt.contains("runs needs a hybrid goal"))
        #expect(prompt.contains("use version 2"))
    }
}
