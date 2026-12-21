import Domain
import Fixtures
import Foundation
import HistoryPresentation
import PresentationKit
import Testing
import TodayPresentation

private actor RecordedActivitiesSource: MetricsSource {
    nonisolated let kind: DataSourceKind
    let runs: [RunActivity]
    let cardio: [CardioActivity]

    init(kind: DataSourceKind = .garmin, runs: [RunActivity] = [], cardio: [CardioActivity] = []) {
        self.kind = kind
        self.runs = runs
        self.cardio = cardio
    }

    func isAvailable() async -> Bool { true }
    func dailyMetrics(in range: ClosedRange<CalendarDay>) async throws -> [DailyMetrics] { [] }
    func runs(from start: Date, to end: Date) async throws -> [RunActivity] {
        runs.filter { $0.startedAt >= start && $0.startedAt < end }
    }
    func cardioActivities(from start: Date, to end: Date) async throws -> [CardioActivity] {
        cardio.filter { $0.startedAt >= start && $0.startedAt <= end }
    }
}

private actor RecordedStepsSource: ActivitySource {
    let days: [DailyActivity]
    init(_ days: [DailyActivity]) { self.days = days }
    func dailyActivity(in range: ClosedRange<CalendarDay>) async throws -> [DailyActivity] {
        days.filter { range.contains($0.day) }
    }
}

@MainActor
@Suite("Recorded day parity across History and Today")
struct RecordedDayParityTests {
    private struct SportFixture {
        let sessions: [StrengthSession]
        let runs: [RunActivity]
        let cardio: [CardioActivity]
    }

    private let calendar: Calendar = {
        var value = Calendar(identifier: .gregorian)
        value.timeZone = TimeZone(secondsFromGMT: 0) ?? .current
        value.firstWeekday = 2
        return value
    }()
    private let format = Format(locale: Locale(identifier: "en_US"))
    private let target = CalendarDay(year: 2026, month: 12, day: 16)

    private func date(_ day: CalendarDay, hour: Int = 18, minute: Int = 0) -> Date {
        day.startDate(in: calendar).addingTimeInterval(Double(hour * 60 + minute) * 60)
    }

    private func run(_ id: String, on day: CalendarDay, hour: Int = 8) -> RunActivity {
        RunActivity(id: id, source: .garmin, name: "Garmin run", startedAt: date(day, hour: hour),
                    durationSeconds: 1_500, distanceMeters: 4_000)
    }

    private func ride(
        _ id: String, kind: CardioActivity.Kind, on day: CalendarDay, hour: Int = 12
    ) -> CardioActivity {
        CardioActivity(id: id, source: .garmin, kind: kind, name: id, startedAt: date(day, hour: hour),
                       durationSeconds: 1_800)
    }

    private func session(on day: CalendarDay) -> StrengthSession {
        StrengthSession(name: "Upper", startedAt: date(day, hour: 7), endedAt: date(day, hour: 8))
    }

    private func launch(
        sessions: [StrengthSession] = [], runs: [RunActivity] = [], cardio: [CardioActivity] = [],
        steps: [DailyActivity] = [], now: Date? = nil
    ) async -> (HistoryModel, TodayModel) {
        let fixedNow = now ?? date(target, hour: 20)
        let source = RecordedActivitiesSource(runs: runs, cardio: cardio)
        let store = TestStore(sessions: sessions)
        let history = HistoryModel(
            workouts: store, exercises: store, routines: store, runSources: [source],
            activitySources: steps.isEmpty ? [] : [RecordedStepsSource(steps)],
            calendar: calendar, format: format, clock: { fixedNow }
        )
        let today = TodayModel(
            sources: [source], profiles: store, workouts: store, routines: store,
            calendar: calendar, format: format
        )
        await history.load()
        await history.calendar.load()
        await today.load(now: fixedNow)
        return (history, today)
    }

    @Test(arguments: RecordedSport.allCases)
    func everyRecordedSportHasAnEndToEndFixture(_ sport: RecordedSport) async throws {
        let fixtures: [(sport: RecordedSport, value: SportFixture)] = [
            (.strength, SportFixture(sessions: [session(on: target)], runs: [], cardio: [])),
            (.running, SportFixture(sessions: [], runs: [run("fixture-run", on: target)], cardio: [])),
            (.cycling, SportFixture(
                sessions: [], runs: [], cardio: [ride("fixture-cycle", kind: .cycling, on: target)]
            )),
            (.cycling, SportFixture(
                sessions: [], runs: [], cardio: [ride("fixture-indoor-cycle", kind: .indoorCycling, on: target)]
            )),
            (.swimming, SportFixture(
                sessions: [], runs: [], cardio: [ride("fixture-swim", kind: .swimming, on: target)]
            )),
        ]
        #expect(
            Set(fixtures.map(\.sport)) == Set(RecordedSport.allCases),
            "Add an end-to-end fixture for each new sport"
        )
        #expect(fixtures.count == 5, "Keep separate end-to-end fixtures for outdoor and indoor cycling")
        let cardioKinds = Set(fixtures.flatMap { $0.value.cardio.map(\.kind) })
        #expect(cardioKinds == Set([.cycling, .indoorCycling, .swimming]))

        for fixture in fixtures where fixture.sport == sport {
            let (history, today) = await launch(
                sessions: fixture.value.sessions, runs: fixture.value.runs, cardio: fixture.value.cardio
            )
            let expected = [sport]
            let cell = try #require(history.calendar.cells.first { $0.day == target })
            #expect(cell.recordedSports == expected)
            let weekDay = try #require(today.yourWeek?.days.first { $0.id == target })
            #expect(weekDay.recordedSports == expected)
            #expect(history.recordedDays(calendar: calendar).first { $0.day == target }?.recordedSports == expected)
        }
    }

    @Test func mixedDayPreservesActivitiesIdentityCountsAndOrderedMarkers() async throws {
        let training = session(on: target)
        let runs = [run("run-1", on: target), run("run-2", on: target, hour: 9)]
        let cardio = [
            ride("cycle-1", kind: .cycling, on: target),
            ride("cycle-2", kind: .indoorCycling, on: target, hour: 14),
            ride("swim-1", kind: .swimming, on: target, hour: 16),
        ]
        let (history, today) = await launch(
            sessions: [training], runs: runs, cardio: cardio,
            steps: [DailyActivity(day: target, steps: 6_400)]
        )
        let expected: [RecordedSport] = [.strength, .running, .cycling, .swimming]
        let facts = try #require(history.recordedDays(calendar: calendar).first { $0.day == target })
        #expect(facts.recordedSports == expected)
        #expect(facts.sessions.count == 6)

        let listIDs = Set(history.rows.compactMap { row -> String? in
            switch row {
            case let .cardio(value): value.id.activityID
            case let .run(value): value.id
            case let .session(value): value.id.uuidString
            default: nil
            }
        })
        let expectedIDs = Set([
            "garmin:run-1", "garmin:run-2", "cycle-1", "cycle-2", "swim-1", training.id.uuidString,
        ])
        #expect(listIDs == expectedIDs)
        let cell = try #require(history.calendar.cells.first { $0.day == target })
        #expect(cell.recordedSports == expected)
        #expect(cell.runs == 2 && cell.strengthSessions == 1)
        #expect(cell.accessibilityLabel.contains("Cycling: 2"))
        #expect(cell.accessibilityLabel.contains("Swimming: 1"))
        #expect(cell.stepsFraction != nil)
        history.calendar.select(target)
        let selectedCardioIDs = Set(history.calendar.selectedDetail?.cardio.map { $0.id.activityID } ?? [])
        #expect(selectedCardioIDs == ["cycle-1", "cycle-2", "swim-1"])
        #expect(Set(history.calendar.selectedDetail?.runs.map(\.id) ?? []) == Set(["garmin:run-1", "garmin:run-2"]))
        #expect(history.calendar.selectedDetail?.sessions.map(\.id) == [training.id])

        let todayDay = try #require(today.yourWeek?.days.first { $0.id == target })
        #expect(todayDay.recordedSports == expected)
        #expect(todayDay.accessibilityLabel.contains("Cycling"))
        #expect(todayDay.accessibilityLabel.contains("Swimming"))
        #expect(todayDay.state == .bothDone)
        #expect(today.yourWeek?.summary == "Days trained this week: 1")
        history.activityFilter = .cycling
        #expect(history.rows.count == 2)
        #expect(try #require(history.calendar.cells.first { $0.day == target }).recordedSports == expected)
    }

    @Test func stepsAloneAreVisibleInHistoryButDoNotBecomeRecordedTraining() async throws {
        let (history, today) = await launch(steps: [DailyActivity(day: target, steps: 4_000)])
        let cell = try #require(history.calendar.cells.first { $0.day == target })
        #expect(cell.stepsFraction != nil)
        #expect(cell.recordedSports.isEmpty)
        #expect(history.recordedDays(calendar: calendar).isEmpty)
        #expect(today.yourWeek == nil)
    }

    @Test func plannedRunAndLoggedRestRemainDistinctFromARide() async throws {
        let runDay = CalendarDay(year: 2026, month: 12, day: 17)
        let rides = [
            ride("ride-on-planned-run", kind: .indoorCycling, on: runDay),
            ride("ride-on-logged-rest", kind: .swimming, on: target),
        ]
        let source = RecordedActivitiesSource(cardio: rides)
        let store = TestStore()
        var goal = TrainingGoal(kind: .hybrid)
        goal.setRunningSchedule([PlannedRun(day: runDay, purpose: .easy, durationMinutes: 20)])
        try await store.save(AthleteProfile(goal: goal, restDays: [target]))
        let fixedNow = date(runDay, hour: 20)
        let history = HistoryModel(
            workouts: store, exercises: store, routines: store, profiles: store, runSources: [source],
            calendar: calendar, format: format, clock: { fixedNow }
        )
        let today = TodayModel(
            sources: [source], profiles: store, workouts: store, routines: store, calendar: calendar, format: format
        )
        await history.load()
        await history.calendar.load()
        await today.load(now: date(runDay, hour: 20))
        let rideWeekDay = try #require(today.yourWeek?.days.first { $0.id == runDay })
        #expect(rideWeekDay.recordedSports == [.cycling])
        #expect(rideWeekDay.state == .plannedRun)
        #expect(today.yourWeek?.plannedOccurrences.first?.status == nil)
        let restCell = try #require(history.calendar.cells.first { $0.day == target })
        #expect(restCell.isRest && restCell.recordedSports == [.swimming])
        let rideCell = try #require(history.calendar.cells.first { $0.day == runDay })
        #expect(rideCell.recordedSports == [.cycling] && !rideCell.isRest)
    }

    @Test func calendarDayKeysUseLocalMidnightAndRefreshIsIdempotent() async throws {
        let beforeMidnight = CalendarDay(year: 2026, month: 12, day: 16)
        let afterMidnight = CalendarDay(year: 2026, month: 12, day: 17)
        let rides = [
            ride("before-midnight", kind: .cycling, on: beforeMidnight, hour: 23),
            ride("after-midnight", kind: .swimming, on: afterMidnight, hour: 0),
        ]
        let (history, today) = await launch(cardio: rides, now: date(afterMidnight, hour: 20))
        for _ in 0..<2 {
            await history.load()
            await history.calendar.load()
            await today.load(now: date(afterMidnight, hour: 20))
            #expect(history.recordedDays(calendar: calendar).count == 2)
            let beforeCell = try #require(history.calendar.cells.first { $0.day == beforeMidnight })
            let afterCell = try #require(history.calendar.cells.first { $0.day == afterMidnight })
            #expect(beforeCell.recordedSports == [.cycling])
            #expect(afterCell.recordedSports == [.swimming])
            #expect(today.yourWeek?.days.first { $0.id == beforeMidnight }?.recordedSports == [.cycling])
            #expect(today.yourWeek?.days.first { $0.id == afterMidnight }?.recordedSports == [.swimming])
            let activityIDs = today.recordedCardioThisWeek.map { $0.id.activityID }.sorted()
            #expect(activityIDs == ["after-midnight", "before-midnight"])
        }
    }
}
