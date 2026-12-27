import Domain
import Fixtures
import Foundation
import PresentationKit
import Testing
import TodayPresentation

private struct QuietSource: MetricsSource {
    var kind = DataSourceKind.appleHealth
    var cardio: [CardioActivity] = []
    var recordedRuns: [RunActivity] = []
    func isAvailable() async -> Bool { true }
    func dailyMetrics(in range: ClosedRange<CalendarDay>) async throws -> [DailyMetrics] { [] }
    func runs(from start: Date, to end: Date) async throws -> [RunActivity] { recordedRuns }
    func cardioActivities(from start: Date, to end: Date) async throws -> [CardioActivity] { cardio }
}

private struct WatchStrength: RecordedStrengthSource {
    let activity: RecordedStrengthActivity
    func strengthActivities(from start: Date, to end: Date) async -> [RecordedStrengthActivity] {
        [activity].filter { (start...end).contains($0.startedAt) }
    }
}

/// The "Your week" card of Today (ADR-0042).
@MainActor
@Suite("Today: your week")
struct TodayWeekProgressTests {
    private let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0) ?? .current
        calendar.firstWeekday = 2
        return calendar
    }()
    private let format = Format(locale: Locale(identifier: "en_US"))

    /// Wednesday 18 November 2026 at noon: the week runs from Monday 16 to Sunday 22.
    private var now: Date { day(18).startDate(in: calendar).addingTimeInterval(12 * 3_600) }

    private func day(_ number: Int) -> CalendarDay {
        let date = calendar.date(from: DateComponents(year: 2026, month: 11, day: number)) ?? .distantPast
        return CalendarDay(date, calendar: calendar)
    }

    private func finished(_ routine: Routine, on number: Int) -> StrengthSession {
        let start = day(number).startDate(in: calendar).addingTimeInterval(8 * 3_600)
        return StrengthSession(
            name: routine.name, startedAt: start, endedAt: start.addingTimeInterval(3_600), routineID: routine.id
        )
    }

    private func model(
        strength: [PlannedStrength] = [], runs: [PlannedRun] = [], routines: [Routine] = [],
        sessions: [StrengthSession] = [], restDays: [CalendarDay] = [], block: TrainingBlock? = nil,
        sources: [any MetricsSource] = [QuietSource()], recordedStrength: (any RecordedStrengthSource)? = nil
    ) async throws -> TodayModel {
        var goal = TrainingGoal(kind: .hybrid)
        goal.setStrengthSchedule(strength)
        goal.setRunningSchedule(runs)
        let store = TestStore(sessions: sessions, routines: routines)
        try await store.save(AthleteProfile(goal: goal, declaredBlocks: block.map { [$0] } ?? [], restDays: restDays))
        let model = TodayModel(
            sources: sources, profiles: store, workouts: store, recordedStrength: recordedStrength,
            routines: store, calendar: calendar,
            format: format
        )
        await model.load(now: now)
        return model
    }

    @Test func withoutAPlanOrTrainingThereIsNoCard() async throws {
        #expect(try await model().yourWeek == nil)
    }

    @Test func watchOnlyStrengthAppearsOnLiftAndMixedDays() async throws {
        let upper = Routine(name: "Upper")
        let watch = WatchStrength(activity: RecordedStrengthActivity(
            id: "lift", source: .garmin, startedAt: day(17).startDate(in: calendar).addingTimeInterval(8 * 3_600),
            durationSeconds: 3_600
        ))
        let strength = [PlannedStrength(day: day(17), routineID: upper.id)]
        let lift = try await model(strength: strength, routines: [upper], recordedStrength: watch)
        let liftWeek = try #require(lift.yourWeek)
        #expect(liftWeek.days[1].state == .strengthDone)
        #expect(liftWeek.days[1].accessibilityLabel.contains("Strength done"))
        #expect(liftWeek.fraction == 0)

        let start = day(17).startDate(in: calendar).addingTimeInterval(6 * 3_600)
        let run = RunActivity(
            id: "run", source: .garmin, startedAt: start, durationSeconds: 1_500, distanceMeters: 4_000
        )
        let mixed = try await model(
            strength: strength, routines: [upper], sources: [QuietSource(kind: .garmin, recordedRuns: [run])],
            recordedStrength: watch
        )
        let mixedDay = try #require(mixed.yourWeek).days[1]
        #expect(mixedDay.state == .bothDone)
        #expect(mixedDay.runBadge == nil)
        #expect(mixedDay.accessibilityLabel.contains("Strength and run done"))
    }

    @Test func watchOnlyStrengthOnAnUnplannedDayIsNotUnloggedRestOnTheStrip() async throws {
        let upper = Routine(name: "Upper")
        let watch = WatchStrength(activity: RecordedStrengthActivity(
            id: "lift", source: .garmin, startedAt: day(17).startDate(in: calendar).addingTimeInterval(8 * 3_600),
            durationSeconds: 3_600
        ))
        let loaded = try await model(sessions: [finished(upper, on: 16)], recordedStrength: watch)
        let cell = try #require(loaded.yourWeek).days[1]

        #expect(cell.state == .strengthDone)
        #expect(!cell.accessibilityLabel.contains("Rest, not logged"))
    }

    @Test func watchStrengthAndRunOnAnUnplannedDayShowBothOnTheStrip() async throws {
        let start = day(17).startDate(in: calendar).addingTimeInterval(6 * 3_600)
        let watch = WatchStrength(activity: RecordedStrengthActivity(
            id: "lift", source: .garmin, startedAt: start.addingTimeInterval(2 * 3_600), durationSeconds: 3_600
        ))
        let run = RunActivity(
            id: "run", source: .garmin, startedAt: start, durationSeconds: 1_500, distanceMeters: 4_000
        )
        let loaded = try await model(
            sources: [QuietSource(kind: .garmin, recordedRuns: [run])], recordedStrength: watch
        )
        let cell = try #require(loaded.yourWeek).days[1]

        #expect(cell.state == .bothDone)
        #expect(cell.accessibilityLabel.contains("Strength and run done"))
        let titles = cell.detail.activities.map(\.title)
        #expect(titles.contains(RecordedSport.strength.displayName))
        #expect(titles.count == 2)
    }

    @Test func aWeekWithOnlyCardioShowsRecordedActivitiesOnToday() async throws {
        let ride = CardioActivity(
            id: "1", source: .garmin, kind: .indoorCycling, name: "Evening spin",
            startedAt: now.addingTimeInterval(-3_600), durationSeconds: 2_400
        )
        let previousWeekSwim = CardioActivity(
            id: "2", source: .garmin, kind: .swimming,
            startedAt: day(15).startDate(in: calendar), durationSeconds: 1_800
        )
        let model = TodayModel(
            sources: [QuietSource(kind: .garmin, cardio: [ride, previousWeekSwim])], calendar: calendar, format: format
        )
        await model.load(now: now)
        #expect(model.recordedCardioThisWeek == [CardioActivitySummary(ride, format: format)])
        let week = try #require(model.yourWeek)
        let today = try #require(week.days.first { $0.isToday })
        #expect(today.state == .cardioDone && today.recordedSports == [.cycling])
        #expect(model.visibleBlocks.contains(.scheduledPlan))
        #expect(model.links.contains(.history))
    }

    @Test func aRideDayIsCountedOnceAndShownAsActivityInsteadOfImpliedRest() async throws {
        let upper = Routine(name: "Upper")
        let start = day(17).startDate(in: calendar).addingTimeInterval(8 * 3_600)
        let rides = ["morning", "noon"].enumerated().map { index, id in
            CardioActivity(
                id: id, source: .garmin, kind: .indoorCycling,
                startedAt: start.addingTimeInterval(Double(index) * 3_600), durationSeconds: 1_800
            )
        }
        let source = QuietSource(kind: .garmin, cardio: rides)
        let loaded = try await model(sessions: [finished(upper, on: 16)], sources: [source])
        let week = try #require(loaded.yourWeek)
        let rideDay = try #require(week.days.first { $0.id == day(17) })
        #expect(rideDay.state == .cardioDone)
        #expect(rideDay.recordedSports == [.cycling])
        #expect(rideDay.accessibilityLabel.contains("Recorded: Cycling"))
        #expect(week.summary == "Days trained this week: 2")

        let plannedRideDay = try await model(
            strength: [PlannedStrength(day: day(17), routineID: upper.id)], routines: [upper], sources: [source]
        )
        let scheduledWeek = try #require(plannedRideDay.yourWeek)
        #expect(scheduledWeek.days.first { $0.id == day(17) }?.state == .missed)
        #expect(scheduledWeek.fraction == 0)
    }

    @Test func theWeekCircleKeepsAllRecordedSportsOnAMixedDay() async throws {
        let upper = Routine(name: "Upper")
        let start = day(17).startDate(in: calendar).addingTimeInterval(6 * 3_600)
        let cardio = [CardioActivity.Kind.indoorCycling, .cycling, .swimming].enumerated().map { index, kind in
            CardioActivity(
                id: String(index), source: .garmin, kind: kind, startedAt: start, durationSeconds: 1_800
            )
        }
        let run = RunActivity(
            id: "run", source: .garmin, startedAt: start, durationSeconds: 1_500, distanceMeters: 4_000
        )
        let source = QuietSource(kind: .garmin, cardio: cardio, recordedRuns: [run])
        let loaded = try await model(sessions: [finished(upper, on: 17)], sources: [source])
        let week = try #require(loaded.yourWeek)
        let mixedDay = try #require(week.days.first { $0.id == day(17) })
        #expect(mixedDay.state == .bothDone)
        #expect(mixedDay.recordedSports == [.strength, .running, .cycling, .swimming])
        #expect(mixedDay.accessibilityLabel.contains("Strength and run done"))
        #expect(mixedDay.accessibilityLabel.contains("Cycling"))
        #expect(mixedDay.accessibilityLabel.contains("Swimming"))
        #expect(week.completedSessions.count == 2)
        #expect(week.completedSessions.allSatisfy {
            $0.recordedSports == [.strength, .running, .cycling, .swimming]
        })
        #expect(week.summary == "Days trained this week: 1")
    }

    @Test func anOptionalRunStaysVisibleInAWeekWithOnlyARideRecorded() async throws {
        let ride = CardioActivity(
            id: "ride", source: .garmin, kind: .indoorCycling,
            startedAt: now.addingTimeInterval(-3_600), durationSeconds: 1_800
        )
        let loaded = try await model(
            runs: [PlannedRun(day: day(20), purpose: .easy, durationMinutes: 20, isOptional: true)],
            sources: [QuietSource(kind: .garmin, cardio: [ride])]
        )
        let week = try #require(loaded.yourWeek)
        #expect(week.days.first { $0.id == day(20) }?.state == .plannedOptionalRun)
        #expect(week.days.first { $0.id == day(18) }?.recordedSports == [.cycling])
        #expect(week.summary == "Days trained this week: 1")
    }

    @Test func aPlannedWeekShowsDaysProgressAndTodaysSession() async throws {
        let upper = Routine(name: "Upper")
        let lower = Routine(name: "Lower")
        let loaded = try await model(
            strength: [
                PlannedStrength(day: day(16), routineID: lower.id), PlannedStrength(day: day(18), routineID: upper.id),
            ],
            routines: [upper, lower], sessions: [finished(lower, on: 16)],
            block: TrainingBlock(focus: .strength, start: day(9), plannedWeeks: 4, isDeclared: true)
        )
        let week = try #require(loaded.yourWeek)

        #expect(week.days.count == 7)
        #expect(week.days.map(\.label) == ["M", "T", "W", "T", "F", "S", "S"])
        #expect(week.days[0].state == .strengthDone)
        #expect(week.days[2].state == .plannedStrength && week.days[2].isToday)
        #expect(week.blockTitle == "Strength block · week 2 of 4 · Nov 16, 2026–Nov 22, 2026")
        #expect(week.fraction == 0.5)
        #expect(week.strengthSegment == 0.5 && week.runSegment == 0)
        #expect(week.summary == "1 of 2 sessions · today completes this week's strength")
        #expect(week.session?.title == "Strength · Upper")
        #expect(week.session?.tag == .today)
    }

    @Test func weeklyReviewListsEachPlannedOccurrenceAndCompletedStrengthSession() async throws {
        let upper = Routine(name: "Upper")
        let session = finished(upper, on: 16)
        let todayStrength = PlannedStrength(day: day(18), routineID: upper.id)
        let todayRun = PlannedRun(day: day(18), purpose: .easy)
        let laterRun = PlannedRun(day: day(20), purpose: .long)
        let loaded = try await model(
            strength: [todayStrength], runs: [todayRun, laterRun], routines: [upper], sessions: [session]
        )
        let week = try #require(loaded.yourWeek)

        #expect(Set(week.plannedOccurrences.map(\.id)) == [todayStrength.id, todayRun.id, laterRun.id])
        #expect(Set(week.otherPlannedOccurrences.map(\.id)) == [todayRun.id, laterRun.id])
        #expect(week.completedSessions.map(\.id) == ["strength:\(session.id)"])
        #expect(week.plannedOccurrences.first(where: { $0.id == todayStrength.id })?.status == nil)
    }

    @Test func dayDetailsNameEachActivityAndItsState() async throws {
        let upper = Routine(name: "Upper")
        let lower = Routine(name: "Lower")
        let ride = CardioActivity(
            id: "ride", source: .garmin, kind: .cycling, name: "Morning ride",
            startedAt: day(17).startDate(in: calendar).addingTimeInterval(3_600), durationSeconds: 1_800
        )
        let swim = CardioActivity(
            id: "swim", source: .garmin, kind: .swimming, name: "Pool",
            startedAt: day(17).startDate(in: calendar).addingTimeInterval(7_200), durationSeconds: 1_800
        )
        let loaded = try await model(
            strength: [PlannedStrength(day: day(16), routineID: lower.id),
                       PlannedStrength(day: day(17), routineID: upper.id)],
            runs: [PlannedRun(day: day(20), purpose: .easy, isOptional: true)],
            routines: [upper, lower], sessions: [finished(lower, on: 16)],
            sources: [QuietSource(kind: .garmin, cardio: [ride, swim])]
        )
        let days = try #require(loaded.yourWeek).days
        let monday = try #require(days.first { $0.id == day(16) })
        let tuesday = try #require(days.first { $0.id == day(17) })
        let friday = try #require(days.first { $0.id == day(20) })
        #expect(monday.detail.activities.count == 1)
        #expect(monday.detail.activities.first?.state == "Completed")
        #expect(tuesday.detail.activities.contains { $0.title.contains("Upper") && $0.state == "Missed" })
        #expect(tuesday.detail.activities.contains { $0.title == "Morning ride" && $0.state == "Completed" })
        #expect(tuesday.detail.activities.contains { $0.title == "Pool" && $0.state == "Completed" })
        #expect(friday.detail.activities.first?.state == "Optional")
    }

    @Test func todaysSessionShowsItsUsualLength() async throws {
        let upper = Routine(name: "Upper")
        let loaded = try await model(
            strength: [PlannedStrength(day: day(18), routineID: upper.id)], routines: [upper],
            sessions: [finished(upper, on: 16)]
        )

        #expect(loaded.yourWeek?.session?.detail == "~60 min")
    }

    @Test func restLoggedCountsAsACompletedDayWithoutAStreak() async throws {
        let upper = Routine(name: "Upper")
        let loaded = try await model(
            strength: [PlannedStrength(day: day(20), routineID: upper.id)], routines: [upper], restDays: [day(17)]
        )
        let week = try #require(loaded.yourWeek)

        #expect(week.days[1].state == .restLogged)
        #expect(week.summary == "0 of 1 sessions")
    }

    @Test func todayAlreadyDoneHasNoSessionRow() async throws {
        let upper = Routine(name: "Upper")
        let loaded = try await model(
            strength: [PlannedStrength(day: day(18), routineID: upper.id)], routines: [upper],
            sessions: [finished(upper, on: 18)]
        )
        let week = try #require(loaded.yourWeek)

        #expect(week.days[2].state == .strengthDone)
        #expect(week.session == nil)
        #expect(week.fraction == 1)
    }

    @Test func aWeekWithOnlyUnplannedTrainingStillShowsTheStrip() async throws {
        let upper = Routine(name: "Upper")
        let loaded = try await model(sessions: [finished(upper, on: 17)])
        let week = try #require(loaded.yourWeek)

        #expect(week.days[1].state == .strengthDone)
        #expect(week.summary == "Days trained this week: 1")
        #expect(week.session == nil)
    }

    /// A run planned for a later day is not a strength session: its cell must say run, not dumbbell.
    @Test func aPlannedRunOnALaterDayIsNotShownAsStrength() async throws {
        let upper = Routine(name: "Upper")
        let loaded = try await model(
            strength: [PlannedStrength(day: day(18), routineID: upper.id)],
            runs: [PlannedRun(day: day(22), purpose: .easy, durationMinutes: 28, isOptional: true)],
            routines: [upper]
        )
        let week = try #require(loaded.yourWeek)

        #expect(week.days[6].state == .plannedOptionalRun)
    }

    @Test func aDayWithBothPlannedShowsStrength() async throws {
        let upper = Routine(name: "Upper")
        let loaded = try await model(
            strength: [PlannedStrength(day: day(20), routineID: upper.id)],
            runs: [PlannedRun(day: day(20), purpose: .easy, durationMinutes: 20)], routines: [upper]
        )

        #expect(try #require(loaded.yourWeek).days[4].state == .plannedStrength)
    }

    @Test func repeatedRoutineSessionsRemainVisible() async throws {
        let routine = Routine(name: "Upper")
        let first = finished(routine, on: 16)
        let second = StrengthSession(name: routine.name, startedAt: first.startedAt.addingTimeInterval(4 * 3_600),
                                     endedAt: first.startedAt.addingTimeInterval(5 * 3_600), routineID: routine.id)
        let loaded = try await model(strength: [PlannedStrength(day: day(16), routineID: routine.id)],
                                     routines: [routine], sessions: [first, second])
        let cell = try #require(loaded.yourWeek).days[0]
        #expect(cell.detail.activities.count == 2)
    }
}
