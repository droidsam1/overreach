@testable import AIExchange
import Domain
import Foundation
import Testing

/// Run sessions without dates, frequency ranges, optional work, rest weeks, week adjustments and holds in
/// `overreach.plan` v2, as a coach would send them for 2–3 lifts and 0–2 runs a week towards a pain-free 5 km.
@Suite("AI plans with weekly run sessions and flexible frequency (v2)")
struct PlanSessionsTests {
    private let squat = Exercise(name: "Squat (Barbell)", primaryMuscles: [.quadriceps], equipment: .barbell)
    private let bench = Exercise(name: "Bench Press (Barbell)", primaryMuscles: [.chest], equipment: .barbell)
    private let plank = Exercise(name: "Plank", primaryMuscles: [.core], equipment: .bodyweight,
                                 progressionProfile: .isometric)
    private let today = CalendarDay(year: 2026, month: 11, day: 19)  // a Thursday
    private let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC") ?? .current
        return calendar
    }()

    private func day(_ month: Int, _ day: Int) -> CalendarDay {
        CalendarDay(year: 2026, month: month, day: day)
    }

    private func importing(
        _ text: String, profile: AthleteProfile? = nil, routines: [Routine] = []
    ) throws -> PlanImport {
        let message = try PlanMessageReader.read(text).get()
        return PlanImporter.plan(message, exercises: [squat, bench, plank], routines: routines, settings: [:],
                                 profile: profile, today: today, calendar: calendar)
    }

    private var hybridProfile: AthleteProfile {
        AthleteProfile(goal: TrainingGoal(kind: .hybrid, running: RunningGoal(distanceMeters: 5_000)))
    }

    /// The profile after confirming `planned`, as the import sheet saves it.
    private func confirming(_ planned: PlanImport, on profile: AthleteProfile) -> AthleteProfile {
        var updated = profile
        updated.goal = planned.applying(to: profile.goal)
        updated.declaredBlocks = planned.applying(to: profile.declaredBlocks)
        return updated
    }

    /// Two weeks from Monday 23 November: an easy run preferably on Tuesday and an optional long run on Saturday.
    private func plan(mode: String = "replace", sessionFields: String = "") -> String {
        """
        {"format": "overreach.plan", "version": 2, "mode": "\(mode)", "startDate": "2026-11-23",
         "routines": [{"id": "full", "name": "Full", "exercises": ["Squat (Barbell)", "Bench Press (Barbell)"]}],
         "blocks": [{"id": "base", "name": "Base", "focus": "strength", "weeks": 2, "routines": ["full"],
                     "minSessionsPerWeek": 2, "sessionsPerWeek": 3, "maxSessionsPerWeek": 3,
                     "runSessions": [
                       {"id": "easy", "purpose": "easy", "durationMinutes": 20,
                        "preferredDays": ["tuesday"]\(sessionFields)},
                       {"id": "long", "purpose": "long", "distanceMeters": 3000, "preferredDays": ["saturday"],
                        "required": false}]}]}
        """
    }

    private func invalidFields(_ issues: [PlanIssue]) -> Set<String> {
        Set(issues.compactMap { issue in
            if case let .invalidValue(field, _, _) = issue { field } else { nil }
        })
    }

    @Test func runSessionsArePlacedOnPreferredDaysEveryWeek() throws {
        let planned = try importing(plan(), profile: hybridProfile)
        #expect(planned.issues.isEmpty)
        #expect(planned.runs.map(\.run.day) == [day(11, 24), day(11, 28), day(12, 1), day(12, 5)])
        #expect(planned.runs.map(\.run.isOptional) == [false, true, false, true])
        #expect(planned.runs.allSatisfy { $0.action == .add })
    }

    @Test func requiredSessionsArePlacedBeforeOptionalSessionsWhenSlotsAreScarce() throws {
        var profile = hybridProfile
        profile.goal?.setRunningSchedule((24...29).enumerated().map { index, offset in
            PlannedRun(id: UUID(), day: today.adding(days: offset, calendar: calendar), purpose: .easy,
                       completion: PlannedRunCompletion(RunActivity(
                        id: "busy-\(index)", source: .appleHealth,
                        startedAt: today.adding(days: offset, calendar: calendar).startDate(in: calendar),
                        durationSeconds: 1, distanceMeters: 1
                       )),
                       isOptional: true)
        })
        let text = #"""
        {"format":"overreach.plan","version":2,"mode":"replace","startDate":"2026-11-23","goal":{"kind":"hybrid"},
         "blocks":[{"id":"b","name":"B","focus":"strength","weeks":2,"sessionsPerWeek":0,
          "runSessions":[
           {"id":"optional","purpose":"easy","preferredDays":["monday"],"required":false},
           {"id":"required","purpose":"long","preferredDays":["monday"]}
          ]}]}
        """#
        let planned = try importing(text, profile: profile)
        #expect(planned.issues.isEmpty)
        let placed = try #require(planned.runs.first { $0.run.id == TrainingBlock.runID(
            blockKey: "b", session: "required", week: 1
        ) })
        #expect(placed.run.day == day(11, 23))
        #expect(!placed.run.isOptional)
        let optional = try #require(planned.runs.first { $0.run.id == TrainingBlock.runID(
            blockKey: "b", session: "optional", week: 2
        ) })
        #expect(optional.run.day == day(12, 2))
        #expect(optional.run.isOptional)
    }

    @Test func optionalSessionsRemainOptionalWhenBothFit() throws {
        let text = #"""
        {"format":"overreach.plan","version":2,"startDate":"2026-11-23","goal":{"kind":"hybrid"},
         "blocks":[{"id":"b","name":"B","focus":"strength","weeks":1,"sessionsPerWeek":0,
          "runSessions":[
           {"id":"optional","purpose":"easy","preferredDays":["monday"],"required":false},
           {"id":"required","purpose":"long","preferredDays":["tuesday"]}
          ]}]}
        """#
        let planned = try importing(text, profile: hybridProfile)
        #expect(planned.issues.isEmpty)
        let optional = try #require(planned.runs.first { $0.run.isOptional })
        let required = try #require(planned.runs.first { !$0.run.isOptional })
        #expect(optional.run.day == day(11, 23))
        #expect(required.run.day == day(11, 24))
        #expect(!planned.warnings.contains { if case .runSessionNotPlaced = $0 { true } else { false } })
    }

    @Test func importingTheSameReplyAgainChangesNothing() throws {
        for mode in ["replace", "extend"] {
            let first = try importing(plan(mode: mode), profile: hybridProfile)
            let profile = confirming(first, on: hybridProfile)
            let second = try importing(plan(mode: mode), profile: profile)
            #expect(second.issues.isEmpty, "\(mode)")
            #expect(second.runs.allSatisfy { $0.action == .update }, "\(mode)")
            #expect(confirming(second, on: profile) == profile, "\(mode)")
        }
    }

    @Test func aRunTheAthleteMovedStaysAndIsNotPlacedTwice() throws {
        let first = try importing(plan(), profile: hybridProfile)
        var profile = confirming(first, on: hybridProfile)
        var schedule = profile.goal?.scheduledRuns ?? []
        let tuesday = try #require(schedule.firstIndex { $0.day == day(11, 24) })
        let original = schedule[tuesday]
        schedule[tuesday] = PlannedRun(id: original.id, day: day(11, 25), purpose: original.purpose,
                                       durationMinutes: original.durationMinutes, originalDay: original.day)
        profile.goal?.setRunningSchedule(schedule)

        let second = try importing(plan(), profile: profile)
        #expect(!second.runs.contains { $0.run.id == original.id })
        let week1 = (second.applying(to: profile.goal)?.scheduledRuns ?? []).filter { $0.day < day(11, 30) }
        #expect(week1.filter { $0.purpose == .easy }.map(\.day) == [day(11, 25)])
    }

    @Test func aSessionCanAvoidTheDayAfterLowerBodyStrength() throws {
        let legs = Routine(name: "Legs", exerciseIDs: [squat.id])
        var profile = hybridProfile
        profile.goal?.setStrengthSchedule([PlannedStrength(day: day(11, 23), routineID: legs.id)])

        let free = try importing(plan(), profile: profile, routines: [legs])
        #expect(free.runs.first?.run.day == day(11, 24))
        let spaced = try importing(plan(sessionFields: #", "avoidDayAfterLowerBody": true"#), profile: profile,
                                   routines: [legs])
        #expect(spaced.issues.isEmpty)
        #expect(spaced.runs.first.map { $0.run.day != day(11, 24) } == true)
    }

    @Test func aHardRunTheDayAfterLegStrengthIsWarnedNotBlocked() throws {
        let legs = Routine(name: "Legs", exerciseIDs: [squat.id])
        let upper = Routine(name: "Upper", exerciseIDs: [bench.id])
        var profile = hybridProfile
        // Leg strength the Friday before the first Saturday long run, upper body before the second.
        profile.goal?.setStrengthSchedule([PlannedStrength(day: day(11, 27), routineID: legs.id),
                                           PlannedStrength(day: day(12, 4), routineID: upper.id)])
        let planned = try importing(plan(), profile: profile, routines: [legs, upper])
        #expect(planned.canImport)
        #expect(planned.warnings == [.hardRunAfterLegStrength(day: day(11, 28))])
    }

    @Test func aSessionWithoutAFreeDayIsLeftOutAndSaid() throws {
        let session = #"{"purpose": "easy", "durationMinutes": 20}"#
        let sessions = Array(repeating: session, count: 8).joined(separator: ", ")
        let text = """
            {"format": "overreach.plan", "version": 2, "startDate": "2026-11-23", "goal": {"kind": "hybrid"},
             "blocks": [{"id": "busy", "name": "Busy", "focus": "strength", "weeks": 1, "sessionsPerWeek": 0,
                         "runSessions": [\(sessions)]}]}
            """
        let planned = try importing(text, profile: hybridProfile)
        #expect(planned.runs.count == 7)
        #expect(planned.warnings.contains(.runSessionNotPlaced(block: "Busy", session: "s8", week: 1)))
    }

    /// A two-week block whose second week has the dose, with one interval session.
    private func dosedIntervals(minutes: Int, prescription: String) throws -> [PlannedRun] {
        let text = """
            {"format": "overreach.plan", "version": 2, "startDate": "2026-11-23", "goal": {"kind": "hybrid"},
             "blocks": [{"id": "b", "name": "B", "focus": "strength", "weeks": 2, "sessionsPerWeek": 0,
                         "weekAdjustments": [{"week": 2, "runDoseMultiplier": 0.8}],
                         "runSessions": [{"id": "iv", "purpose": "intervals", "durationMinutes": \(minutes),
                                          "prescription": {\(prescription)}}]}]}
            """
        let planned = try importing(text, profile: hybridProfile)
        #expect(planned.issues.isEmpty)
        #expect(planned.warnings.isEmpty)
        return planned.runs.map(\.run).sorted { $0.day < $1.day }
    }

    private func dosedDistanceIntervals(distanceMeters: Int, dose: Double, prescription: String) throws -> PlanImport {
        let text = """
            {"format": "overreach.plan", "version": 2, "startDate": "2026-11-23", "goal": {"kind": "hybrid"},
             "blocks": [{"id": "b", "name": "B", "focus": "strength", "weeks": 2, "sessionsPerWeek": 0,
                         "weekAdjustments": [{"week": 2, "runDoseMultiplier": \(dose)}],
                         "runSessions": [{"id": "iv", "purpose": "intervals", "distanceMeters": \(distanceMeters),
                                          "prescription": {\(prescription)}}]}]}
            """
        return try importing(text, profile: hybridProfile)
    }

    private func timed(_ run: PlannedRun) -> Int {
        let prescription = run.prescription
        let work = (prescription?.workSeconds ?? 0) + (prescription?.recoverySeconds ?? 0)
        let phases = (prescription?.warmUpMinutes ?? 0) + (prescription?.coolDownMinutes ?? 0)
        return Int((Double((prescription?.repetitions ?? 0) * work) / 60).rounded()) + phases
    }

    @Test func aDoseScalesTheRepetitionsSoTheStructureStillFits() throws {
        let fields = #""repetitions": 6, "workSeconds": 180, "recoverySeconds": 60, "warmUpMinutes": 3, "#
            + #""coolDownMinutes": 2, "intensityBasis": "perceivedEffort", "intensityTarget": 8"#
        let runs = try dosedIntervals(minutes: 30, prescription: fields)
        #expect(runs.count == 2)
        #expect(runs[0].durationMinutes == 30)
        #expect(runs[0].prescription?.repetitions == 6)
        #expect(runs[1].durationMinutes == 24)
        let week2 = try #require(runs[1].prescription)
        #expect(week2.repetitions == 5)
        #expect(week2.workSeconds == 180 && week2.recoverySeconds == 60)
        #expect(week2.warmUpMinutes == 3 && week2.coolDownMinutes == 2)
        #expect(week2.intensityTarget == 8)
        #expect(timed(runs[1]) <= 24 + PlanImporter.structureToleranceMinutes)
    }

    @Test func aDoseDropsMoreRepetitionsWhenTheWarmUpAndCoolDownDoNotShrink() throws {
        let fields = #""repetitions": 6, "workSeconds": 180, "recoverySeconds": 60, "warmUpMinutes": 10, "#
            + #""coolDownMinutes": 5"#
        let runs = try dosedIntervals(minutes: 40, prescription: fields)
        #expect(runs[1].durationMinutes == 32)
        #expect(runs[1].prescription?.repetitions == 4)
        #expect(timed(runs[1]) <= 32 + PlanImporter.structureToleranceMinutes)
    }

    @Test func aDoseFitsDistanceRepetitionsToTheScaledSessionTotal() throws {
        let planned = try dosedDistanceIntervals(distanceMeters: 3_000, dose: 0.5,
                                                 prescription: #""repetitions": 3, "workMeters": 1000"#)
        #expect(planned.issues.isEmpty)
        let runs = planned.runs.map(\.run).sorted { $0.day < $1.day }
        #expect(runs[1].distanceMeters == 1_500)
        #expect(runs[1].prescription?.repetitions == 1)
        #expect(planned.warnings.isEmpty)
    }

    @Test func distanceFittingCountsDistanceBasedRecovery() throws {
        let planned = try dosedDistanceIntervals(distanceMeters: 1_600, dose: 0.5,
            prescription: #""repetitions": 3, "workMeters": 400, "recoveryMeters": 200"#)
        #expect(planned.issues.isEmpty)
        let run = try #require(planned.runs.max { $0.run.day < $1.run.day })
        #expect(run.run.distanceMeters == 800)
        #expect(run.run.prescription?.repetitions == 1)
        #expect(planned.warnings.isEmpty)
    }

    @Test func oneDistanceRepetitionRemainsAndWarnsWhenItCannotFit() throws {
        let planned = try dosedDistanceIntervals(distanceMeters: 1_000, dose: 0.5,
                                                 prescription: #""repetitions": 1, "workMeters": 2000"#)
        #expect(planned.issues.isEmpty)
        let run = try #require(planned.runs.max { $0.run.day < $1.run.day })
        #expect(run.run.distanceMeters == 500)
        #expect(run.run.prescription?.repetitions == 1)
        #expect(planned.warnings.contains(.runStructureOverDistance(
            day: run.run.day, structureMeters: 2_000, distanceMeters: 500
        )))
    }

    @Test func aRunWhoseStructureExceedsItsDurationOrDistanceIsWarnedAbout() throws {
        func warnings(_ run: String) throws -> [PlanWarning] {
            let text = #"{"format": "overreach.plan", "version": 2, "goal": {"kind": "hybrid"}, "runs": [{"day": "#
                + #""2026-11-25", \#(run)}]}"#
            return try importing(text, profile: hybridProfile).warnings
        }
        let over = try warnings(
            #""purpose": "intervals", "durationMinutes": 24, "prescription": {"repetitions": 6, "workSeconds": 180, "#
                + #""warmUpMinutes": 10, "coolDownMinutes": 5}"#
        )
        #expect(over == [.runStructureOverDuration(day: day(11, 25), structureMinutes: 33, durationMinutes: 24)])
        let fits = try warnings(
            #""purpose": "intervals", "durationMinutes": 34, "prescription": {"repetitions": 6, "workSeconds": 180, "#
                + #""warmUpMinutes": 10, "coolDownMinutes": 5}"#
        )
        #expect(fits.isEmpty)
        let mixed = try warnings(
            #""purpose": "intervals", "durationMinutes": 20, "prescription": {"repetitions": 6, "workMeters": 400, "#
                + #""warmUpMinutes": 10}"#
        )
        #expect(mixed.isEmpty)
        let distance = try warnings(
            #""purpose": "intervals", "distanceMeters": 3000, "prescription": {"repetitions": 6, "workMeters": 400, "#
                + #""recoveryMeters": 200}"#
        )
        #expect(distance == [
            .runStructureOverDistance(day: day(11, 25), structureMeters: 3_600, distanceMeters: 3_000)
        ])
        let enough = try warnings(
            #""purpose": "intervals", "distanceMeters": 5000, "prescription": {"repetitions": 6, "workMeters": 400, "#
                + #""recoveryMeters": 200}"#
        )
        #expect(enough.isEmpty)
    }

    @Test func aBlockWithoutStrengthIsARestWeekOnlyInVersionTwo() throws {
        let rest = #"{"format": "overreach.plan", "version": VERSION, "blocks": [{"focus": "strength", "weeks": 1, "#
            + #""sessionsPerWeek": 0}]}"#
        let version2 = try importing(rest.replacingOccurrences(of: "VERSION", with: "2"))
        #expect(version2.issues.isEmpty)
        #expect(version2.blocks.first?.isStrengthRest == true)
        #expect(version2.blocks.first?.requiredSessionsPerWeek == 0)
        let version1 = try importing(rest.replacingOccurrences(of: "VERSION", with: "1"))
        #expect(invalidFields(version1.issues) == ["blocks[0].sessionsPerWeek"])
    }

    @Test func wrongValuesAreReportedOnceWithTheirPath() throws {
        let text = """
            {"format": "overreach.plan", "version": 2, "goal": {"kind": "hybrid"},
             "routines": [{"id": "a", "name": "A", "kind": "yoga", "exercises": ["Squat (Barbell)"],
                           "prescriptions": [{"exercise": "Squat (Barbell)", "hold": {"sets": 3, "seconds": 30}}]}],
             "blocks": [{"name": "No id", "focus": "strength", "weeks": 2, "sessionsPerWeek": 3,
                         "minSessionsPerWeek": 4, "weekAdjustments": [{"week": 5}],
                         "runSessions": [{"purpose": "easy"}]},
                        {"id": "b", "focus": "strength", "weeks": 2,
                         "runSessions": [{"purpose": "race"}, {"purpose": "easy", "preferredDays": ["someday"]}]}],
             "runs": [{"day": "2026-11-20", "purpose": "easy", "prescription": {"recovery": "walk"}}]}
            """
        let planned = try importing(text, profile: hybridProfile)
        #expect(invalidFields(planned.issues) == [
            "routines[0].kind", "routines[0].prescriptions[0].hold", "blocks[0].minSessionsPerWeek",
            "blocks[0].weekAdjustments[0].week", "blocks[0].id", "blocks[1].runSessions[0].purpose",
            "blocks[1].runSessions[1].preferredDays[0]", "runs[0].prescription.repetitions",
        ])
        #expect(!planned.canImport)
    }

    @Test func holdsGiveTimedSetsInsteadOfAScheme() throws {
        let text = """
            {"format": "overreach.plan", "version": 2,
             "routines": [{"id": "core", "name": "Core", "kind": "mobility", "exercises": ["Plank"],
                           "prescriptions": [{"exercise": "Plank", "hold": {"sets": 3, "seconds": 45}}]}]}
            """
        let planned = try importing(text)
        #expect(planned.issues.isEmpty)
        let core = try #require(planned.routines.first?.routine)
        #expect(core.effectiveKind == .mobility)
        #expect(core.hold(for: plank.id) == RoutineHold(exerciseID: plank.id, sets: 3, seconds: 45))
        #expect(core.prescriptions.isEmpty)
    }

    @Test func versionOneReportsTheNewBlockFieldsAsIgnored() throws {
        let text = """
            {"format": "overreach.plan", "version": 1,
             "blocks": [{"focus": "strength", "weeks": 1, "runSessions": [], "maxSessionsPerWeek": 3}]}
            """
        let planned = try importing(text)
        #expect(planned.warnings.contains(.ignoredField("blocks[0].runSessions")))
        #expect(planned.warnings.contains(.ignoredField("blocks[0].maxSessionsPerWeek")))
        #expect(planned.blocks.first?.maxSessionsPerWeek == nil)
    }
}
