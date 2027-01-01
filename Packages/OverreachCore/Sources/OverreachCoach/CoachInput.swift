import AIExchange
import Domain
import Foundation

enum CoachFailure: Error {
    case usage, input, oversized, malformed, missingCatalog, unsupportedVersion, incompletePlan, output

    var status: Int32 {
        switch self {
        case .usage: 2
        case .input, .malformed, .oversized, .missingCatalog, .incompletePlan, .unsupportedVersion: 3
        case .output: 5
        }
    }

    var message: String {
        switch self {
        case .usage: "Invalid arguments. Run overreach-coach capabilities for command syntax."
        case .input: "Could not read the input."
        case .oversized: "Input exceeds the size limit."
        case .malformed: "Input is not a supported UTF-8 Overreach document."
        case .missingCatalog: "The context has no exercise catalog. Export a context that includes it."
        case .unsupportedVersion: "The input or requested plan version is unsupported."
        case .incompletePlan: "The source plan cannot be reconstructed or exceeds projection limits."
        case .output: "Could not write or verify a new output file."
        }
    }
}

enum CoachInput {
    static let sourceLimit = 32 * 1024 * 1024
    static let planLimit = 1024 * 1024

    static func read(_ path: String, limit: Int) throws -> Data {
        let handle: FileHandle
        if path == "-" {
            handle = .standardInput
        } else {
            do {
                handle = try FileHandle(forReadingFrom: URL(fileURLWithPath: path))
            } catch {
                throw CoachFailure.input
            }
        }
        defer {
            if path != "-" { try? handle.close() }
        }
        var data = Data()
        while data.count <= limit {
            let chunk: Data
            do {
                chunk = try handle.read(upToCount: min(64 * 1024, limit + 1 - data.count)) ?? Data()
            } catch {
                throw CoachFailure.input
            }
            if chunk.isEmpty { return data }
            data.append(chunk)
        }
        throw CoachFailure.oversized
    }

    case context(ContextPack)
    case backup(BackupDocument)

    init(_ data: Data, kind: String) throws {
        if kind == "backup" {
            do {
                self = .backup(try BackupCodec.decode(data))
            } catch BackupError.newerFormat {
                throw CoachFailure.unsupportedVersion
            } catch {
                throw CoachFailure.malformed
            }
        } else {
            struct Header: Decodable {
                let format: String
                let version: Int
                let catalog: [String]?
            }
            guard let header = try? JSONDecoder().decode(Header.self, from: data),
                  header.format == ContextPack.formatName else { throw CoachFailure.malformed }
            guard header.version == ContextPack.currentVersion else { throw CoachFailure.unsupportedVersion }
            guard header.catalog != nil else { throw CoachFailure.missingCatalog }
            guard let pack = try? ContextMessage.decode(data) else { throw CoachFailure.malformed }
            self = .context(pack)
        }
    }

    var fidelity: String {
        switch self {
        case .context: "sharedContext"
        case .backup: "backupWithBundledCatalog"
        }
    }

    var catalog: [String] {
        switch self {
        case let .context(pack): pack.catalog
        case let .backup(backup): Self.exercises(backup).map(\.name)
        }
    }

    func defaultDay(calendar: Calendar) throws -> CalendarDay {
        switch self {
        case let .context(pack): try Self.day(pack.period.to, calendar: calendar)
        case let .backup(backup): CalendarDay(backup.createdAt, calendar: calendar)
        }
    }

    static func day(_ text: String, calendar: Calendar) throws -> CalendarDay {
        let parts = text.split(separator: "-", omittingEmptySubsequences: false).compactMap { Int($0) }
        guard parts.count == 3, (1...9999).contains(parts[0]), (1...12).contains(parts[1]),
              (1...31).contains(parts[2]) else { throw CoachFailure.malformed }
        let day = CalendarDay(year: parts[0], month: parts[1], day: parts[2])
        guard text == day.description, CalendarDay(day.startDate(in: calendar), calendar: calendar) == day else {
            throw CoachFailure.malformed
        }
        return day
    }

    func snapshot(
        day: CalendarDay, calendar: Calendar, availability: [CalendarDay: PlanEvaluationSnapshot.Availability]
    ) throws -> PlanEvaluationSnapshot {
        switch self {
        case let .context(pack):
            do {
                return try ContextPlanSnapshot.make(pack, today: day, calendar: calendar, availability: availability)
            } catch ContextPlanSnapshot.Failure.missingCatalog {
                throw CoachFailure.missingCatalog
            } catch {
                throw CoachFailure.incompletePlan
            }
        case let .backup(backup):
            return .init(today: day, calendar: calendar, exercises: Self.exercises(backup),
                         routines: backup.routines, settings: Self.settings(backup), profile: backup.profile,
                         runs: backup.garmin?.runs, availability: availability, strengthSessions: backup.sessions)
        }
    }

    func report(day: CalendarDay, calendar: Calendar) throws -> AthleteAnalysis {
        let pack: ContextPack
        switch self {
        case let .context(shared):
            guard try Self.day(shared.period.from, calendar: calendar) <= defaultDay(calendar: calendar) else {
                throw CoachFailure.malformed
            }
            pack = shared
        case let .backup(backup):
            let start = day.adding(days: -167, calendar: calendar)
            let period = start...day
            let sessions = Dictionary(grouping: backup.sessions) { session in
                period.contains(CalendarDay(session.startedAt, calendar: calendar))
            }
            var input = ContextInput(
                sessions: sessions[true] ?? [], earlierSessions: (sessions[false] ?? []).filter {
                    CalendarDay($0.startedAt, calendar: calendar) < start
                }, exercises: Self.exercises(backup), settings: Self.settings(backup), routines: backup.routines,
                profile: backup.profile, checkIns: backup.checkIns.filter { period.contains($0.day) },
                dailyMetrics: (backup.garmin?.metrics ?? []).filter { period.contains($0.day) },
                runs: (backup.garmin?.runs ?? []).filter {
                    period.contains(CalendarDay($0.startedAt, calendar: calendar))
                },
                strengthRecordings: (backup.garmin?.strength ?? []).filter {
                    period.contains(CalendarDay($0.startedAt, calendar: calendar))
                }, appVersion: backup.appVersion
            )
            if backup.profile.readsCycleData {
                input.symptomDays = CycleSymptomDays.days(in: backup.cycleLogs ?? [])
            }
            // A backup has no declared observation window. Begin at the first exported record, if any.
            let recorded = input.sessions.map { CalendarDay($0.startedAt, calendar: calendar) }
                + input.checkIns.map(\.day) + input.dailyMetrics.map(\.day)
                + input.runs.map { CalendarDay($0.startedAt, calendar: calendar) }
                + input.strengthRecordings.map { CalendarDay($0.startedAt, calendar: calendar) }
            pack = ContextPackBuilder.build(input, period: (recorded.min() ?? day)...day,
                                            now: backup.createdAt, calendar: calendar)
        }
        return AthleteAnalysisBuilder.build(pack, asOf: day, calendar: calendar)
    }

    private static func exercises(_ backup: BackupDocument) -> [Exercise] {
        // Restore overlays stored changes by ID on the catalog seeded by the matching app build.
        let merged = Dictionary((ExerciseCatalog.builtIn + backup.exercises).map { ($0.id, $0) },
                                uniquingKeysWith: { _, stored in stored })
        return merged.values.sorted { $0.id.uuidString < $1.id.uuidString }
    }

    private static func settings(_ backup: BackupDocument) -> [UUID: ProgressionSettings] {
        Dictionary(backup.progressionSettings.map { ($0.exerciseID, $0.settings) },
                   uniquingKeysWith: { _, stored in stored })
    }
}
