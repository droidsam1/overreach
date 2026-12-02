import Analytics
import Domain
import Foundation
import TrainingServices

@main
enum ReplayCommand {
    static func main() {
        let arguments = Array(CommandLine.arguments.dropFirst())
        if arguments == ["--help"] {
            print("Usage: circadian-replay TIME_ZONE BACKUP.json [SLEEP_WINDOWS.json]")
            return
        }
        guard (2...3).contains(arguments.count), let zone = TimeZone(identifier: arguments[0]) else {
            fail("Usage: circadian-replay TIME_ZONE BACKUP.json [SLEEP_WINDOWS.json]", status: 2)
        }

        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = zone
        do {
            let backup = try BackupCodec.decode(read(arguments[1]))
            let metrics: [DailyMetrics]
            if arguments.count == 3 {
                metrics = try sleepMetrics(read(arguments[2]), calendar: calendar)
            } else {
                metrics = backup.garmin?.metrics ?? []
            }
            replay(backup, metrics: metrics, calendar: calendar)
        } catch {
            fail("Could not read the backup or sleep windows. Check the input format.", status: 1)
        }
    }

    private struct SleepWindow: Decodable {
        let start: Date
        let end: Date
    }

    private static func sleepMetrics(_ data: Data, calendar: Calendar) throws -> [DailyMetrics] {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let windows = try decoder.decode([SleepWindow].self, from: data)
        var nights: [CalendarDay: DailyMetrics] = [:]
        for window in windows {
            let seconds = window.end.timeIntervalSince(window.start)
            guard seconds > 0 else { throw CocoaError(.fileReadCorruptFile) }
            let day = CalendarDay(window.end, calendar: calendar)
            guard nights[day] == nil else { throw CocoaError(.fileReadCorruptFile) }
            var metrics = DailyMetrics(day: day, sources: [.appleHealth])
            metrics.sleepStart = window.start
            metrics.sleepEnd = window.end
            metrics.sleepSeconds = seconds
            nights[day] = metrics
        }
        return nights.values.sorted { $0.day < $1.day }
    }

    private static func replay(_ backup: BackupDocument, metrics: [DailyMetrics], calendar: Calendar) {
        let runs = backup.garmin?.runs ?? []
        let recordings = backup.garmin?.strength ?? []
        let snapshotDay = CalendarDay(backup.createdAt, calendar: calendar)
        let dates = metrics.compactMap { $0.sleepInterval?.upperBound }
            + backup.sessions.compactMap(\.endedAt) + runs.map(\.startedAt) + recordings.map(\.startedAt)
        let first = dates.filter { $0 <= backup.createdAt }.min() ?? backup.createdAt
        let settings = CircadianTiming.Settings()

        print(
            "window,nights,sessions,sri,midpoint_sd_min,weekend_shift_min,training_sd_min,"
                + "effort_assessed,hard,near_bed,irregular_sleep,midpoint_fallback,"
                + "weekend_shift,variable_training,late_hard"
        )
        var offset = 0
        var cutoff = backup.createdAt
        repeat {
            let report = SleepTrainingTiming.report(
                metrics: metrics, sessions: backup.sessions.filter { $0.isCompleted(through: cutoff) },
                runs: runs.filter { $0.startedAt.addingTimeInterval($0.durationSeconds) <= cutoff },
                recordings: recordings.filter { $0.startedAt.addingTimeInterval($0.durationSeconds) <= cutoff },
                now: cutoff, calendar: calendar, settings: settings
            )
            printRow(report, window: offset / SleepTrainingTiming.windowDays + 1, settings: settings)
            offset += SleepTrainingTiming.windowDays
            let nextStart = snapshotDay.adding(days: 1 - offset, calendar: calendar).startDate(in: calendar)
            cutoff = nextStart.addingTimeInterval(-0.001)
        } while cutoff >= first
    }

    private static func printRow(
        _ report: CircadianTiming.Report, window: Int, settings: CircadianTiming.Settings
    ) {
        let values = [
            report.regularityIndex, report.midpointSpread, report.weekendShift, report.trainingSpread
        ].map { $0.map { String(format: "%.2f", locale: Locale(identifier: "en_US_POSIX"), $0) } ?? "" }
        let irregular = report.insights.contains { if case .irregularSleep = $0 { true } else { false } }
        let lateEligible = report.usualBedtime != nil && report.hardSessions >= CircadianTiming.minimumHardSessions
        let flags = [
            flag(report.midpointSpread.map { _ in irregular }),
            flag(report.midpointSpread.map { $0 > settings.irregularMidpointMinutes }),
            flag(report.weekendShift.map { $0 > settings.socialJetlagMinutes }),
            flag(report.trainingSpread.map { $0 > settings.variableTrainingMinutes }),
            flag(lateEligible ? report.insights.contains {
                if case .hardSessionsNearBed = $0 { true } else { false }
            } : nil)
        ]
        let counts = [
            String(report.effortAssessedSessions), String(report.hardSessions),
            report.usualBedtime == nil ? "" : String(report.hardSessionsNearBed),
        ]
        print(([String(window), String(report.nights), String(report.sessions)] + values + counts + flags)
            .joined(separator: ","))
    }

    private static func flag(_ value: Bool?) -> String {
        value.map { $0 ? "1" : "0" } ?? ""
    }

    private static func read(_ path: String) throws -> Data {
        try Data(contentsOf: URL(fileURLWithPath: path))
    }

    private static func fail(_ message: String, status: Int32) -> Never {
        FileHandle.standardError.write(Data((message + "\n").utf8))
        exit(status)
    }
}
