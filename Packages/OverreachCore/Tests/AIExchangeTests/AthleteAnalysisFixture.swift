import AIExchange
import Domain
import Foundation

/// The synthetic athlete of the AI coaching reference case (docs/design/ai-coaching-audit.md): six observed weeks
/// ending 2027-01-03 with 2, 3, 2, 2, 3, 2 strength sessions and 0, 1, 2, 1, 0, 2 runs, then two more weeks, a travel
/// week with no training from 2027-01-18 and a partial current week up to Wednesday 2027-01-27.
///
/// It is built through `ContextPackBuilder` and then edited as a shared file would be, so the analysis reads the same
/// context the app exports. Every name, date and value is invented.
enum AthleteAnalysisFixture {
    static let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC") ?? calendar.timeZone
        calendar.firstWeekday = 2
        return calendar
    }()

    static let firstDay = CalendarDay(year: 2026, month: 11, day: 23)
    static let referenceDay = CalendarDay(year: 2027, month: 1, day: 3)
    static let lastDay = CalendarDay(year: 2027, month: 1, day: 27)
    static let travelWeek = CalendarDay(year: 2027, month: 1, day: 18)
    static let missingMetricDays = [
        CalendarDay(year: 2027, month: 1, day: 20), CalendarDay(year: 2027, month: 1, day: 21),
    ]

    static let squat = Exercise(name: "Sample Squat", primaryMuscles: [.quadriceps], secondaryMuscles: [.glutes],
                                equipment: .barbell)
    static let bench = Exercise(name: "Sample Bench Press", primaryMuscles: [.chest], secondaryMuscles: [.triceps],
                                equipment: .barbell)
    /// Logged but missing from the exercise list, as after an import whose names the app could not map.
    static let unknownID = UUID.stable("fixture.unknown-exercise")

    /// Strength sessions and runs of each week from 2026-11-23, by weekday (0 = Monday).
    static let strengthDays: [[Int]] = [[0, 3], [0, 2, 4], [0, 3], [0, 3], [0, 2, 4], [0, 3], [0, 3], [0, 3], [], [0]]
    static let runDays: [[Int]] = [[], [1], [1, 5], [1], [], [1, 5], [1], [0], [], []]

    static let privateNote = "fixture private note"

    static func day(week: Int, weekday: Int) -> CalendarDay {
        firstDay.adding(days: week * 7 + weekday, calendar: calendar)
    }

    static func time(_ day: CalendarDay, hour: Int) -> Date {
        day.startDate(in: calendar).addingTimeInterval(Double(hour) * 3_600)
    }

    static func sessions() -> [StrengthSession] {
        var index = 0
        return strengthDays.enumerated().flatMap { week, weekdays in
            weekdays.map { weekday -> StrengthSession in
                defer { index += 1 }
                let start = time(day(week: week, weekday: weekday), hour: 18)
                let load = 80 + Double(index) * 2.5
                var entries = [
                    ExerciseEntry(exerciseID: squat.id, sets: [
                        WorkoutSet(kind: .warmup, weightKg: 40, reps: 8),
                        WorkoutSet(weightKg: load, reps: 5, rpe: 8),
                        WorkoutSet(weightKg: load, reps: 5, rpe: 8.5),
                        WorkoutSet(weightKg: load, reps: 5),
                    ]),
                    ExerciseEntry(exerciseID: bench.id, sets: (0..<3).map { _ in
                        WorkoutSet(weightKg: 60, reps: 8, rpe: 7)
                    }),
                ]
                if week == 1, weekday == 0 {
                    entries.append(ExerciseEntry(exerciseID: unknownID, sets: [WorkoutSet(weightKg: 30, reps: 12)]))
                }
                // Session RPE is missing from the first session of each week.
                return StrengthSession(
                    name: "Sample session \(index)", startedAt: start, endedAt: start.addingTimeInterval(3_600),
                    entries: entries, sessionRPE: weekday == 0 ? nil : 7, notes: privateNote
                )
            }
        }
    }

    static func runs() -> [RunActivity] {
        var runs = runDays.enumerated().flatMap { week, weekdays in
            weekdays.map { weekday -> RunActivity in
                let day = day(week: week, weekday: weekday)
                let split = week == 5 && weekday == 5
                return RunActivity(
                    id: "fixture-run-\(day)", source: week == 6 ? .appleHealth : .garmin, name: "Sample run",
                    startedAt: time(day, hour: 7), durationSeconds: 1_800, distanceMeters: split ? 4_800 : 4_000,
                    runWalk: split ? RunWalkSplits(
                        running: .init(distanceMeters: 4_200, durationSeconds: 1_500, segments: 4,
                                       longestSegmentMeters: 1_500),
                        walking: .init(distanceMeters: 600, durationSeconds: 300, segments: 3)
                    ) : nil
                )
            }
        }
        // Garmin Connect's copy of the 2026-12-08 run in Apple Health.
        let copied = day(week: 2, weekday: 1)
        runs.append(RunActivity(
            id: "fixture-copy", source: .appleHealth, startedAt: time(copied, hour: 7).addingTimeInterval(30),
            durationSeconds: 1_790, distanceMeters: 3_990
        ))
        return runs
    }

    static func metrics() -> [DailyMetrics] {
        var rows: [DailyMetrics] = []
        var day = firstDay
        var index = 0
        while day <= lastDay {
            defer {
                day = day.adding(days: 1, calendar: calendar)
                index += 1
            }
            guard !missingMetricDays.contains(day) else { continue }
            var garmin = DailyMetrics(day: day, sources: [.garmin])
            garmin.hrvRMSSDMs = 50 + Double(index % 5)
            garmin.restingHeartRate = 52 + Double(index % 3)
            garmin.sleepSeconds = 25_200 + Double(index % 4) * 900
            rows.append(garmin)
            if day >= CalendarDay(year: 2027, month: 1, day: 4), index % 3 == 0 {
                var watch = DailyMetrics(day: day, sources: [.appleHealth])
                watch.hrvSDNNMs = 40
                watch.steps = 9_000
                rows.append(watch)
            }
        }
        return rows
    }

    /// The context as the app exports it, then with what a shared file can add: an Apple Health copy of a paired
    /// workout, a hotel gym recording with no log, pain answers and the plan.
    static func pack() throws -> ContextPack {
        let sessions = sessions()
        let paired = sessions[sessions.count - 6]
        let input = ContextInput(
            sessions: sessions,
            exercises: [squat, bench],
            checkIns: [CheckIn(
                day: CalendarDay(year: 2027, month: 1, day: 12), note: privateNote,
                localizedPain: LocalizedPain(
                    zone: .knee, side: .left, severityDuringActivity: 3, settledOvernight: false
                )
            )],
            dailyMetrics: metrics(),
            runs: runs(),
            strengthRecordings: [RecordedStrengthActivity(
                id: "fixture-watch", source: .garmin, startedAt: paired.startedAt.addingTimeInterval(-120),
                durationSeconds: 3_700, averageHeartRate: 118, trainingLoad: 60
            )],
            appVersion: "0.0.0-fixture"
        )
        var pack = ContextPackBuilder.build(
            input, period: firstDay...lastDay, now: time(lastDay, hour: 20), calendar: calendar
        )
        pack.strengthRecordings = [
            ContextPack.StrengthRecording(
                RecordedStrengthActivity(
                    id: "fixture-watch-copy", source: .appleHealth, startedAt: paired.startedAt.addingTimeInterval(-60),
                    durationSeconds: 3_650
                ),
                watch: .init(source: "appleHealth")
            ),
            ContextPack.StrengthRecording(
                RecordedStrengthActivity(
                    id: "fixture-hotel", source: .garmin,
                    startedAt: time(travelWeek.adding(days: 2, calendar: calendar), hour: 8),
                    durationSeconds: 1_200
                ),
                watch: .init(source: "garmin")
            ),
        ]
        if let index = pack.runs.firstIndex(where: { $0.runWalk != nil }) {
            pack.runs[index].pain = try decode(#"{"severityDuring":2,"severityAfter":3,"settledByMorning":false}"#)
        }
        pack.athlete.goal = try decode(goalJSON)
        pack.athlete.declaredBlocks = [try decode(blockJSON)]
        return pack
    }

    static let goalJSON = """
        {"kind":"hybrid","priority":"strength","priorityLifts":["Sample Squat"],
         "running":{"distanceMeters":5000,"aimsForPainFree":true,"continuous":true},
         "runningSchedule":[
          {"day":"2027-01-13","purpose":"easy","durationMinutes":20,"completed":true},
          {"day":"2027-01-15","purpose":"easy","durationMinutes":20,"completed":false,"optional":true},
          {"day":"2027-01-26","purpose":"easy","durationMinutes":20,"completed":false},
          {"day":"2027-01-29","purpose":"easy","durationMinutes":20,"completed":false,"optional":true}]}
        """

    static let blockJSON = """
        {"focus":"hypertrophy","start":"2027-01-04","plannedWeeks":6,"name":"Sample block",
         "routines":["Sample A","Sample B"],"optionalRoutines":["Sample C"],
         "sessionsPerWeek":3,"minSessionsPerWeek":2,"maxSessionsPerWeek":3}
        """

    static func decode<T: Decodable>(_ json: String) throws -> T {
        try JSONDecoder().decode(T.self, from: Data(json.utf8))
    }
}
