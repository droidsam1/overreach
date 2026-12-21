import Domain
import Foundation
import Testing
import TrainingServices

@Suite("Recorded calendar days")
struct RecordedDayTests {
    private var calendar: Calendar {
        var value = Calendar(identifier: .gregorian)
        value.timeZone = TimeZone(identifier: "Europe/Madrid") ?? .gmt
        return value
    }

    private var start: Date {
        calendar.date(from: DateComponents(year: 2026, month: 12, day: 20, hour: 0)) ?? .distantPast
    }

    private func record(
        sessions: [StrengthSession] = [], recordings: [RecordedStrengthActivity] = [],
        runs: [RunActivity] = [], cardio: [CardioActivity] = [], activity: [DailyActivity] = []
    ) -> TrainingRecord {
        TrainingRecord(
            sessions: sessions, exercises: [], settings: [:], runs: runs,
            recordings: recordings, activity: activity, cardio: cardio
        )
    }

    @Test func groupsDistinctActivitiesAndOrdersUniqueSports() {
        let ride1 = CardioActivity(id: "ride-1", source: .garmin, kind: .indoorCycling,
                                   startedAt: start.addingTimeInterval(3_600), durationSeconds: 1_800)
        let ride2 = CardioActivity(id: "ride-2", source: .garmin, kind: .cycling,
                                   startedAt: start.addingTimeInterval(7_200), durationSeconds: 1_800)
        let swim = CardioActivity(id: "swim", source: .appleHealth, kind: .swimming,
                                  startedAt: start.addingTimeInterval(10_800), durationSeconds: 1_800)
        let run = RunActivity(id: "run", source: .garmin, startedAt: start.addingTimeInterval(14_400),
                              durationSeconds: 1_800, distanceMeters: 5_000)
        let day = CalendarDay(start, calendar: calendar)

        let result = record(runs: [run], cardio: [ride1, ride2, swim])
            .recordedDays(from: day, through: start.addingTimeInterval(86_400), calendar: calendar)

        #expect(result.count == 1)
        #expect(result[0].sessions.count == 4)
        #expect(result[0].recordedSports == [.running, .cycling, .swimming])
        #expect(result[0].isTrained)
        #expect(record(runs: [run], cardio: [ride1, ride2, swim]).trainedDayCount(
            from: day, through: start.addingTimeInterval(86_400), calendar: calendar
        ) == 1)
    }

    @Test func sharedSportOrderingDeduplicatesAndKeepsCatalogOrder() {
        #expect(
            RecordedSport.orderedUnique([.swimming, .cycling, .cycling, .running]) == [.running, .cycling, .swimming]
        )
        #expect(RecordedSport.orderedUnique([]).isEmpty)
    }

    @Test func strengthSessionsAndResolvedStrengthRecordingsShareOneMarkerAndKeepIdentity() {
        let session = StrengthSession(name: "Lift", startedAt: start.addingTimeInterval(3_600),
                                      endedAt: start.addingTimeInterval(7_200))
        let recording = RecordedStrengthActivity(id: "watch-strength", source: .garmin,
                                                 startedAt: start.addingTimeInterval(3_900), durationSeconds: 1_800)
        let day = CalendarDay(start, calendar: calendar)

        let result = record(sessions: [session], recordings: [recording]).recordedDays(
            from: day, through: start.addingTimeInterval(86_400), calendar: calendar
        )

        #expect(result.count == 1)
        #expect(result[0].sessions == [
            .strengthSession(session.id), .strengthRecording(source: .garmin, id: "watch-strength")
        ])
        #expect(result[0].recordedSports == [.strength])
    }

    @Test func usesLocalMidnightAndExcludesFutureAndIncompleteSessions() {
        let localMidnight = calendar.date(byAdding: .day, value: 1, to: start) ?? start
        let beforeMidnight = StrengthSession(name: "Lift", startedAt: localMidnight.addingTimeInterval(-1),
                                             endedAt: localMidnight.addingTimeInterval(300))
        let afterMidnight = StrengthSession(name: "Lift", startedAt: localMidnight,
                                            endedAt: localMidnight.addingTimeInterval(300))
        let unfinished = StrengthSession(name: "Open", startedAt: localMidnight.addingTimeInterval(600))
        let futureRun = RunActivity(id: "future", source: .garmin, startedAt: localMidnight.addingTimeInterval(900),
                                    durationSeconds: 600, distanceMeters: 1_000)
        let cutoff = localMidnight.addingTimeInterval(600)

        let result = record(sessions: [beforeMidnight, afterMidnight, unfinished], runs: [futureRun])
            .recordedDays(from: CalendarDay(start, calendar: calendar), through: cutoff, calendar: calendar)

        #expect(result.map(\.day) == [
            CalendarDay(start, calendar: calendar), CalendarDay(localMidnight, calendar: calendar)
        ])
        #expect(result[0].sessions == [.strengthSession(beforeMidnight.id)])
        #expect(result[1].sessions == [.strengthSession(afterMidnight.id)])
    }

    @Test func emptyAndStepsOnlyRecordsProduceNoTrainingDays() {
        let day = CalendarDay(start, calendar: calendar)
        #expect(record().recordedDays(
            from: day, through: start.addingTimeInterval(86_400), calendar: calendar
        ).isEmpty)
        let result = record(activity: [DailyActivity(day: day, steps: 8_000)]).recordedDays(
            from: day, through: start.addingTimeInterval(86_400), calendar: calendar
        )
        #expect(result.isEmpty)
    }
}
