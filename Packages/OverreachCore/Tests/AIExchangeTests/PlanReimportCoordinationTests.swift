@testable import AIExchange
import Domain
import Foundation
import Testing

/// Sending a plan again, or a partial update of one block, next to what the athlete already did and confirmed: runs
/// completed, moved or postponed, strength entries they dated themselves and optional runs (ADR-0054).
@Suite("Re-importing a plan with run sessions")
struct PlanReimportCoordinationTests {
    private let today = CalendarDay(year: 2026, month: 11, day: 19)  // a Thursday
    private let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC") ?? .current
        return calendar
    }()

    private func day(_ month: Int, _ day: Int) -> CalendarDay {
        CalendarDay(year: 2026, month: month, day: day)
    }

    private func importing(_ text: String, profile: AthleteProfile) throws -> PlanImport {
        let message = try PlanMessageReader.read(text).get()
        return PlanImporter.plan(message, exercises: [], routines: [], settings: [:], profile: profile,
                                 today: today, calendar: calendar)
    }

    private func confirming(_ planned: PlanImport, on profile: AthleteProfile) -> AthleteProfile {
        var updated = profile
        updated.goal = planned.applying(to: profile.goal)
        updated.declaredBlocks = planned.applying(to: profile.declaredBlocks)
        return updated
    }

    /// Block "base" from Monday 23 November: an easy run on Tuesday and an optional long run on Saturday.
    private func plan(mode: String, weeks: Int) -> String {
        """
        {"format": "overreach.plan", "version": 2, "mode": "\(mode)", "startDate": "2026-11-23",
         "blocks": [{"id": "base", "name": "Base", "focus": "strength", "weeks": \(weeks), "minSessionsPerWeek": 2,
                     "sessionsPerWeek": 2, "maxSessionsPerWeek": 3,
                     "runSessions": [
                       {"id": "easy", "purpose": "easy", "durationMinutes": 20, "preferredDays": ["tuesday"]},
                       {"id": "long", "purpose": "long", "distanceMeters": 3000, "preferredDays": ["saturday"],
                        "required": false}]}]}
        """
    }

    private struct LivedIn {
        let profile: AthleteProfile
        let kept: [PlannedRun]
        let entry: PlannedStrength
    }

    /// The plan confirmed, then lived in: a completed run, a moved optional run, a postponed run and a strength entry
    /// the athlete dated themselves.
    private func livedIn() throws -> LivedIn {
        let start = AthleteProfile(goal: TrainingGoal(kind: .hybrid, running: RunningGoal(distanceMeters: 5_000)))
        var profile = confirming(try importing(plan(mode: "replace", weeks: 2), profile: start), on: start)
        var schedule = profile.goal?.scheduledRuns ?? []
        func index(_ day: CalendarDay) throws -> Int { try #require(schedule.firstIndex { $0.day == day }) }

        let activity = RunActivity(id: "garmin-1", source: .garmin, startedAt: day(11, 24).startDate(in: calendar),
                                   durationSeconds: 1_200, distanceMeters: 3_000)
        let done = try index(day(11, 24))
        schedule[done] = schedule[done].updatingCompletion(PlannedRunCompletion(activity))
        let moved = try index(day(11, 28))
        let original = schedule[moved]
        schedule[moved] = PlannedRun(id: original.id, day: day(11, 29), purpose: original.purpose,
                                     distanceMeters: original.distanceMeters, originalDay: original.day,
                                     isOptional: original.isOptional)
        let postponed = try index(day(12, 1))
        let paused = schedule[postponed]
        schedule[postponed] = PlannedRun(id: paused.id, day: paused.day, purpose: paused.purpose,
                                         durationMinutes: paused.durationMinutes, postponed: true)
        profile.goal?.setRunningSchedule(schedule)
        let entry = PlannedStrength(day: day(11, 25), routineID: UUID())
        profile.goal?.setStrengthSchedule([entry])
        return LivedIn(profile: profile, kept: [schedule[done], schedule[moved], schedule[postponed]], entry: entry)
    }

    @Test func sendingTheSamePlanAgainKeepsEverythingTheAthleteDid() throws {
        let lived = try livedIn()
        for mode in ["replace", "extend"] {
            let again = try importing(plan(mode: mode, weeks: 2), profile: lived.profile)
            #expect(again.issues.isEmpty, "\(mode)")
            #expect(!again.runs.contains { $0.action == .remove }, "\(mode)")
            #expect(!again.runs.contains { run in lived.kept.contains { $0.id == run.run.id } }, "\(mode)")
            #expect(confirming(again, on: lived.profile) == lived.profile, "\(mode)")
        }
    }

    @Test func aPartialUpdateAddsTheNewWeekAndLeavesTheRestAlone() throws {
        let lived = try livedIn()
        let update = try importing(plan(mode: "extend", weeks: 3), profile: lived.profile)
        #expect(update.issues.isEmpty)
        #expect(!update.runs.contains { $0.action == .remove })

        let after = confirming(update, on: lived.profile)
        let runs = after.goal?.scheduledRuns ?? []
        for original in lived.kept {
            #expect(runs.first { $0.id == original.id } == original)
        }
        #expect(after.goal?.scheduledStrength == [lived.entry])
        // The long runs, kept or new, stay optional; the easy runs stay required.
        #expect(runs.filter { $0.purpose == .long }.allSatisfy { $0.isOptional })
        #expect(runs.filter { $0.purpose == .easy }.allSatisfy { !$0.isOptional })
        #expect(after.declaredBlocks.first?.runSessions.map(\.isOptional) == [false, true])
        // The third week has its own two runs; the first two weeks keep the four they had.
        #expect(runs.filter { $0.day >= day(12, 7) }.map(\.day) == [day(12, 8), day(12, 12)])
        #expect(runs.count == 6)
    }

    @Test func aPartialUpdateIsIdempotent() throws {
        let lived = try livedIn()
        let first = confirming(try importing(plan(mode: "extend", weeks: 3), profile: lived.profile),
                               on: lived.profile)
        let secondImport = try importing(plan(mode: "extend", weeks: 3), profile: first)
        #expect(secondImport.issues.isEmpty)
        #expect(secondImport.runs.allSatisfy { $0.action == .update })
        let second = confirming(secondImport, on: first)
        #expect(second == first)
        #expect(second.goal?.scheduledRuns.map(\.id) == first.goal?.scheduledRuns.map(\.id))
        #expect(second.goal?.scheduledRuns.map(\.day) == first.goal?.scheduledRuns.map(\.day))
    }

    @Test func aZeroSessionTravelWeekPlacesNoRunsAndMissesNothing() throws {
        let travel = """
            {"format": "overreach.plan", "version": 2, "startDate": "2026-11-23",
             "blocks": [{"id": "travel", "name": "Travel", "focus": "strength", "weeks": 1, "sessionsPerWeek": 0}]}
            """
        let start = AthleteProfile(goal: TrainingGoal(kind: .hybrid, running: RunningGoal(distanceMeters: 5_000)))
        let planned = try importing(travel, profile: start)
        #expect(planned.issues.isEmpty)
        #expect(planned.runs.isEmpty)
        #expect(planned.warnings.isEmpty)
        let block = try #require(planned.blocks.first)
        #expect(block.isStrengthRest && block.requiredSessionsPerWeek == 0 && block.runSessions.isEmpty)
    }
}
