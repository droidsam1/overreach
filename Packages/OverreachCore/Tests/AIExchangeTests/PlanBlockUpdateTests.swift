@testable import AIExchange
import Domain
import Foundation
import Testing

/// A block sent again replaces the stored block, its run sessions included: future runs it no longer places are
/// removed and listed, completed and moved runs stay, and the context gives the sessions back (ADR-0054).
@Suite("Updating a block with run sessions (v2)")
struct PlanBlockUpdateTests {
    private let squat = Exercise(name: "Squat (Barbell)", primaryMuscles: [.quadriceps], equipment: .barbell)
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
        return PlanImporter.plan(message, exercises: [squat], routines: [], settings: [:], profile: profile,
                                 today: today, calendar: calendar)
    }

    private func confirming(_ planned: PlanImport, on profile: AthleteProfile) -> AthleteProfile {
        var updated = profile
        updated.goal = planned.applying(to: profile.goal)
        updated.declaredBlocks = planned.applying(to: profile.declaredBlocks)
        return updated
    }

    private let easy = #"{"id": "easy", "purpose": "easy", "durationMinutes": 20, "preferredDays": ["tuesday"]}"#
    private let long = #"{"id": "long", "purpose": "long", "distanceMeters": 3000, "preferredDays": ["saturday"], "#
        + #""required": false}"#

    /// Block "base" from Monday 23 November with the given weeks and run sessions.
    private func plan(mode: String, weeks: Int = 2, sessions: [String]?) -> String {
        let runSessions = sessions.map { #", "runSessions": [\#($0.joined(separator: ", "))]"# } ?? ""
        return """
            {"format": "overreach.plan", "version": 2, "mode": "\(mode)", "startDate": "2026-11-23",
             "blocks": [{"id": "base", "name": "Base", "focus": "strength", "weeks": \(weeks),
                         "sessionsPerWeek": 2\(runSessions)}]}
            """
    }

    /// The athlete's profile after confirming the two-session plan.
    private func planned() throws -> AthleteProfile {
        let profile = AthleteProfile(goal: TrainingGoal(kind: .hybrid, running: RunningGoal(distanceMeters: 5_000)))
        return confirming(try importing(plan(mode: "replace", sessions: [easy, long]), profile: profile), on: profile)
    }

    private func removed(_ planned: PlanImport) -> [CalendarDay] {
        planned.runs.filter { $0.action == .remove }.map(\.run.day).sorted()
    }

    @Test func droppingASessionRemovesItsFutureRunsButKeepsAMovedOne() throws {
        var profile = try planned()
        var schedule = profile.goal?.scheduledRuns ?? []
        let saturday = try #require(schedule.firstIndex { $0.day == day(11, 28) })
        let original = schedule[saturday]
        schedule[saturday] = PlannedRun(id: original.id, day: day(11, 29), purpose: original.purpose,
                                        distanceMeters: original.distanceMeters, originalDay: original.day)
        profile.goal?.setRunningSchedule(schedule)

        let update = try importing(plan(mode: "extend", sessions: [easy]), profile: profile)
        #expect(update.issues.isEmpty)
        #expect(removed(update) == [day(12, 5)])
        let after = confirming(update, on: profile)
        #expect(after.goal?.scheduledRuns.map(\.day) == [day(11, 24), day(11, 29), day(12, 1)])
        #expect(after.declaredBlocks.first?.runSessions.map(\.key) == ["easy"])
    }

    @Test func aBlockSentWithoutRunSessionsLosesItsFutureSessionRuns() throws {
        let profile = try planned()
        for mode in ["extend", "replace"] {
            let update = try importing(plan(mode: mode, sessions: nil), profile: profile)
            #expect(update.issues.isEmpty, "\(mode)")
            #expect(removed(update) == [day(11, 24), day(11, 28), day(12, 1), day(12, 5)], "\(mode)")
            #expect(confirming(update, on: profile).goal?.scheduledRuns.isEmpty == true, "\(mode)")
        }
    }

    @Test func aShorterBlockRemovesTheRunsOfItsLastWeek() throws {
        let profile = try planned()
        let update = try importing(plan(mode: "extend", weeks: 1, sessions: [easy, long]), profile: profile)
        #expect(removed(update) == [day(12, 1), day(12, 5)])
        #expect(update.runs.filter { $0.action == .update }.count == 2)
    }

    @Test func pastAndCompletedRunsAreNeverRemoved() throws {
        var profile = try planned()
        var schedule = profile.goal?.scheduledRuns ?? []
        let activity = RunActivity(id: "garmin-1", source: .garmin, startedAt: day(11, 24).startDate(in: calendar),
                                   durationSeconds: 1_200, distanceMeters: 3_000)
        schedule[0] = schedule[0].updatingCompletion(PlannedRunCompletion(activity))
        profile.goal?.setRunningSchedule(schedule)
        let update = try importing(plan(mode: "extend", sessions: nil), profile: profile)
        #expect(!removed(update).contains(day(11, 24)))
    }

    @Test func blocksAndRunsNotSentInExtendModeStayUntouched() throws {
        let profile = try planned()
        let other = """
            {"format": "overreach.plan", "version": 2, "mode": "extend",
             "blocks": [{"id": "next", "name": "Next", "focus": "strength", "weeks": 1, "sessionsPerWeek": 2}]}
            """
        let update = try importing(other, profile: profile)
        #expect(update.issues.isEmpty)
        #expect(update.runs.isEmpty)
        #expect(confirming(update, on: profile).goal?.scheduledRuns == profile.goal?.scheduledRuns)
    }

    @Test func theContextGivesTheSessionsBackSoTheSameBlockChangesNothing() throws {
        let profile = try planned()
        let pack = ContextPackBuilder.build(
            ContextInput(exercises: [squat], routines: [], profile: profile),
            period: today.adding(days: -27, calendar: calendar)...today, now: Date(), calendar: calendar
        )
        let sessions = try #require(pack.athlete.declaredBlocks.first?.runSessions)
        #expect(sessions.map(\.id) == ["easy", "long"])
        #expect(sessions.map(\.required) == [nil, false])
        #expect(sessions.map(\.preferredDays) == [["tuesday"], ["saturday"]])

        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        let copied = try sessions.map { try #require(String(data: try encoder.encode($0), encoding: .utf8)) }
        let again = try importing(plan(mode: "extend", sessions: copied), profile: profile)
        #expect(again.issues.isEmpty)
        #expect(removed(again).isEmpty)
        #expect(confirming(again, on: profile) == profile)
    }

    @Test func blocksSavedBeforeRunSessionsStillDecode() throws {
        let json = #"{"focus":"strength","start":{"year":2026,"month":11,"day":23},"isDeclared":true}"#
        let block = try JSONDecoder().decode(TrainingBlock.self, from: Data(json.utf8))
        #expect(block.runSessions.isEmpty)
        let stored = try #require(try planned().declaredBlocks.first)
        #expect(try JSONDecoder().decode(TrainingBlock.self, from: JSONEncoder().encode(stored)) == stored)
    }
}
