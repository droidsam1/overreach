import Analytics
import Domain
import Fixtures
import Foundation
import PresentationKit
import Testing
@testable import TodayPresentation

private struct StepsSource: MetricsSource {
    let kind = DataSourceKind.garmin
    let days: [DailyMetrics]
    func isAvailable() async -> Bool { true }
    func requestAccess() async {}
    func dailyMetrics(in range: ClosedRange<CalendarDay>) async throws -> [DailyMetrics] {
        days.filter { range.contains($0.day) }
    }
    func runs(from start: Date, to end: Date) async throws -> [RunActivity] { [] }
}

private struct WalksSource: ActivitySource {
    let walks: [WalkBout]
    var fails = false
    func dailyActivity(in range: ClosedRange<CalendarDay>) async throws -> [DailyActivity] {
        if fails { throw CocoaError(.fileReadUnknown) }
        return [DailyActivity(day: range.upperBound, walks: walks)]
    }
}

@MainActor
@Suite("Today: steps and walks against the usual day")
struct TodayMovementTests {
    private let now = Date(timeIntervalSince1970: 1_790_000_000)
    private let calendar = Calendar(identifier: .gregorian)
    private let format = Format(locale: Locale(identifier: "en_US"))
    private var today: CalendarDay { CalendarDay(now, calendar: calendar) }

    /// Four weeks at 9,000 steps, then `recent` for the last three complete days, and 1,200 steps so far today.
    private func source(recent: Int) -> StepsSource {
        let days = (-28...0).map { offset in
            var metrics = DailyMetrics(day: today.adding(days: offset, calendar: calendar), sources: [.garmin])
            metrics.steps = offset == 0 ? 1_200 : offset >= -3 ? recent : 9_000
            return metrics
        }
        return StepsSource(days: days)
    }

    /// The same walk recorded by Apple Health and Garmin every day, except yesterday's long hike.
    private func walks(hikeMinutes: Double) -> [WalkBout] {
        (-28 ... -1).flatMap { offset -> [WalkBout] in
            let start = today.adding(days: offset, calendar: calendar).startDate(in: calendar)
                .addingTimeInterval(8 * 3_600)
            let minutes = offset == -1 ? hikeMinutes : 30
            return [WalkBout(start: start, durationSeconds: minutes * 60, source: .garmin),
                    WalkBout(start: start.addingTimeInterval(60), durationSeconds: minutes * 60, source: .appleHealth)]
        }
    }

    @Test func stepsCompareWithTheUsualDayOnceThereIsEnoughHistory() async {
        let model = TodayModel(sources: [source(recent: 9_000)], calendar: calendar, format: format)
        await model.load(now: now)
        #expect(model.stepsCaption == "Usually 9,000 a day")
        #expect(model.movementNotes.isEmpty)
    }

    @Test func aLongHikeYesterdayIsMentionedOnceAcrossSources() async {
        let model = TodayModel(sources: [source(recent: 9_000)],
                               activity: [WalksSource(walks: walks(hikeMinutes: 150))], calendar: calendar,
                               format: format)
        await model.load(now: now)
        #expect(model.movementNotes == [MovementNote(
            text: "Yesterday you walked 150 min, 120 min more than usual. "
                + "Your legs may be more tired for leg work or a run.",
            evidence: "coaching heuristic"
        )])
    }

    @Test func threeVeryLowDaysSuggestAWalk() async {
        let model = TodayModel(sources: [source(recent: 2_000)], calendar: calendar, format: format)
        await model.load(now: now)
        #expect(model.movementNotes.map(\.text) == [
            "About 2,000 steps a day over the last 3 days, well under your usual 9,000. "
                + "Very little daily movement can blunt what you get from training: a walk today helps.",
        ])
    }

    @Test func aFailedWalkReadLeavesTheStepsAlone() async {
        let model = TodayModel(sources: [source(recent: 9_000)], activity: [WalksSource(walks: [], fails: true)],
                               calendar: calendar, format: format)
        await model.load(now: now)
        #expect(model.steps == 1_200)
        #expect(model.stepsCaption == "Usually 9,000 a day")
        #expect(model.movementNotes.isEmpty)
    }

    @Test func aWalkingSpikeAddsAWarmupCueForLegWorkAndRuns() {
        let squat = Exercise(name: "Squat", primaryMuscles: [.quadriceps])
        let routine = Routine(name: "Legs", exerciseIDs: [squat.id])
        let strength = PlannedStrength(day: today, routineID: routine.id)
        let strengthDay = MovementNote.Schedule(strength: strength, routine: routine, exercises: [squat], runs: [])
        let runDay = MovementNote.Schedule(strength: nil, routine: nil, exercises: [],
                                           runs: [PlannedRun(day: today, purpose: .tempo)])
        let restDay = MovementNote.Schedule(strength: PlannedStrength(day: today), routine: nil,
                                            exercises: [], runs: [])
        #expect(restDay.isRest)
        #expect(!restDay.hasLegSession)
        for schedule in [strengthDay, runDay] {
            #expect(!schedule.isRest)
            let notes = MovementNote.notes(
                signals: [.walkingSpike(day: today, minutes: 120, baselineMinutes: 30)],
                suggestsRecoveryWalk: false, routine: WalkingRoutine(), today: today, format: format,
                hasLegSession: schedule.hasLegSession
            )
            #expect(notes.last?.text ==
                    "Start with an easy warm-up and check how your legs feel before increasing the effort.")
        }
    }

    @Test func aUsualWalkDoesNotAddAdvice() async {
        let walk = WalkBout(start: now.addingTimeInterval(-2_400), durationSeconds: 1_800, source: .garmin)
        let model = TodayModel(sources: [source(recent: 9_000)],
                               activity: [WalksSource(walks: walks(hikeMinutes: 30) + [walk])],
                               calendar: calendar, format: format)
        await model.load(now: now)
        #expect(model.movementNotes.isEmpty)
    }

    @Test func aRedDayAsksToKeepTheDogWalksEasy() {
        let notes = { (routine: WalkingRoutine) in
            MovementNote.notes(signals: [], suggestsRecoveryWalk: true, routine: routine, today: self.today,
                               format: self.format).map(\.text)
        }
        #expect(notes(WalkingRoutine(hasDog: true, dogName: "Nanoq", walksAreFixed: true)) == [
            "Keep your walks with Nanoq easy today.",
        ])
        #expect(notes(WalkingRoutine(hasDog: true)) == [
            "Keep your walks with your dog easy today.",
        ])
        #expect(notes(WalkingRoutine(walksAreFixed: true)) == [
            "Keep your usual walks easy today. Easy movement eases soreness and fatigue a little more than full rest.",
        ])
        #expect(notes(WalkingRoutine()) == [
            "An easy 20–40 min walk can ease soreness and fatigue a little more than full rest.",
        ])
        #expect(MovementNote.notes(signals: [], suggestsRecoveryWalk: false, routine: WalkingRoutine(), today: today,
                                   format: format).isEmpty)
    }

    // MARK: Last heavy leg session

    private func legSession(daysAgo: Int, sets: Int = 8) -> StrengthSession {
        let squat = Exercise(name: "Squat", primaryMuscles: [.quadriceps])
        let start = now.addingTimeInterval(-Double(daysAgo) * 86_400)
        return StrengthSession(
            name: "Legs", startedAt: start, endedAt: start.addingTimeInterval(3_600),
            entries: [ExerciseEntry(
                exerciseID: squat.id, sets: Array(repeating: WorkoutSet(weightKg: 100, reps: 5, rpe: 8), count: sets)
            )]
        )
    }

    @Test func aHeavyLegSessionWithinThreeDaysIsNamedAsTheLikelySourceOfSoreness() {
        let two = MovementNote.legSession(.init(day: today, daysSince: 2), soreness: nil, format: format)
        #expect(two?.text == "Your last heavy leg session was 2 days ago. Soreness 1–3 days after is expected; "
            + "keep today easy or walk.")
        #expect(two?.evidence == "coaching heuristic")
        #expect(MovementNote.legSession(.init(day: today, daysSince: 3), soreness: 3, format: format)?.text
            == two.map { $0.text.replacingOccurrences(of: "2 days", with: "3 days") })
    }

    @Test func sorenessBeyondSeventyTwoHoursSuggestsAnEasierDay() {
        let note = MovementNote.legSession(.init(day: today, daysSince: 4), soreness: 2, format: format)
        #expect(note?.text == "Your last heavy leg session was 4 days ago and your legs are still sore. "
            + "Soreness usually fades within about 3 days, so make today easier: no hard run, lighter or no leg "
            + "work, an easy walk. If the pain is in a joint or tendon, or does not settle, ask a doctor or physio.")
        #expect(note?.evidence == "coaching heuristic")
        #expect(MovementNote.legSession(.init(day: today, daysSince: 7), soreness: 3, format: format) != nil)
        // Not sore enough, or the threshold is not reached yet: no easier-day advice.
        #expect(MovementNote.legSession(.init(day: today, daysSince: 4), soreness: 1, format: format) == nil)
        #expect(MovementNote.legSession(.init(day: today, daysSince: 3), soreness: 2, format: format)?.text
            .contains("expected") == true)
    }

    @Test func theLingeringSorenessThresholdIsConfigurable() {
        var settings = LowerBodyLoad.Settings()
        settings.lingeringSorenessDays = 6
        let five = MovementNote.legSession(.init(day: today, daysSince: 5), soreness: 2, format: format,
                                           settings: settings)
        #expect(five?.text == "Your last heavy leg session was 5 days ago.")
        #expect(MovementNote.legSession(.init(day: today, daysSince: 6), soreness: 2, format: format,
                                        settings: settings)?.text.contains("make today easier") == true)
    }

    @Test func lingeringSorenessShowsTheEasierDayNoteInToday() async {
        let squat = Exercise(name: "Squat", primaryMuscles: [.quadriceps])
        var session = legSession(daysAgo: 5)
        session.entries[0].exerciseID = squat.id
        let store = TestStore(exercises: [squat], sessions: [session])
        let model = TodayModel(
            sources: [source(recent: 9_000)], checkIns: CheckInStore([CheckIn(day: today, soreness: 3)]),
            workouts: store, exercises: store, calendar: calendar, format: format
        )
        await model.load(now: now)
        #expect(model.movementNotes.contains { $0.text.contains("make today easier") })
    }

    @Test func sorenessThatRisesOnDayThreeSuggestsAnEasierDay() {
        func note(day: Int, soreness: Int, previous: Int?) -> String? {
            MovementNote.legSession(.init(day: today, daysSince: day), soreness: soreness,
                                    previousSoreness: previous, format: format)?.text
        }
        #expect(note(day: 3, soreness: 2, previous: 1)?.contains("more sore than yesterday") == true)
        // Unchanged, falling, unknown, mild or on another day: no easier-day advice.
        #expect(note(day: 3, soreness: 2, previous: 2)?.contains("Make today easier") == false)
        #expect(note(day: 3, soreness: 2, previous: 3)?.contains("Make today easier") == false)
        #expect(note(day: 3, soreness: 2, previous: nil)?.contains("Make today easier") == false)
        #expect(note(day: 3, soreness: 1, previous: 0)?.contains("Make today easier") == false)
        #expect(note(day: 2, soreness: 3, previous: 1)?.contains("Make today easier") == false)
    }

    @Test func todayComparesSorenessWithYesterdaysCheckIn() async {
        let squat = Exercise(name: "Squat", primaryMuscles: [.quadriceps])
        var session = legSession(daysAgo: 3)
        session.entries[0].exerciseID = squat.id
        let store = TestStore(exercises: [squat], sessions: [session])
        let yesterday = today.adding(days: -1, calendar: calendar)
        let model = TodayModel(
            sources: [source(recent: 9_000)],
            checkIns: CheckInStore([CheckIn(day: yesterday, soreness: 1), CheckIn(day: today, soreness: 3)]),
            workouts: store, exercises: store, calendar: calendar, format: format
        )
        await model.load(now: now)
        #expect(model.movementNotes.contains { $0.text.contains("more sore than yesterday") })
    }

    @Test func laterSorenessStatesTheFactWithoutClaimingAnything() {
        let settings = { var value = LowerBodyLoad.Settings(); value.lingeringSorenessDays = 8; return value }()
        let note = MovementNote.legSession(.init(day: today, daysSince: 5), soreness: 2, format: format,
                                           settings: settings)
        #expect(note?.text == "Your last heavy leg session was 5 days ago.")
        #expect(MovementNote.legSession(.init(day: today, daysSince: 5), soreness: 1, format: format) == nil)
        #expect(MovementNote.legSession(.init(day: today, daysSince: 5), soreness: nil, format: format) == nil)
    }

    @Test func noNoteForTodayForOldSessionsOrWithoutOne() {
        #expect(MovementNote.legSession(.init(day: today, daysSince: 0), soreness: 3, format: format) == nil)
        #expect(MovementNote.legSession(.init(day: today, daysSince: 8), soreness: 3, format: format) == nil)
        #expect(MovementNote.legSession(nil, soreness: 3, format: format) == nil)
    }

    @Test func todayShowsTheLastHeavyLegSessionInItsMovementNotes() async {
        let squat = Exercise(name: "Squat", primaryMuscles: [.quadriceps])
        var session = legSession(daysAgo: 2)
        session.entries[0].exerciseID = squat.id
        let store = TestStore(exercises: [squat], sessions: [session])
        let model = TodayModel(
            sources: [source(recent: 9_000)], workouts: store, exercises: store, calendar: calendar, format: format
        )
        await model.load(now: now)
        #expect(model.movementNotes.map(\.text) == [
            "Your last heavy leg session was 2 days ago. Soreness 1–3 days after is expected; keep today easy or walk.",
        ])
    }
}
